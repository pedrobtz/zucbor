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
