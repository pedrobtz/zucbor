test_that("cbor_read() reads a file path", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(hex_raw("a1 61 61 01"), path)
  expect_identical(cbor_read(path), list(a = 1L))
  expect_identical(cbor_read(path, map_keys = "map"), cbor_map(list("a"), list(1L)))
})

test_that("a path, a URL and a raw vector of the same bytes agree (#135)", {
  # Each starts with a magic number file() would decompress on. Only bzip2's
  # begins valid CBOR: 42 5a 68 is the byte string "Zh".
  inputs <- list(
    gzip = hex_raw("1f 8b 08 00"),
    bzip2 = hex_raw("42 5a 68"),
    bzip2_seq = hex_raw("42 5a 68 39 01 00"),
    xz = hex_raw("fd 37 7a 58 5a 00"),
    lzma = hex_raw("5d 00 00 80 00"),
    zstd = hex_raw("28 b5 2f fd"),
    # a1 61 61 01, gzipped. As bytes: memCompress() keeps a buffer inside R
    # that valgrind reports as possibly lost.
    gzipped_cbor = hex_raw(paste(
      "1f 8b 08 00 00 00 00 00 02 ff 5b 98",
      "98 c8 08 00 1b 6a 67 96 04 00 00 00"
    ))
  )
  outcome <- function(expr) {
    tryCatch(expr, zucbor_error = function(e) {
      list(class = class(e), status = e$status, offset = e$offset)
    })
  }
  for (name in names(inputs)) {
    path <- withr::local_tempfile(fileext = ".cbor")
    writeBin(inputs[[name]], path)
    url <- paste0("file://", if (.Platform$OS.type == "windows") "/", normalizePath(path, "/"))
    expected <- outcome(cbor_decode_seq(inputs[[name]]))
    expect_identical(outcome(cbor_read_seq(path)), expected, info = name)
    expect_identical(outcome(cbor_read_seq(url)), expected, info = name)
  }
})

test_that("a compressed file is read by its own bytes, or through gzfile() (#135)", {
  path <- withr::local_tempfile(fileext = ".cbor.gz")
  con <- gzfile(path, "wb")
  writeBin(hex_raw("a1 61 61 01"), con)
  close(con)
  expect_error(cbor_read(path), class = "zucbor_parse_error")
  expect_identical(cbor_read(gzfile(path)), list(a = 1L))
})

test_that("a FIFO is read by its path without a warning (#112)", {
  skip_on_os("windows")
  skip_if(Sys.which("mkfifo") == "", "no mkfifo")
  path <- withr::local_tempfile()
  expect_identical(system2("mkfifo", shQuote(path)), 0L)
  source <- withr::local_tempfile()
  writeBin(hex_raw("83 01 02 03"), source)
  # The reader blocks until a writer opens the other end.
  system(paste("cat", shQuote(source), ">", shQuote(path)), wait = FALSE)
  expect_no_warning(x <- cbor_read(path))
  expect_identical(x, cbor_decode(hex_raw("83 01 02 03")))
})

test_that("cbor_read_seq() reads a sequence", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(hex_raw("01 02 03"), path)
  expect_identical(cbor_read_seq(path), list(1L, 2L, 3L))
  expect_error(cbor_read(path), class = "zucbor_parse_error")
})

test_that("an unopened connection is opened and closed", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(hex_raw("83 01 02 03"), path)
  con <- file(path)
  expect_identical(cbor_read(con), 1:3)
  # close() destroys an R connection, so it is gone, not merely closed.
  expect_error(isOpen(con))
})

test_that("an open connection is read from where it is and left open", {
  con <- rawConnection(hex_raw("ff 83 01 02 03"))
  on.exit(close(con))
  readBin(con, "raw", n = 1)
  expect_identical(cbor_read(con), 1:3)
  expect_true(isOpen(con))
})

test_that("no more than max_size + 1 bytes are read", {
  con <- rawConnection(rep(as.raw(0x01), 1e6))
  on.exit(close(con))
  e <- expect_error(cbor_read(con, max_size = 1000), class = "zucbor_size_limit")
  expect_identical(e$limit_value, 1000)
  expect_identical(seek(con), 1001)
})

test_that("a file one byte over the limit is refused, one at it is read", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(c(hex_raw("58 0a"), as.raw(1:10)), path)
  expect_identical(cbor_read(path, max_size = 12), as.raw(1:10))
  expect_error(cbor_read(path, max_size = 11), class = "zucbor_size_limit")
})

test_that("bad paths are argument errors", {
  expect_error(cbor_read(file.path(tempdir(), "no-such-file.cbor")), class = "zucbor_invalid_argument")
  expect_error(cbor_read(tempdir()), class = "zucbor_invalid_argument")
  expect_error(cbor_read(NA_character_), class = "zucbor_invalid_argument")
  expect_error(cbor_read(c("a", "b")), class = "zucbor_invalid_argument")
})

test_that("an open text-mode connection is refused", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(hex_raw("01"), path)
  con <- file(path, "r")
  on.exit(close(con))
  expect_error(cbor_read(con), class = "zucbor_invalid_argument")
})

test_that("a connection that cannot be read is an I/O error", {
  path <- withr::local_tempfile(fileext = ".cbor")
  for (read in list(cbor_read, cbor_read_seq, function(con) cbor_read_seq(con, each = identity))) {
    con <- file(path, "wb")
    e <- expect_error(read(con), class = "zucbor_io_error")
    close(con)
    expect_s3_class(e, "zucbor_error")
  }
})

test_that("a URL that cannot be opened is an I/O error, without a warning", {
  # A file:// URL is opened as a URL connection and fails, as an HTTP 404
  # does, without needing the network.
  missing <- paste0("file://", file.path(tempdir(), "no-such-file.cbor"))
  for (read in list(cbor_read, cbor_read_seq, function(f) cbor_read_seq(f, each = identity))) {
    before <- nrow(showConnections(all = TRUE))
    expect_no_warning(e <- tryCatch(read(missing), error = identity))
    expect_s3_class(e, "zucbor_io_error")
    expect_s3_class(e, "zucbor_error")
    expect_identical(nrow(showConnections(all = TRUE)), before)
  }
})

test_that("a connection that has been closed is refused (#106)", {
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(hex_raw("01"), path)
  for (f in list(cbor_read, cbor_read_seq,
                 function(file) cbor_read_seq(file, each = function(item) NULL))) {
    con <- file(path)
    close(con)
    e <- expect_error(f(con), class = "zucbor_invalid_argument")
    expect_identical(e$arg, "file")
  }
})
