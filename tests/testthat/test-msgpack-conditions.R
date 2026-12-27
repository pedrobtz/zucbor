test_that("every status C can report maps to a class", {
  statuses <- .Call(zmp_status_names)
  missing <- setdiff(statuses, names(zmp_status_class))
  expect_identical(missing, character())
  # ... and the map names nothing C cannot report.
  expect_identical(setdiff(names(zmp_status_class), statuses), character())
})

test_that("every condition inherits zumsgpack_error with offset and status", {
  e <- fault_of(hex_raw("92 01"))
  expect_s3_class(e, "zumsgpack_parse_error")
  expect_s3_class(e, "zumsgpack_error")
  expect_identical(e$status, "ZMP_ERR_TRUNCATED")
  expect_identical(e$offset, 0)
  expect_match(conditionMessage(e), "at byte 0")
})

test_that("the call attached is the user's", {
  e <- tryCatch(msgpack_validate(hex_raw("c1"), error = TRUE), error = identity)
  expect_identical(e$call[[1]], quote(msgpack_validate))
})

test_that("every decode entry point reports the user's call, for an argument and a fault (#70)", {
  bad <- hex_raw("01 c1")
  nul <- hex_raw("01 a2 61 00")
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(bad, path)
  nul_path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(nul, nul_path)
  ext_path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("01 d4 05 00"), ext_path)
  h <- list("5" = function(d) stop("no"))
  f <- function(v) NULL
  calls <- alist(
    msgpack_decode(bad, simplify = "x"), msgpack_decode(bad), msgpack_decode(nul),
    msgpack_decode_seq(bad, max_depth = 0), msgpack_decode_seq(bad), msgpack_decode_seq(nul),
    msgpack_decode_prefix(bad, map_keys = 1), msgpack_decode_prefix(hex_raw("c1")),
    msgpack_validate(bad, max_items = 0), msgpack_validate(bad, error = TRUE),
    msgpack_annotate(bad, max_depth = 0), msgpack_annotate(bad),
    msgpack_read(path, simplify = "x"), msgpack_read(path), msgpack_read(nul_path),
    msgpack_read(path, simplfy = "x"), msgpack_read(path, max_size = 0),
    msgpack_read_seq(path, simplify = "x"), msgpack_read_seq(path), msgpack_read_seq(nul_path),
    msgpack_read_seq(path, simplfy = "x"), msgpack_read_seq(ext_path, ext_handlers = h),
    msgpack_read_seq(path, each = f, simplify = "x"), msgpack_read_seq(path, each = f),
    msgpack_read_seq(nul_path, each = f), msgpack_read_seq(path, each = f, simplfy = "x"),
    msgpack_read_seq(path, each = 1), msgpack_read_seq(ext_path, each = f, ext_handlers = h),
    msgpack_read_seq(path, each = f, max_cells = 0)
  )
  for (cl in calls) {
    e <- tryCatch(eval(cl), error = identity)
    expect_s3_class(e, "zumsgpack_error")
    expect_identical(conditionCall(e), cl, info = deparse(cl))
  }
})

test_that("an option is data: a language object is refused, never evaluated (#70)", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("01"), path)
  for (read in list(function(...) msgpack_read(path, ...),
                    function(...) msgpack_read_seq(path, ...),
                    function(...) msgpack_read_seq(path, each = identity, ...))) {
    e <- tryCatch(read(quote(stop("evaluated!"))), error = identity)
    expect_s3_class(e, "zumsgpack_invalid_argument")
    expect_identical(e$arg, "simplify")
    e <- tryCatch(read(max_items = quote(stop("evaluated!"))), error = identity)
    expect_s3_class(e, "zumsgpack_invalid_argument")
    expect_identical(e$arg, "max_items")
  }
})

test_that("limits in messages are written in full, whatever the session's options (#70)", {
  inputs <- list(
    depth = list(hex_raw("91 91 91 c0"), list(max_depth = 2)),
    items = list(hex_raw("93 01 02 03"), list(max_items = 3)),
    size = list(hex_raw("93 01 02 03"), list(max_size = 3)),
    cells = list(hex_raw("92 81 a1 61 01 81 a1 62 02"), list(data_frame = TRUE, max_cells = 3))
  )
  message_of <- function(x, opts) {
    tryCatch(do.call(msgpack_decode, c(list(x), opts)), error = conditionMessage)
  }
  plain <- lapply(inputs, function(k) message_of(k[[1]], k[[2]]))
  expect_identical(plain$depth, "MessagePack nested deeper than max_depth = 2 at byte 2")
  withr::local_options(scipen = -5, OutDec = ",", digits = 3)
  hostile <- lapply(inputs, function(k) message_of(k[[1]], k[[2]]))
  expect_identical(hostile, plain)
})

test_that("a value the encoder refuses as an argument names `x` as arg (#81)", {
  s <- "caf\xc3\xa9"
  Encoding(s) <- "bytes"
  for (x in list(s, list(a = s), list(1, list(s)))) {
    e <- expect_error(msgpack_encode(x), class = "zumsgpack_invalid_argument")
    expect_identical(e$arg, "x")
    expect_identical(e$status, "ZMP_ERR_INVALID_VALUE")
  }
  e <- expect_error(msgpack_encode_seq(list(1, s)), class = "zumsgpack_invalid_argument")
  expect_identical(e$arg, "x")
})

test_that("a message names what a non-raw input is, with its article (#97)", {
  msg <- function(x) conditionMessage(tryCatch(msgpack_decode(x), error = identity))
  expect_match(msg(1L), "not an integer vector", fixed = TRUE)
  expect_match(msg("a"), "not a character vector", fixed = TRUE)
  expect_match(msg(list()), "not a list", fixed = TRUE)
  expect_match(msg(globalenv()), "not an object of type environment", fixed = TRUE)
  expect_match(msg(identity), "not an object of type closure", fixed = TRUE)
  expect_match(msg(NULL), "not NULL", fixed = TRUE)
})
