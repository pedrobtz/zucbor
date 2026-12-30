# msgpack_read_seq(each =): design section 10 and roadmap Stage 5.

test_that("every suite encoding, fed in blocks of 1, 2, 3 and 7 bytes, is itself", {
  s <- suite()
  bytes <- unlist(lapply(s$hex, hex_raw))
  whole <- msgpack_decode_seq(bytes)
  for (chunk in c(1L, 2L, 3L, 7L, 65536L)) {
    got <- collect(bytes, chunk)
    expect_identical(got$n, as.numeric(length(whole)), info = paste("chunk", chunk))
    expect_identical(got$values, whole, info = paste("chunk", chunk))
  }
})

test_that("every proper prefix of a suite encoding ends the stream inside an object", {
  s <- suite()
  for (h in s$hex[seq(1, nrow(s), by = 5)]) {
    b <- hex_raw(h)
    for (n in seq_len(length(b) - 1L)) {
      e <- tryCatch(stream_of(c(hex_raw("c0"), b[seq_len(n)]), 1L), error = identity)
      expect_s3_class(e, "zumsgpack_parse_error")
      expect_identical(e$offset, 1, info = h)
    }
  }
})

test_that("a malformed object stops the read with its offset in the stream", {
  bytes <- hex_raw("01 02 a1 61 c1 03")
  got <- list()
  e <- tryCatch(stream_of(bytes, 2L, function(v) got[[length(got) + 1L]] <<- v),
                error = identity)
  expect_s3_class(e, "zumsgpack_parse_error")
  expect_identical(e$status, "ZMP_ERR_RESERVED")
  expect_identical(e$offset, 4)
  expect_identical(got, list(1L, 2L, "a"))
  # Invalid, not malformed: the same.
  e <- tryCatch(stream_of(hex_raw("01 82 01 c0 01 c0"), 3L), error = identity)
  expect_s3_class(e, "zumsgpack_duplicate_key")
  expect_identical(e$offset, 4)
})

test_that("limits apply to each object, not the stream", {
  one <- msgpack_encode(1:9)                 # ten items
  bytes <- rep(one, 50)
  expect_identical(stream_of(bytes, 7L, max_items = 10), 50)
  expect_error(stream_of(bytes, 7L, max_items = 9), class = "zumsgpack_item_limit")
  expect_identical(stream_of(bytes, 7L, max_size = length(one)), 50)
  e <- expect_error(stream_of(c(one, msgpack_encode(1:20)), 7L, max_size = length(one)),
                    class = "zumsgpack_size_limit")
  expect_identical(e$offset, as.numeric(length(one)))
  expect_error(stream_of(hex_raw("91 91 c0"), 1L, max_depth = 1L), class = "zumsgpack_depth_limit")
})

test_that("#35: each object is held to max_size in one block, byte by byte and across two", {
  # A one-byte object before it, so the fault's offset is not 0. A bin 8 of
  # n bytes is n + 2 bytes on the wire.
  pre <- hex_raw("07")
  limit <- 20
  for (size in limit + -1:1) {
    payload <- as.raw(seq_len(size - 2L))
    bytes <- c(pre, msgpack_encode(payload))
    path <- withr::local_tempfile(fileext = ".msgpack")
    writeBin(bytes, path)
    for (chunk in c(65536L, 1L, length(pre) + limit %/% 2L)) {
      info <- sprintf("an object of %d bytes, max_size %d, blocks of %d", size, limit, chunk)
      got <- list()
      each <- function(v) got[[length(got) + 1L]] <<- v
      res <- if (chunk == 65536L) {
        tryCatch(msgpack_read_seq(path, max_size = limit, each = each), error = identity)
      } else {
        tryCatch(stream_of(bytes, chunk, each, max_size = limit), error = identity)
      }
      if (size <= limit) {
        expect_identical(res, 2, info = info)
        expect_identical(got, list(7L, payload), info = info)
      } else {
        expect_s3_class(res, "zumsgpack_size_limit")
        expect_identical(res$offset, as.numeric(length(pre)), info = info)
        expect_identical(res$limit_value, limit, info = info)
        # Nothing of the object reached each, and what came before it did,
        # however the stream was cut into reads (#46).
        expect_identical(got, list(7L), info = info)
      }
    }
  }
})

test_that("every object before a fault reaches each, and the fault has its stream offset (#46, #51)", {
  # Each kind of fault, check phase and build phase: the bad object's bytes,
  # the options that make it bad, and its class. The handler converts the
  # good ext in the prefix and fails on the bad one's payload.
  handler <- function(d) if (d[[1L]] == 0) stop("bad payload") else as.integer(d)
  kinds <- list(
    reserved = list("91 c1", list()),
    duplicate = list("82 01 c0 01 c0", list()),
    nul = list("92 01 a2 61 00", list()),
    big = list("91 cf ff ff ff ff ff ff ff ff", list(big_integers = "error")),
    collision = list("82 01 01 a1 31 02", list(map_keys = "string")),
    cells = list("92 81 a1 61 01 81 a1 62 02", list(data_frame = TRUE, max_cells = 3)),
    handler = list("91 d4 05 00", list(ext_handlers = list("5" = handler))),
    size = list(raw_hex(msgpack_encode(as.raw(1:19))), list(max_size = 20))
  )
  class_of <- c(reserved = "zumsgpack_parse_error", duplicate = "zumsgpack_duplicate_key",
                nul = "zumsgpack_unrepresentable", big = "zumsgpack_unrepresentable",
                collision = "zumsgpack_duplicate_key", cells = "zumsgpack_cell_limit",
                handler = "zumsgpack_handler_error", size = "zumsgpack_size_limit")
  # Good objects: 1, "a", [1, 2] and an ext 5 the handler converts. The long
  # prefix puts the fault in the second 65,536-byte read.
  short <- hex_raw("01 a1 61 92 01 02 d4 05 07")
  long <- c(rep(as.raw(0x01), 70000), short)
  path <- withr::local_tempfile(fileext = ".msgpack")
  for (k in names(kinds)) {
    bad <- hex_raw(kinds[[k]][[1L]])
    opts <- kinds[[k]][[2L]]
    decode_opts <- opts[names(opts) != "max_size"]
    for (prefix in list(short, long)) {
      bytes <- c(prefix, bad)
      # The oracle: what msgpack_decode_seq() makes of the good prefix, and
      # where it puts the fault. max_size is per object only in a stream.
      want <- do.call(msgpack_decode_seq, c(list(prefix), decode_opts))
      oracle <- tryCatch(do.call(msgpack_decode_seq, c(list(bytes), decode_opts)),
                         error = identity)
      want_offset <- if (k == "size") as.numeric(length(prefix)) else oracle$offset
      if (k != "size") expect_s3_class(oracle, class_of[[k]])
      writeBin(bytes, path)
      chunks <- if (identical(prefix, short)) c(1L, 7L, 65536L) else 65536L
      for (chunk in c(0L, chunks)) {
        info <- sprintf("%s after %d bytes, %s", k, length(prefix),
                        if (chunk == 0L) "by path" else paste("blocks of", chunk))
        got <- list()
        each <- function(v) got[[length(got) + 1L]] <<- v
        e <- tryCatch(if (chunk == 0L) {
          do.call(msgpack_read_seq, c(list(path, each = each), opts))
        } else {
          do.call(stream_of, c(list(bytes, chunk, each), opts))
        }, error = identity)
        expect_s3_class(e, class_of[[k]])
        expect_identical(got, want, info = info)
        if (k == "handler") {
          expect_identical(conditionMessage(e$parent), "bad payload", info = info)
        } else {
          expect_identical(e$offset, want_offset, info = info)
        }
      }
    }
  }
})

test_that("an object reaches each once the read that completes it returns (#64)", {
  # Objects of 65,535, 65,536, 65,537 and 300,000 bytes on the wire. Each
  # read asks for 65,536 bytes, or for as many as are held of an object not
  # yet complete if that is more; a blocking connection's read returns when
  # they have all arrived or the input has ended.
  sizes <- c(65535, 65536, 65537, 3e5)
  objects <- lapply(sizes, function(n) msgpack_encode(as.raw(seq_len(n - if (n - 3 <= 65535) 3 else 5) %% 256)))
  expect_identical(lengths(objects), as.integer(sizes))
  src <- rawConnection(unlist(objects))
  on.exit(close(src))
  asked <- integer()
  local_mocked_bindings(zmp_read_bin = function(con, n) {
    asked <<- c(asked, n)
    readBin(src, "raw", n = n)
  })
  con <- rawConnection(raw())
  on.exit(close(con), add = TRUE)
  after <- integer()
  n <- msgpack_read_seq(con, each = function(v) after <<- c(after, length(asked)))
  expect_identical(n, 4)
  # The first three complete in reads 1, 2 and 3; the fourth grows the
  # request to 131,072 and 262,144 bytes and completes in read 7; read 8
  # finds the end.
  expect_identical(after, c(1L, 2L, 3L, 7L))
  expect_identical(asked, as.integer(c(65536, 65536, 65536, 65536, 65536, 131072, 262144, 65536)))
})

test_that("a head claiming 4 GiB is refused at max_size, not read to the end", {
  con <- rawConnection(c(hex_raw("db ff ff ff ff"), as.raw(rep(0x61, 1e5))))
  on.exit(close(con))
  e <- expect_error(zmp_read_stream(con, function(v) NULL, stream_opts(max_size = 1000), NULL),
                    class = "zumsgpack_size_limit")
  expect_identical(e$offset, 0)
})

test_that("msgpack_read_seq() reads paths and connections both ways", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(msgpack_encode_seq(list(1L, list(a = "x"), NULL)), path)
  expect_identical(msgpack_read_seq(path), list(1L, list(a = "x"), NULL))
  got <- list()
  n <- msgpack_read_seq(path, each = function(v) got[[length(got) + 1L]] <<- list(v))
  expect_identical(n, 3)
  expect_identical(lapply(got, `[[`, 1), list(1L, list(a = "x"), NULL))
  expect_invisible(msgpack_read_seq(path, each = identity))
  con <- file(path)
  expect_identical(msgpack_read_seq(con, map_keys = "map", each = identity), 3)
  # Destroyed by the reader that opened it, not merely closed (#96).
  expect_false(as.integer(con) %in% getAllConnections())
  expect_error(isOpen(con), class = "simpleError")
  expect_identical(msgpack_read_seq(withr::local_tempfile(), each = identity) |>
                     tryCatch(error = function(e) class(e)[1]), "zumsgpack_io_error")
})

test_that("decoding options pass through to each object", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("d6 ff 00 00 00 01 81 01 02"), path)
  got <- list()
  msgpack_read_seq(path, ext = "keep", map_keys = "string",
                   each = function(v) got[[length(got) + 1L]] <<- v)
  expect_identical(got, list(msgpack_ext(-1, as.raw(c(0, 0, 0, 1))), list("1" = 2L)))
  expect_error(msgpack_read_seq(path, each = identity, simplify = "no"),
               class = "zumsgpack_invalid_argument")
  expect_error(msgpack_read_seq(path, each = 1), class = "zumsgpack_invalid_argument")
})

test_that("an error in each propagates unchanged", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("01 02 03"), path)
  e <- expect_error(msgpack_read_seq(path, each = function(v) if (v == 2L) stop("stop at 2")),
                    "stop at 2")
  expect_false(inherits(e, "zumsgpack_error"))
})

test_that("an empty stream reads nothing", {
  expect_identical(stream_of(raw(), 1L), 0)
  expect_identical(collect(raw(), 3L)$values, list())
})

test_that("a million objects from a connection are each passed on, none kept (#86)", {
  mp_skip_heavy()
  # 10^6 small maps from a connection: nothing accumulates, so the count
  # comes back without the stream ever being held as R values.
  one <- msgpack_encode(list(t = "x", v = 1L))
  bytes <- rep(one, 1e6)
  con <- rawConnection(bytes)
  on.exit(close(con))
  seen <- 0
  n <- zmp_read_stream(con, function(v) seen <<- seen + v$v, stream_opts(max_items = 5), NULL)
  expect_identical(n, 1e6)
  expect_identical(seen, 1e6)
})

test_that("an interrupt during a stream read unwinds (#85)", {
  mp_skip_heavy()
  withr::local_language("en")
  # One object of 1.5 million empty maps, then 1:3: each runs once per
  # object, so it is the C checks inside the stream's checks and its build
  # (under R_tryCatchError) that must stop the read, and the time limit's
  # own error that comes out.
  n <- 1.5e6
  bytes <- c(empty_maps(n), msgpack_encode(1:3))
  got <- list()
  run <- function() {
    got <<- list()
    con <- rawConnection(bytes)
    on.exit(close(con))
    msgpack_read_seq(con, max_items = Inf, max_size = Inf,
                     each = function(v) got[[length(got) + 1L]] <<- length(v))
  }
  e <- expect_stopped_in_c(run, "stream read")
  expect_false(inherits(e, "zumsgpack_error"))
  expect_identical(got, list())
  # The package still works, and so does the same read.
  expect_identical(run(), 2)
  expect_identical(got, list(as.integer(n), 3L))
})
