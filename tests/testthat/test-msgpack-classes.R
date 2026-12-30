test_that("msgpack_map() pairs keys and values", {
  m <- msgpack_map(list(1L, "a"), list(TRUE, NULL))
  expect_s3_class(m, "msgpack_map")
  expect_length(m, 2L)
  expect_identical(unclass(m)$keys, list(1L, "a"))
  expect_error(msgpack_map(list(1), list()), class = "zumsgpack_invalid_argument")
  expect_output(print(m), "<msgpack_map: 2 entries>")
})

test_that("msgpack_map() takes one msgpack value as one key or value, not as its parts (#95)", {
  e <- msgpack_ext(1, as.raw(2))
  inner <- msgpack_map(list("a"), list(1L))
  for (one in list(e, inner, data.frame(a = 1:2))) {
    expect_error(msgpack_map(one, list(1)), class = "zumsgpack_invalid_argument")
    expect_error(msgpack_map(list(1), one), class = "zumsgpack_invalid_argument")
  }
  # Wrapped in a list, each is one key or one value, written whole.
  m <- msgpack_map(list(e), list(inner))
  expect_identical(msgpack_encode(m), as.raw(c(0x81, 0xd4, 0x01, 0x02, 0x81, 0xa1, 0x61, 0x01)))
})

test_that("msgpack_ext() checks its type and data", {
  e <- msgpack_ext(-1, as.raw(1:4))
  expect_identical(unclass(e), list(type = -1L, data = as.raw(1:4)))
  expect_identical(format(e), "ext(-1, h'01020304')")
  for (bad in list(128, -129, 1.5, NA, "1", c(1, 2)))
    expect_error(msgpack_ext(bad), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_ext(1, 1:3), class = "zumsgpack_invalid_argument")
  expect_output(print(e), "<msgpack_ext type -1, 4 bytes>")
})

test_that("msgpack_ext(-1, ) takes only a valid timestamp payload (#57)", {
  for (n in 0:13) {
    if (n %in% c(4L, 8L, 12L)) {
      expect_identical(unclass(msgpack_ext(-1, raw(n)))$data, raw(n), info = paste(n))
    } else {
      e <- expect_error(msgpack_ext(-1, raw(n)), class = "zumsgpack_invalid_argument", info = paste(n))
      expect_identical(e$arg, "data")
    }
  }
  for (n in c(8L, 12L)) {
    expect_s3_class(msgpack_ext(-1, ts_payload(n, 999999999)), "msgpack_ext")
    expect_error(msgpack_ext(-1, ts_payload(n, 1e9)), class = "zumsgpack_invalid_argument")
    expect_error(msgpack_ext(-1, ts_payload(n, 2^30 - 1)), class = "zumsgpack_invalid_argument")
  }
  # Other types take any payload.
  expect_s3_class(msgpack_ext(-2, raw(3)), "msgpack_ext")
  expect_s3_class(msgpack_ext(1, ts_payload(8L, 1e9)), "msgpack_ext")
})

test_that("msgpack_bigint() keeps canonical decimal text", {
  b <- msgpack_bigint(c("18446744073709551615", "-0", NA))
  expect_identical(as.character(b), c("18446744073709551615", "0", NA))
  expect_identical(msgpack_bigint(2^53), msgpack_bigint("9007199254740992"))
  expect_identical(as.numeric(msgpack_bigint("12")), 12)
  expect_identical(b[1], msgpack_bigint("18446744073709551615"))
  for (bad in list("01", "1.0", "+1", 2^53 + 2, 1.5, TRUE))
    expect_error(msgpack_bigint(bad), class = "zumsgpack_invalid_argument")
  expect_output(print(b), "<msgpack_bigint\\[3\\]>")
})

test_that("msgpack_bigint keeps its class through as.list(), [[, c() and rep() (#58)", {
  b <- msgpack_bigint(c("18446744073709551615", "1"))
  one <- msgpack_bigint("18446744073709551615")
  expect_identical(b[[1]], one)
  expect_identical(as.list(b), list(one, msgpack_bigint("1")))
  expect_identical(c(b, b), msgpack_bigint(rep(c("18446744073709551615", "1"), 2)))
  expect_identical(rep(b, 2), c(b, b))
  expect_identical(rep(b, each = 2), b[c(1, 1, 2, 2)])
  expect_identical(rep_len(b, 3), b[c(1, 2, 1)])
  # Whole numbers and decimal text join a bigint; NULL is dropped.
  expect_identical(c(b, 7L, -2, "-9223372036854775808", NA, NULL),
                   msgpack_bigint(c("18446744073709551615", "1", "7", "-2",
                                    "-9223372036854775808", NA)))
  for (bad in list(1.5, "01", TRUE, list(1), 2^53 + 2)) {
    e <- expect_error(c(b, bad), class = "zumsgpack_invalid_argument")
    expect_identical(e$arg, "...")
  }
  # Each keeps writing integers: uint 64 and fixint 1, never str.
  expect_msgpack(b[[1]], "cf ff ff ff ff ff ff ff ff")
  expect_msgpack(c(b, b), "94 cf ff ff ff ff ff ff ff ff 01 cf ff ff ff ff ff ff ff ff 01")
  expect_msgpack(rep(b, 2), "94 cf ff ff ff ff ff ff ff ff 01 cf ff ff ff ff ff ff ff ff 01")
  expect_msgpack(as.list(b), "92 cf ff ff ff ff ff ff ff ff 01")
  wide <- msgpack_decode(hex_raw("cf ff ff ff ff ff ff ff ff"))
  expect_msgpack(c(wide, msgpack_decode(hex_raw("01"))), "92 cf ff ff ff ff ff ff ff ff 01")
})

test_that("msgpack_map() of a msgpack_bigint vector writes integer keys (#58)", {
  b <- msgpack_bigint(c("18446744073709551615", "1"))
  want <- "82 01 a1 62 cf ff ff ff ff ff ff ff ff a1 61"
  expect_msgpack(msgpack_map(b, list("a", "b")), want)
  expect_msgpack(msgpack_map(list(b[1], b[2]), list("a", "b")), want)
  expect_identical(msgpack_encode(msgpack_map(list("a", "b"), b)),
                   msgpack_encode(msgpack_map(list("a", "b"), list(b[1], b[2]))))
  expect_msgpack(msgpack_map(list("a"), b[1]), "81 a1 61 cf ff ff ff ff ff ff ff ff")
})

test_that("msgpack_bigint() reads an integer64 by its digits, not its bits (#66)", {
  # bit64's integer64 is a double holding the integer's bits; its
  # as.character() method gives the digits. Mocked, so no dependency.
  i64 <- structure(c(4.4e-309, NA, -0.5), class = "integer64")
  local_mocked_s3_method("as.character", "integer64",
                         function(x, ...) c("9007199254740993", NA, "-7"))
  expect_identical(msgpack_bigint(i64), msgpack_bigint(c("9007199254740993", NA, "-7")))
  expect_msgpack(msgpack_bigint(i64)[1], "cf 00 20 00 00 00 00 00 01")
  expect_msgpack(msgpack_bigint(i64)[3], "f9")
})

test_that("msgpack_bigint() of an empty vector is an empty msgpack_bigint (#67)", {
  empty <- msgpack_bigint(character(0))
  expect_identical(msgpack_bigint(integer(0)), empty)
  expect_identical(msgpack_bigint(numeric(0)), empty)
  expect_length(empty, 0L)
  expect_identical(msgpack_bigint(c(NA, 3)), msgpack_bigint(c(NA, "3")))
})

test_that("msgpack_bigint compares exactly, by value, not by text (#67)", {
  b <- msgpack_bigint(c("9", "10", "-5", "-10", "0", "18446744073709551615", NA))
  ten <- msgpack_bigint("10")
  expect_identical(b < ten, c(TRUE, FALSE, TRUE, TRUE, TRUE, FALSE, NA))
  expect_identical(b <= ten, c(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, NA))
  expect_identical(b > ten, c(FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, NA))
  expect_identical(b >= ten, c(FALSE, TRUE, FALSE, FALSE, FALSE, TRUE, NA))
  expect_identical(b == ten, c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, NA))
  expect_identical(b != ten, c(TRUE, FALSE, TRUE, TRUE, TRUE, TRUE, NA))
  # Signs and lengths: -10 < -9 < -5 < 0 < 9 < 10 < 2^64 - 1.
  expect_identical(msgpack_bigint("-10") < msgpack_bigint("-9"), TRUE)
  expect_identical(msgpack_bigint("-5") < msgpack_bigint("-10"), FALSE)
  expect_identical(msgpack_bigint("-1") < msgpack_bigint("0"), TRUE)
  expect_identical(msgpack_bigint("18446744073709551615") > msgpack_bigint("18446744073709551614"), TRUE)
  expect_identical(msgpack_bigint("-9223372036854775808") < msgpack_bigint("-9223372036854775807"), TRUE)
  # Beyond 2^53, where doubles would tie.
  expect_identical(msgpack_bigint("9007199254740993") == msgpack_bigint("9007199254740992"), FALSE)
  expect_identical(msgpack_bigint("9007199254740993") > msgpack_bigint("9007199254740992"), TRUE)
  # The other side may be a whole number or decimal text, recycled.
  expect_identical(b == 10, b == ten)
  expect_identical(10L > b, b < ten)
  expect_identical(b == "10", b == ten)
  for (bad in list(1.5, "1.0", TRUE, 2^60)) {
    expect_error(b == bad, class = "zumsgpack_invalid_argument")
  }
})

test_that("msgpack_bigint sorts exactly, and refuses arithmetic (#67)", {
  b <- msgpack_bigint(c("9", "10", "-5", "18446744073709551615", "-10", "9", NA))
  expect_identical(sort(b), msgpack_bigint(c("-10", "-5", "9", "9", "10", "18446744073709551615")))
  expect_identical(sort(b, decreasing = TRUE), rev(sort(b)))
  expect_identical(order(b), c(5L, 3L, 1L, 6L, 2L, 4L, 7L))
  expect_identical(xtfrm(b), c(3L, 4L, 2L, 5L, 1L, 3L, NA))
  expect_identical(range(b, na.rm = TRUE), msgpack_bigint(c("-10", "18446744073709551615")))
  expect_identical(min(b, na.rm = TRUE), msgpack_bigint("-10"))
  expect_identical(max(b[1:2]), msgpack_bigint("10"))
  expect_identical(max(b), msgpack_bigint(NA_character_))
  expect_identical(rank(b[1:3]), c(2, 3, 1))
  calls <- alist(b + 1, b - b, -b, b * 2, b / 2, b^2, b %% 2, b %/% 2, !b, b & TRUE,
                 sum(b), prod(b), abs(b), round(b), cumsum(b), any(b))
  for (cl in calls) {
    e <- expect_error(eval(cl), class = "zumsgpack_invalid_argument", info = deparse(cl))
    expect_match(conditionMessage(e), "as.double()", fixed = TRUE, info = deparse(cl))
  }
  # as.double() is the documented way out, rounding beyond 2^53.
  expect_identical(as.double(b[1:3]) + 1, c(10, 11, -4))
})

test_that("msgpack_map labels its keys unambiguously, whatever the options (#75)", {
  m <- labelled_map()
  labels <- map_labels(m)
  expect_length(labels, length(m))
  expect_false(anyDuplicated(labels) > 0)
  expect_identical(labels[1:2], c("[[1]]", "[[\"1\"]]"))
  expect_identical(labels[3:5], c("[[0.30000000000000004]]", "[[0.3]]", "[[123456789.123]]"))
  expect_identical(labels[6:8], c("[[1e-20]]", "[[9223372036854775808]]", "[[1e+300]]"))
  expect_identical(labels[12:14], c("[[\"a\\nb\"]]", "[[\"q\\\"\\\\\"]]", "[[\"\\u202e\"]]"))
  withr::local_options(OutDec = ",", digits = 3, scipen = -5)
  expect_identical(map_labels(m), labels)
  expect_snapshot(print(m))
})

test_that("msgpack_map labels a whole double key beyond 2^53 in its exact digits (#137)", {
  # R's sprintf("%.0f") is not exact there on Windows arm64, which labelled
  # 2^63 as 9223372036854776028. The oracle is the decoder's own decimal
  # text of the integer the encoder writes for each key.
  withr::local_seed(137)
  n <- 300
  x <- (2^52 + floor(runif(n) * 2^52)) * 2^sample(1:11, n, TRUE)
  x <- c(ifelse(seq_len(n) %% 2 == 0 & x < 2^63, -x, x),
         2^53 + 2, 2^63, -2^63, 2^64 - 2048, -(2^63 - 1024))
  x <- unique(x)
  want <- unclass(msgpack_decode(msgpack_encode(x), big_integers = "bigint"))
  expect_identical(length(want), length(x))
  m <- msgpack_map(as.list(x), rep(list(TRUE), length(x)))
  expect_identical(map_labels(m), paste0("[[", want, "]]"))
})
