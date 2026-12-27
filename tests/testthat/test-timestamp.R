# The timestamp extension, design sections 6.1, 7.1 and 8 rule 5.

test_that("every suite timestamp decodes to its instant, in UTC", {
  s <- suite()
  s <- s[s$type == "timestamp", ]
  expect_gt(nrow(s), 15L)
  for (i in seq_len(nrow(s))) {
    v <- eval(str2lang(s$value[i]))
    got <- msgpack_decode(hex_raw(s$hex[i]))
    expect_identical(got, ts_value(as.numeric(v[[1]]), as.numeric(v[[2]])), info = s$hex[i])
  }
})

test_that("ext = \"keep\" leaves a timestamp as msgpack_ext", {
  expect_identical(dec("d6 ff 00 00 00 01", ext = "keep"), msgpack_ext(-1, as.raw(c(0, 0, 0, 1))))
  # ... and other exts are msgpack_ext either way.
  expect_identical(dec("d4 05 00"), msgpack_ext(5, raw(1)))
})

test_that("timestamps in an array simplify to POSIXct", {
  x <- dec("93 d6 ff 00 00 00 01 c0 d6 ff 00 00 00 02")
  expect_identical(x, utc(c(1, NA, 2)))
  expect_identical(dec("91 d6 ff 00 00 00 01"), I(utc(1)))
  expect_identical(dec("92 d6 ff 00 00 00 01 01"), list(utc(1), 1L))
})

test_that("POSIXct encodes as the smallest timestamp that holds it", {
  expect_msgpack(utc(0), "d6 ff 00 00 00 00")
  expect_msgpack(utc(2^32 - 1), "d6 ff ff ff ff ff")
  expect_msgpack(utc(2^32), "d7 ff 00 00 00 01 00 00 00 00")
  expect_msgpack(utc(0.25), "d7 ff 3b 9a ca 00 00 00 00 00")
  expect_msgpack(utc(2^34 - 1), "d7 ff 00 00 00 03 ff ff ff ff")
  expect_msgpack(utc(2^34), "c7 0c ff 00 00 00 00 00 00 00 04 00 00 00 00")
  expect_msgpack(utc(-1), "c7 0c ff 00 00 00 00 ff ff ff ff ff ff ff ff")
  # Before 1970: seconds floor, nanoseconds are never negative.
  expect_msgpack(utc(-1.5), "c7 0c ff 1d cd 65 00 ff ff ff ff ff ff ff fe")
  expect_msgpack(utc(NA_real_), "c0")
  expect_msgpack(utc(c(0, NA)), "92 d6 ff 00 00 00 00 c0")
  # Integer-typed POSIXct, as some packages make.
  expect_msgpack(structure(1L, class = c("POSIXct", "POSIXt")), "d6 ff 00 00 00 01")
})

test_that("nanoseconds round to the nearest and carry at a second", {
  # 1 - 2^-40 is within half a nanosecond of 1: it is the whole second 1.
  expect_msgpack(utc(1 - 2^-40), "d6 ff 00 00 00 01")
  # 2^-31 s is 0.4656... ns: rounds to 0.
  expect_msgpack(utc(2^-31), "d6 ff 00 00 00 00")
  expect_msgpack(utc(2^-29), "d7 ff 00 00 00 08 00 00 00 00")     # 1.86 ns -> 2
})

test_that("Date is a timestamp at midnight UTC and reads back as POSIXct", {
  expect_msgpack(as.Date("1970-01-02"), "d6 ff 00 01 51 80")      # 86400 s
  expect_msgpack(as.Date(NA), "c0")
  expect_identical(msgpack_decode(msgpack_encode(as.Date("2024-02-29"))),
                   utc(as.numeric(as.Date("2024-02-29")) * 86400))
  expect_msgpack(as.Date("1900-01-01"), "c7 0c ff 00 00 00 00 ff ff ff ff 7c 55 81 80")
})

test_that("a fractional Date is written at midnight UTC of its day (#56)", {
  expect_msgpack(as.Date(0.5), "d6 ff 00 00 00 00")
  # -0.25 is 1969-12-31: -86400 s, a timestamp 96.
  expect_msgpack(as.Date(-0.25), "c7 0c ff 00 00 00 00 ff ff ff ff ff fe ae 80")
  days <- list(as.Date(0.5), as.Date(-0.25), as.Date(45000.75, origin = "1899-12-30"),
               mean(as.Date(c("2026-01-01", "2026-01-02"))), as.Date(c(1.999, -1.001)))
  for (d in days) {
    # The day format() prints, at midnight UTC.
    midnight <- as.POSIXct(format(d), tz = "UTC")
    expect_identical(msgpack_encode(d), msgpack_encode(midnight), info = format(d))
    expect_identical(msgpack_decode(msgpack_encode(d)), un_i(midnight), info = format(d))
  }
  expect_identical(msgpack_encode(data.frame(d = as.Date(c(0.5, 1.5)))),
                   msgpack_encode(data.frame(d = as.Date(c(0, 1)))))
})

test_that("the encoder writes ext -1 only with a valid timestamp payload (#57)", {
  hand <- function(data) structure(list(type = -1L, data = data), class = "msgpack_ext")
  payloads <- c(lapply(0:13, raw), list(ts_payload(8L, 999999999), ts_payload(8L, 1e9),
                                        ts_payload(12L, 999999999), ts_payload(12L, 1e9)))
  for (p in payloads) {
    ok <- length(p) == 4L || (length(p) %in% c(8L, 12L) &&
                                sum(as.numeric(p[1:4]) * 256^(3:0)) %/% (if (length(p) == 8L) 4 else 1) < 1e9)
    for (x in list(hand(p), list(hand(p)))) {
      if (ok) {
        b <- msgpack_encode(x)
        expect_true(msgpack_validate(b), info = raw_hex(p))
        expect_identical(msgpack_decode(b, ext = "keep"), un_i(x), info = raw_hex(p))
      } else {
        e <- expect_error(msgpack_encode(x), class = "zumsgpack_invalid_argument", info = raw_hex(p))
        expect_identical(e$status, "ZMP_ERR_INVALID_VALUE")
      }
    }
  }
  # A valid layout that is not the smallest is written as given.
  expect_msgpack(hand(as.raw(c(0, 0, 0, 0, 0, 0, 0, 1))), "d7 ff 00 00 00 00 00 00 00 01")
  # ... and so is one an as_msgpack() method returns, or refused the same way.
  local_mocked_s3_method("as_msgpack", "zmp_test_stamp", function(x, ...) hand(unclass(x)))
  expect_msgpack(structure(raw(4), class = "zmp_test_stamp"), "d6 ff 00 00 00 00")
  expect_error(msgpack_encode(structure(raw(5), class = "zmp_test_stamp")),
               class = "zumsgpack_invalid_argument")
})

test_that("an instant beyond 64-bit seconds is unrepresentable", {
  for (v in c(Inf, -Inf, 2^63, -2^63 - 2^11)) {
    e <- expect_error(msgpack_encode(utc(v)), class = "zumsgpack_unrepresentable")
    expect_identical(e$status, "ZMP_ERR_UNREPRESENTABLE")
  }
  expect_msgpack(utc(-2^63), "c7 0c ff 00 00 00 00 80 00 00 00 00 00 00 00")
})

test_that("the last instant below 2^63 s encodes, on both sides of the bound (#42)", {
  # 2^63 - 1024 is the largest double below 2^63; its seconds are
  # 0x7ffffffffffffc00.
  x <- utc(2^63 - 1024)
  expect_msgpack(x, "c7 0c ff 00 00 00 00 7f ff ff ff ff ff fc 00")
  expect_identical(msgpack_decode(msgpack_encode(x)), x)
  expect_error(msgpack_encode(utc(2^63)), class = "zumsgpack_unrepresentable")
  # The last whole day whose midnight is below 2^63 s, and the day after.
  # Its midnight, 106751991167300 * 86400, rounds to the double
  # 2^63 - 55296, 0x7fffffffffff2800; the next is 2^63 + 30720.
  day <- floor(2^63 / 86400)
  expect_identical(day, 106751991167300)
  expect_msgpack(as.Date(day), "c7 0c ff 00 00 00 00 7f ff ff ff ff ff 28 00")
  expect_identical(msgpack_decode(msgpack_encode(as.Date(day))), utc(day * 86400))
  expect_error(msgpack_encode(as.Date(day + 1)), class = "zumsgpack_unrepresentable")
})

test_that("a timestamp is one level of depth, as on decode", {
  expect_error(msgpack_encode(list(utc(1)), max_depth = 1), class = "zumsgpack_depth_limit")
  expect_identical(msgpack_encode(list(utc(1)), max_depth = 2), hex_raw("91 d6 ff 00 00 00 01"))
  expect_identical(msgpack_encode(utc(1), max_depth = 1), hex_raw("d6 ff 00 00 00 01"))
})

test_that("suite timestamps whose instant a double holds are fixed points", {
  # Nanoseconds survive a double only where the seconds are small enough;
  # the rest is the documented loss of design section 7.2.
  s <- suite()
  s <- s[s$type == "timestamp", ]
  fixed <- vapply(seq_len(nrow(s)), function(i) {
    b <- hex_raw(s$hex[i])
    identical(msgpack_encode(msgpack_decode(b)), b)
  }, logical(1))
  v <- lapply(s$value, function(t) eval(str2lang(t)))
  whole <- vapply(v, function(t) t[[2]] == 0, logical(1))
  expect_true(all(fixed[whole]), info = paste(s$hex[whole & !fixed], collapse = "; "))
  # Of the cases with nanoseconds, those near the epoch survive too.
  small <- vapply(v, function(t) abs(as.numeric(t[[1]])) < 2^20, logical(1))
  expect_true(all(fixed[small]), info = paste(s$hex[small & !fixed], collapse = "; "))
})

test_that("a \"-1\" handler keeps nanoseconds exactly", {
  fields <- function(data) {
    if (length(data) == 12L) {
      c(sec = sum(as.numeric(data[5:12]) * 256^(7:0)) - if (data[5] >= 0x80) 2^64 else 0,
        nsec = sum(as.numeric(data[1:4]) * 256^(3:0)))
    } else if (length(data) == 8L) {
      hi <- sum(as.numeric(data[1:4]) * 256^(3:0))
      lo <- sum(as.numeric(data[5:8]) * 256^(3:0))
      c(sec = (hi %% 4) * 2^32 + lo, nsec = hi %/% 4)
    } else c(sec = sum(as.numeric(data) * 256^(3:0)), nsec = 0)
  }
  got <- dec("d7 ff a1 dc d7 c8 5a 4a f6 a5", ext_handlers = list("-1" = fields))
  expect_identical(got, c(sec = 1514862245, nsec = 678901234))
})
