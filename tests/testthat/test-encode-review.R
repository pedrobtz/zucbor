# The encoder's fixes from the Stage 13 review (#32): data frame columns,
# text, interrupts, messages and the error branches no test reached.

# ---- data frame columns ---------------------------------------------------------

test_that("a data frame column that is a data frame or POSIXlt is refused (#52)", {
  refused <- function(x, class = "zumsgpack_unsupported_type") {
    e <- expect_error(msgpack_encode(x), class = class)
    expect_identical(e$status, if (class == "zumsgpack_unsupported_type")
      "ZMP_ERR_UNSUPPORTED_TYPE" else "ZMP_ERR_INVALID_VALUE")
  }
  # A nested data frame with as many rows as columns, and with fewer.
  d <- data.frame(id = 1:2)
  d$inner <- data.frame(a = c(10, 20), b = c(30, 40))
  refused(d)
  d3 <- data.frame(id = 1:3)
  d3$inner <- data.frame(a = 1:3, b = 4:6)
  refused(d3)
  # A tibble holding a tibble, with the classes tibble gives them.
  tbl <- function(x, n) structure(x, class = c("tbl_df", "tbl", "data.frame"),
                                  row.names = c(NA, -n))
  refused(tbl(list(id = 1:2, inner = tbl(list(a = c(10, 20), b = c(30, 40)), 2L)), 2L))
  # POSIXlt has 11 fields, so at 11 rows the lengths agree.
  lt <- as.POSIXlt(utc(0:10), tz = "UTC")
  expect_length(unclass(lt), 11L)
  d11 <- data.frame(id = 1:11)
  d11$t <- lt
  expect_s3_class(d11$t, "POSIXlt")
  refused(d11)
  d2 <- data.frame(id = 1:2)
  d2$t <- lt[1:2]
  refused(d2)
  # Columns of a type with no row-by-row form.
  frame <- function(...) structure(list(...), row.names = 1:2, class = "data.frame")
  for (col in list(NULL, identity, globalenv(), as.raw(1:2), c(1i, 2i), quote(a))) {
    refused(frame(a = 1:2, b = col))
  }
  refused(frame(a = 1:2, m = msgpack_map(list(1L, 2L), list(3L, 4L))))
  refused(frame(a = 1:2, x = msgpack_ext(1, raw(2))))
  # The row count is the row names': a column of another length is refused.
  refused(structure(list(a = 1:3), row.names = 1:2, class = "data.frame"),
          "zumsgpack_invalid_argument")
  refused(structure(list(a = 1:2, b = 1:3), row.names = 1:2, class = "data.frame"),
          "zumsgpack_invalid_argument")
  expect_msgpack(structure(list(), names = character(), row.names = c(NA, -3L),
                           class = "data.frame"), "93 80 80 80")
  # A list column of data frames is fine: each cell is its own array of rows.
  d$inner <- list(data.frame(a = 1L), data.frame(a = 2L))
  expect_msgpack(d, paste("92 82 a2 69 64 01 a5 69 6e 6e 65 72 91 81 a1 61 01",
                          "82 a2 69 64 02 a5 69 6e 6e 65 72 91 81 a1 61 02"))
})

test_that("a data frame column of a class the encoder does not know goes through as_msgpack() once (#54)", {
  n <- 0L
  local_mocked_s3_method("as_msgpack", "zmp_test_temp", function(x, ...) {
    n <<- n + 1L
    paste0(unclass(x), "K")
  })
  temp <- structure(c(1, 2), class = "zmp_test_temp")
  df <- data.frame(id = 1:2)
  df$t <- temp
  expect_msgpack(df, "92 82 a1 74 a2 31 4b a2 69 64 01 82 a1 74 a2 32 4b a2 69 64 02")
  expect_identical(n, 1L)
  # The column and the same vector in a list take the same route: row i is
  # element i of the method's result.
  expect_msgpack(list(t = temp), "81 a1 74 92 a2 31 4b a2 32 4b")
  expect_identical(msgpack_encode(df), msgpack_encode(data.frame(id = 1:2, t = c("1K", "2K"))))
  # A list result: each cell is a value, converted in turn.
  local_mocked_s3_method("as_msgpack", "zmp_test_cells", function(x, ...)
    lapply(unclass(x), function(v) structure(v, class = "zmp_test_temp")))
  df$t <- structure(c(3, 4), class = "zmp_test_cells")
  expect_msgpack(df, "92 82 a1 74 a2 33 4b a2 69 64 01 82 a1 74 a2 34 4b a2 69 64 02")
  # I() alone is not a class; a class without a method is its underlying type.
  df$t <- I(c(5, 6))
  expect_msgpack(df, "92 82 a1 74 05 a2 69 64 01 82 a1 74 06 a2 69 64 02")
  df$t <- structure(c(5, 6), class = "zmp_test_no_method")
  expect_msgpack(df, "92 82 a1 74 05 a2 69 64 01 82 a1 74 06 a2 69 64 02")
  # A result without one element per row, or not a column, is refused.
  local_mocked_s3_method("as_msgpack", "zmp_test_short", function(x, ...) "one")
  df$t <- structure(1:2, class = "zmp_test_short")
  expect_error(msgpack_encode(df), class = "zumsgpack_invalid_argument")
  local_mocked_s3_method("as_msgpack", "zmp_test_frame", function(x, ...)
    data.frame(a = unclass(x)))
  df$t <- structure(1:2, class = "zmp_test_frame")
  expect_error(msgpack_encode(df), class = "zumsgpack_unsupported_type")
  # A method returning its own class is an error here as in a list.
  local_mocked_s3_method("as_msgpack", "zmp_test_same", function(x, ...)
    structure(rev(unclass(x)), class = class(x)))
  df$t <- structure(1:2, class = "zmp_test_same")
  expect_error(msgpack_encode(df), class = "zumsgpack_unsupported_type")
  expect_error(msgpack_encode(list(t = df$t)), class = "zumsgpack_unsupported_type")
  # Classes the encoder writes itself never reach as_msgpack().
  local_mocked_s3_method("as_msgpack", "factor", function(x, ...) stop("not called"))
  expect_msgpack(data.frame(f = factor("a")), "91 81 a1 66 a1 61")
  # An S4 column is refused unless a method converts it, as a value is (#61).
  where <- new.env()
  cash <- methods::setClass("zmpTestCash", contains = "numeric", where = where)
  withr::defer(methods::removeClass("zmpTestCash", where = where))
  df <- data.frame(id = 1:2)
  df$t <- cash(c(1, 2))
  expect_true(isS4(df$t))
  expect_error(msgpack_encode(df), class = "zumsgpack_unsupported_type")
  local_mocked_s3_method("as_msgpack", "zmpTestCash", function(x, ...) x@.Data * 10)
  expect_msgpack(df, "92 82 a1 74 0a a2 69 64 01 82 a1 74 14 a2 69 64 02")
})

test_that("a zero-row data frame is one level of max_depth, as list() is (#72)", {
  wrap <- function(x, n) {
    for (i in seq_len(n)) x <- list(x)
    x
  }
  frames <- list(data.frame(), data.frame(a = integer(), b = character()),
                 data.frame(a = 1L), data.frame(row.names = 1:2))
  for (df in frames) {
    label <- paste(nrow(df), "rows,", ncol(df), "columns")
    if (nrow(df) == 0L) {
      expect_identical(msgpack_encode(df, max_depth = 1), hex_raw("90"), info = label)
      expect_identical(msgpack_encode(df), msgpack_encode(list()), info = label)
    }
    # At d - 1, d and d + 1 of max_depth = 4: encodable exactly when the
    # decoder reads it at the same max_depth.
    for (n in 1:4) {
      x <- wrap(df, n)
      bytes <- tryCatch(msgpack_encode(x, max_depth = 4), zumsgpack_depth_limit = function(e) NULL)
      decodable <- msgpack_validate(msgpack_encode(x, max_depth = 20), max_depth = 4)
      expect_identical(!is.null(bytes), decodable, info = paste(label, "in", n, "lists"))
    }
  }
})
