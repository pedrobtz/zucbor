test_that("msgpack_read() reads a file path", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("81 a1 61 01"), path)
  expect_identical(msgpack_read(path), list(a = 1L))
  expect_identical(msgpack_read(path, map_keys = "map"), msgpack_map(list("a"), list(1L)))
})

test_that("an unopened connection is opened and closed", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("93 01 02 03"), path)
  con <- file(path)
  expect_identical(msgpack_read(con), 1:3)
  # close() destroys an R connection, so it is gone, not merely closed.
  expect_false(as.integer(con) %in% getAllConnections())
  expect_error(isOpen(con), class = "simpleError")
})

test_that("an empty existing file reads as an empty input (#96)", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  file.create(path)
  # One object: truncated at byte 0, as msgpack_decode(raw()) is. A
  # sequence: no objects, by path and by connection.
  e <- expect_error(msgpack_read(path), class = "zumsgpack_parse_error")
  expect_identical(e$status, "ZMP_ERR_TRUNCATED")
  expect_identical(e$offset, 0)
  expect_error(msgpack_read(file(path)), class = "zumsgpack_parse_error")
  expect_identical(msgpack_read_seq(path), list())
  expect_identical(msgpack_read_seq(path, each = identity), 0)
  expect_identical(msgpack_read_seq(file(path), each = identity), 0)
})

test_that("an open connection is read from where it is and left open", {
  con <- rawConnection(hex_raw("ff 93 01 02 03"))
  on.exit(close(con))
  readBin(con, "raw", n = 1)
  expect_identical(msgpack_read(con), 1:3)
  expect_true(isOpen(con))
})

test_that("no more than max_size + 1 bytes are read from an endless source", {
  con <- rawConnection(rep(as.raw(0x01), 1e6))
  on.exit(close(con))
  e <- expect_error(msgpack_read(con, max_size = 1000), class = "zumsgpack_size_limit")
  expect_identical(e$limit_value, 1000)
  expect_identical(seek(con), 1001)
})

test_that("a file one byte over the limit is refused, one at it is read", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(c(hex_raw("c4 0a"), as.raw(1:10)), path)
  expect_identical(msgpack_read(path, max_size = 12), as.raw(1:10))
  expect_error(msgpack_read(path, max_size = 11), class = "zumsgpack_size_limit")
})

test_that("bad paths are argument errors", {
  expect_error(msgpack_read(tempdir()), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_read(NA_character_), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_read(c("a", "b")), class = "zumsgpack_invalid_argument")
})

test_that("an open text-mode connection is refused", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("01"), path)
  con <- file(path, "r")
  on.exit(close(con))
  expect_error(msgpack_read(con), class = "zumsgpack_invalid_argument")
})

test_that("a missing file is an io error, by path as by URL, without a warning (#73)", {
  # A file:// URL is opened as a URL connection and fails, as an HTTP 404
  # does, without needing the network.
  path <- file.path(tempdir(), "no-such-file.msgpack")
  before <- nrow(showConnections(all = TRUE))
  readers <- list(
    read = msgpack_read,
    read_seq = msgpack_read_seq,
    each = function(file) msgpack_read_seq(file, each = function(x) NULL)
  )
  for (r in names(readers)) {
    for (missing in c(path, paste0("file://", path))) {
      expect_no_warning(err <- tryCatch(readers[[r]](missing), error = identity))
      expect_s3_class(err, "zumsgpack_io_error")
      expect_match(conditionMessage(err), "could not open input", info = paste(r, missing))
    }
  }
  expect_identical(nrow(showConnections(all = TRUE)), before)
})

test_that("a path's bytes are read as they are, whatever they start with (#62)", {
  # Each input starts with a magic number that file() decompresses unless
  # raw = TRUE: gzip, bzip2, xz, lzma and zstd. The first four are valid
  # sequences; the zstd one is a str that is not UTF-8, refused at byte 1.
  inputs <- list(
    gzip = c(hex_raw("1f 8b"), as.raw(rbind(0:10, 1))),       # 31, {0: 1, ..., 10: 1}
    bzip2 = hex_raw("42 5a 68 39 31 41 59 26 53 59 01 02 03"),
    xz = hex_raw("fd 37 7a 58 5a 00 07"),
    lzma = hex_raw("5d 00 00 80 00 01 02"),
    zstd = c(hex_raw("28 b5 2f fd"), as.raw(1:19))
  )
  outcome <- function(f) tryCatch(f(), error = function(e) list(class(e)[[1L]], e$offset))
  # An open connection is the caller's to close, after an error too.
  cons <- list()
  withr::defer(for (con in cons) close(con))
  for (k in names(inputs)) {
    bytes <- inputs[[k]]
    path <- withr::local_tempfile(fileext = ".msgpack")
    writeBin(bytes, path)
    want_seq <- outcome(function() msgpack_decode_seq(bytes))
    want_one <- outcome(function() msgpack_decode(bytes))
    if (k != "zstd") expect_gt(length(want_seq), 1L)
    for (s in c("path", "url", "connection")) {
      source <- function() {
        if (s == "path") return(path)
        if (s == "url") return(paste0("file://", path))
        con <- file(path, "rb", raw = TRUE)
        cons[[length(cons) + 1L]] <<- con
        con
      }
      info <- paste(k, "by", s)
      expect_identical(outcome(function() msgpack_read_seq(source())), want_seq, info = info)
      expect_identical(outcome(function() msgpack_read(source())), want_one, info = info)
      got <- list()
      each <- function(v) got[[length(got) + 1L]] <<- v
      expect_identical(outcome(function() {
        msgpack_read_seq(source(), each = each)
        got
      }), want_seq, info = info)
    }
  }
})

test_that("every option is checked before any input is read (#70)", {
  readers <- list(
    function(con) msgpack_read(con, simplify = "x"),
    function(con) msgpack_read(con, max_depth = 0),
    function(con) msgpack_read(con, simplfy = "x"),
    function(con) msgpack_read_seq(con, simplify = "x"),
    function(con) msgpack_read_seq(con, max_cells = 0),
    function(con) msgpack_read_seq(con, simplfy = "x"),
    function(con) msgpack_read_seq(con, each = identity, simplify = "x"),
    function(con) msgpack_read_seq(con, each = identity, ext_handlers = 1),
    function(con) msgpack_read_seq(con, each = identity, simplfy = "x")
  )
  for (i in seq_along(readers)) {
    con <- rawConnection(hex_raw("93 01 02 03 04 05 06 07 08 09"))
    e <- tryCatch(readers[[i]](con), error = identity)
    expect_s3_class(e, "zumsgpack_invalid_argument")
    expect_identical(seek(con), 0, info = i)
    close(con)
  }
})

test_that("a read that finds nothing yet on a non-blocking connection is not the end (#63)", {
  arr <- hex_raw("93 01 02 03")
  str <- hex_raw("a6 73 65 63 6f 6e 64")
  map <- hex_raw("81 a1 6b 03")
  # The peer sends each object in pieces, with reads that find nothing yet
  # between them (incomplete), then closes the connection.
  one <- list(arr[1:2], raw(), raw(), arr[3:4])
  seq <- list(arr[1:2], raw(), raw(), arr[3:4], raw(), str, raw(), map[1], raw(), map[2:4])
  con <- rawConnection(raw())
  on.exit(close(con))
  local({
    local_scripted_reads(one, c(TRUE, TRUE, TRUE, TRUE))
    expect_identical(msgpack_read(con), 1:3)
  })
  want <- list(1:3, "second", list(k = 3L))
  local({
    local_scripted_reads(seq, rep(TRUE, length(seq)))
    expect_identical(msgpack_read_seq(con), want)
  })
  local({
    local_scripted_reads(seq, rep(TRUE, length(seq)))
    got <- list()
    n <- msgpack_read_seq(con, each = function(v) got[[length(got) + 1L]] <<- v)
    expect_identical(n, 3)
    expect_identical(got, want)
  })
  # A read that finds nothing and was not blocked is the end of the input.
  local({
    local_scripted_reads(list(arr[1:2], raw(), arr[3:4]), c(TRUE, FALSE, TRUE))
    expect_error(msgpack_read(con), class = "zumsgpack_parse_error")
  })
})

test_that("a non-blocking connection silent for getOption(\"timeout\") is an io error (#63)", {
  withr::local_options(timeout = 0.2)
  con <- rawConnection(raw())
  on.exit(close(con))
  readers <- list(
    read = function() msgpack_read(con),
    read_seq = function() msgpack_read_seq(con),
    each = function() msgpack_read_seq(con, each = identity)
  )
  for (r in names(readers)) {
    local({
      local_scripted_reads(list(hex_raw("93 01")), TRUE, forever = TRUE)
      started <- proc.time()[["elapsed"]]
      e <- expect_error(readers[[r]](), class = "zumsgpack_io_error")
      expect_gte(proc.time()[["elapsed"]] - started, 0.2)
      expect_match(conditionMessage(e), "in getOption(\"timeout\") = 0.2 s", fixed = TRUE, info = r)
    })
  }
})
