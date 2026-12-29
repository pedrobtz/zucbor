# One test per row of design section 7.1, then the rules of section 8.

test_that("NULL and NA of every type are nil", {
  expect_msgpack(NULL, "c0")
  expect_msgpack(NA, "c0")
  expect_msgpack(NA_integer_, "c0")
  expect_msgpack(NA_real_, "c0")
  expect_msgpack(NA_character_, "c0")
  expect_msgpack(c(1L, NA), "92 01 c0")
  expect_msgpack(c(1.5, NA), "92 cb 3f f8 00 00 00 00 00 00 c0")
})

test_that("logicals are true and false", {
  expect_msgpack(TRUE, "c3")
  expect_msgpack(FALSE, "c2")
  expect_msgpack(c(TRUE, FALSE, NA), "93 c3 c2 c0")
})

test_that("integers take the smallest form", {
  cases <- list(
    list(0L, "00"), list(127L, "7f"), list(128L, "cc 80"), list(255L, "cc ff"),
    list(256L, "cd 01 00"), list(65535L, "cd ff ff"), list(65536L, "ce 00 01 00 00"),
    list(.Machine$integer.max, "ce 7f ff ff ff"),
    list(-1L, "ff"), list(-32L, "e0"), list(-33L, "d0 df"), list(-128L, "d0 80"),
    list(-129L, "d1 ff 7f"), list(-32768L, "d1 80 00"), list(-32769L, "d2 ff ff 7f ff"),
    list(-.Machine$integer.max, "d2 80 00 00 01"))
  for (c in cases) expect_msgpack(c[[1]], c[[2]])
})

test_that("whole doubles in range are integers, in the smallest form", {
  expect_msgpack(1, "01")
  expect_msgpack(-7, "f9")
  expect_msgpack(2^31, "ce 80 00 00 00")
  expect_msgpack(2^32, "cf 00 00 00 01 00 00 00 00")
  expect_msgpack(-2^31 - 1, "d3 ff ff ff ff 7f ff ff ff")
  expect_msgpack(-2^63, "d3 80 00 00 00 00 00 00 00")
  expect_msgpack(2^64 - 2048, "cf ff ff ff ff ff ff f8 00")
  # Outside -2^63 .. 2^64 - 1, and -0: floats.
  expect_msgpack(2^64, "cb 43 f0 00 00 00 00 00 00")
  expect_msgpack(-2^63 - 2048, "cb c3 e0 00 00 00 00 00 01")
  expect_msgpack(neg_zero(), "cb 80 00 00 00 00 00 00 00")
  expect_identical(msgpack_encode(1L), msgpack_encode(1))
})

test_that("other doubles are float 64, NaN canonical", {
  expect_msgpack(1.5, "cb 3f f8 00 00 00 00 00 00")
  expect_msgpack(Inf, "cb 7f f0 00 00 00 00 00 00")
  expect_msgpack(-Inf, "cb ff f0 00 00 00 00 00 00")
  expect_msgpack(NaN, "cb 7f f8 00 00 00 00 00 00")
  # A NaN with the sign bit and a payload, as x86 makes 0/0: still canonical.
  odd_nan <- f64("fff8000000001234")
  expect_true(is.nan(odd_nan))
  expect_msgpack(odd_nan, "cb 7f f8 00 00 00 00 00 00")
})

test_that("floats = \"shortest\" writes float 32 when it is exact", {
  expect_msgpack(0.5, "ca 3f 00 00 00", floats = "shortest")
  expect_msgpack(Inf, "ca 7f 80 00 00", floats = "shortest")
  expect_msgpack(NaN, "ca 7f c0 00 00", floats = "shortest")
  expect_msgpack(f32("3dcccccd"), "ca 3d cc cc cd", floats = "shortest")
  expect_msgpack(f64("3fb999999999999a"), "cb 3f b9 99 99 99 99 99 9a", floats = "shortest")
  expect_msgpack(f64("7e37e43c8800759c"), "cb 7e 37 e4 3c 88 00 75 9c", floats = "shortest")
  # Whole doubles are integers either way.
  expect_msgpack(2, "02", floats = "shortest")
})

test_that("character is str with the smallest head, UTF-8", {
  expect_msgpack("", "a0")
  expect_msgpack("a", "a1 61")
  expect_msgpack(strrep("x", 31), paste("bf", strrep("78", 31)))
  expect_msgpack(strrep("x", 32), paste("d9 20", strrep("78", 32)))
  expect_msgpack(strrep("x", 256), paste("da 01 00", strrep("78", 256)))
  expect_msgpack(strrep("x", 65536), paste("db 00 01 00 00", strrep("78", 65536)))
  expect_msgpack("€", "a3 e2 82 ac")
  latin1 <- iconv("é", "UTF-8", "latin1")
  expect_identical(Encoding(latin1), "latin1")
  expect_msgpack(latin1, "a2 c3 a9")
  bytes <- "\xff"
  Encoding(bytes) <- "bytes"
  expect_error(msgpack_encode(bytes), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_encode(stats::setNames(list(1), bytes)), class = "zumsgpack_invalid_argument")
})

test_that("raw is one bin with the smallest head", {
  expect_msgpack(raw(), "c4 00")
  expect_msgpack(as.raw(1), "c4 01 01")
  expect_msgpack(as.raw(0:255), paste("c5 01 00", raw_hex(as.raw(0:255))))
  big <- as.raw(rep(7, 65536))
  expect_identical(msgpack_encode(big)[1:5], hex_raw("c6 00 01 00 00"))
  expect_msgpack(list(as.raw(1), as.raw(2)), "92 c4 01 01 c4 01 02")
})

test_that("factors are their labels", {
  expect_msgpack(factor(c("b", "a", NA)), "93 a1 62 a1 61 c0")
  expect_msgpack(factor("a"), "a1 61")
})

test_that("a factor's NA level is nil, as its label is (#53)", {
  f <- factor(c("a", NA), exclude = NULL)
  expect_true(anyNA(levels(f)))
  expect_msgpack(f, "92 a1 61 c0")
  expect_identical(msgpack_encode(f), msgpack_encode(as.character(f)))
  g <- addNA(factor(c("b", NA)))
  expect_msgpack(g, "92 a1 62 c0")
  expect_identical(msgpack_encode(g), msgpack_encode(as.character(g)))
  # As a scalar, a named factor, a data frame column and a map key.
  expect_msgpack(f[2], "c0")
  expect_msgpack(stats::setNames(f, c("x", "y")), "82 a1 78 a1 61 a1 79 c0")
  df <- data.frame(f = f)
  expect_msgpack(df, "92 81 a1 66 a1 61 81 a1 66 c0")
  expect_identical(msgpack_encode(df), msgpack_encode(data.frame(f = as.character(f))))
  expect_msgpack(msgpack_map(list(f[2]), list(1L)), "81 c0 01")
})

test_that("msgpack_bigint is an integer within 64 bits, refused beyond", {
  expect_msgpack(msgpack_bigint("18446744073709551615"), "cf ff ff ff ff ff ff ff ff")
  expect_msgpack(msgpack_bigint("-9223372036854775808"), "d3 80 00 00 00 00 00 00 00")
  expect_msgpack(msgpack_bigint("5"), "05")
  expect_msgpack(msgpack_bigint(c("-1", NA)), "92 ff c0")
  for (b in c("18446744073709551616", "-9223372036854775809", strrep("9", 40))) {
    e <- expect_error(msgpack_encode(msgpack_bigint(b)), class = "zumsgpack_unrepresentable")
    expect_identical(e$status, "ZMP_ERR_UNREPRESENTABLE")
  }
})

test_that("msgpack_ext is fixext or the smallest ext", {
  expect_msgpack(msgpack_ext(1, as.raw(9)), "d4 01 09")
  expect_msgpack(msgpack_ext(1, raw(2)), "d5 01 00 00")
  expect_msgpack(msgpack_ext(1, raw(4)), "d6 01 00 00 00 00")
  expect_msgpack(msgpack_ext(1, raw(8)), paste("d7 01", strrep("00", 8)))
  expect_msgpack(msgpack_ext(1, raw(16)), paste("d8 01", strrep("00", 16)))
  expect_msgpack(msgpack_ext(-2, raw()), "c7 00 fe")
  expect_msgpack(msgpack_ext(1, raw(3)), "c7 03 01 00 00 00")
  expect_msgpack(msgpack_ext(-128, raw(17)), paste("c7 11 80", strrep("00", 17)))
  expect_identical(msgpack_encode(msgpack_ext(1, raw(256)))[1:4], hex_raw("c8 01 00 01"))
  expect_identical(msgpack_encode(msgpack_ext(1, raw(65536)))[1:6], hex_raw("c9 00 01 00 00 01"))
})

test_that("every head width is written at its limit and one past it (#88)", {
  # The heads as Python's msgpack 1.1.1 reads them back: each encoding below
  # decoded there to a value of the same length.
  keys <- function(n) sprintf("k%05d", seq_len(n))
  map <- function(n) stats::setNames(as.list(rep(1L, n)), keys(n))
  cases <- list(
    list(strrep("x", 31), "bf"), list(strrep("x", 32), "d9 20"),
    list(strrep("x", 255), "d9 ff"), list(strrep("x", 256), "da 01 00"),
    list(strrep("x", 65535), "da ff ff"), list(strrep("x", 65536), "db 00 01 00 00"),
    list(raw(255), "c4 ff"), list(raw(256), "c5 01 00"),
    list(raw(65535), "c5 ff ff"), list(raw(65536), "c6 00 01 00 00"),
    list(rep(0L, 15), "9f"), list(rep(0L, 16), "dc 00 10"),
    list(rep(0L, 65535), "dc ff ff"), list(rep(0L, 65536), "dd 00 01 00 00"),
    list(map(15), "8f"), list(map(16), "de 00 10"),
    list(map(65535), "de ff ff"), list(map(65536), "df 00 01 00 00"),
    list(msgpack_ext(1, raw(16)), "d8 01"), list(msgpack_ext(1, raw(17)), "c7 11 01"),
    list(msgpack_ext(1, raw(255)), "c7 ff 01"), list(msgpack_ext(1, raw(256)), "c8 01 00 01"),
    list(msgpack_ext(1, raw(65535)), "c8 ff ff 01"),
    list(msgpack_ext(1, raw(65536)), "c9 00 01 00 00 01"))
  for (c in cases) {
    b <- msgpack_encode(c[[1]])
    head <- hex_raw(c[[2]])
    expect_identical(raw_hex(b[seq_along(head)]), raw_hex(head), info = c[[2]])
    # The whole encoding: the head, then exactly the payload or elements.
    expect_true(msgpack_validate(b, max_items = Inf), info = c[[2]])
    expect_identical(un_i(msgpack_decode(b, max_items = Inf)), c[[1]], info = c[[2]])
  }
})

test_that("unnamed lists and vectors are arrays, with the smallest head", {
  expect_msgpack(list(), "90")
  expect_msgpack(logical(), "90")
  expect_msgpack(1:3, "93 01 02 03")
  expect_msgpack(list(1L, "a", NULL), "93 01 a1 61 c0")
  expect_msgpack(as.list(1:15), paste("9f", raw_hex(as.raw(1:15))))
  expect_msgpack(as.list(1:16), paste("dc 00 10", raw_hex(as.raw(1:16))))
  expect_identical(msgpack_encode(rep(0L, 65536))[1:5], hex_raw("dd 00 01 00 00"))
  # A matrix is a flat array in column-major order.
  expect_msgpack(matrix(1:4, 2), "94 01 02 03 04")
})

test_that("length-one vectors are scalars unless I() or auto_unbox = FALSE", {
  expect_msgpack(1L, "01")
  expect_msgpack(I(1L), "91 01")
  expect_msgpack(1L, "91 01", auto_unbox = FALSE)
  expect_msgpack(list(1L), "91 01")
})

test_that("fully named lists and vectors are maps with sorted str keys", {
  expect_msgpack(list(b = 1L, a = 2L), "82 a1 61 02 a1 62 01")
  expect_msgpack(c(b = 1L, a = 2L), "82 a1 61 02 a1 62 01")
  # Shorter str keys sort first: their heads are smaller.
  expect_msgpack(list(aa = 1L, b = 2L), "82 a1 62 02 a2 61 61 01")
  key32 <- strrep("k", 32)
  x <- stats::setNames(list(1L, 2L), c(key32, "z"))
  expect_msgpack(x, paste("82 a1 7a 02 d9 20", strrep("6b", 32), "01"))
  expect_msgpack(structure(list(), names = character()), "80")
  expect_identical(msgpack_encode(stats::setNames(as.list(1:16), letters[1:16]))[1:3],
                   hex_raw("de 00 10"))
})

test_that("names that cannot be keys are refused", {
  expect_error(msgpack_encode(list(a = 1, 2)), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_encode(stats::setNames(list(1, 2), c("a", NA))),
               class = "zumsgpack_invalid_argument")
  e <- expect_error(msgpack_encode(list(a = 1, a = 2)), class = "zumsgpack_duplicate_key")
  expect_identical(e$status, "ZMP_ERR_DUPLICATE_KEY")
})

test_that("msgpack_map keys are sorted by their encoded bytes", {
  m <- msgpack_map(list("a", 1L, -1L, as.raw(0), list(1L)), list(1L, 2L, 3L, 4L, 5L))
  # 01 < 91 01 < a1 61 < c4 01 00 < ff
  expect_msgpack(m, "85 01 02 91 01 05 a1 61 01 c4 01 00 04 ff 03")
  expect_error(msgpack_encode(msgpack_map(list(1L, 1), list(1, 2))),
               class = "zumsgpack_duplicate_key")
  expect_msgpack(msgpack_map(), "80")
})

test_that("msgpack_map keys are encoded unboxed whatever auto_unbox says (#59)", {
  m <- dec("81 01 a1 61")
  expect_s3_class(m, "msgpack_map")
  expect_msgpack(m, "81 01 a1 61")
  expect_msgpack(m, "81 01 91 a1 61", auto_unbox = FALSE)
  expect_msgpack(msgpack_map(list(1L, "a"), list(NULL, NULL)), "82 01 c0 a1 61 c0",
                 auto_unbox = FALSE)
  # A decoded msgpack_map re-encodes to its input at both settings: keys of
  # every shape, nil values.
  hex <- paste("87 01 c0 81 a1 61 01 c0 91 01 c0 91 91 01 c0 92 01 02 c0",
               "c4 01 00 c0 d4 05 00 c0")
  m <- dec(hex)
  expect_s3_class(m, "msgpack_map")
  for (unbox in c(TRUE, FALSE)) {
    expect_identical(raw_hex(msgpack_encode(m, auto_unbox = unbox)), raw_hex(hex_raw(hex)),
                     info = paste("auto_unbox =", unbox))
  }
})

test_that("a msgpack_map or msgpack_ext of another shape is refused before it is read (#60)", {
  map <- function(x) structure(x, class = "msgpack_map")
  ext <- function(x) structure(x, class = "msgpack_ext")
  bad <- list(
    map(list()), map(list(keys = list(1L))),
    map(list(keys = list(1L), values = list(2L), extra = "junk")),
    map(list(list(1L), list(2L), "junk")), map(list(list(1L), list(2L))),
    map(list(values = list(2L), keys = list(1L))), map(list(keys = list(1L), list(2L))),
    map(list(keys = 1L, values = list(2L))), map(list(keys = list(1L, 2L), values = list(3L))),
    map(1L), map("a"),
    ext(list()), ext(list(type = 1L)), ext(list(type = 1L, data = raw(1), extra = 1)),
    ext(list(data = raw(1), type = 1L)), ext(list(1L, raw(1))),
    ext(list(type = "1", data = raw(1))), ext(list(type = 1:2, data = raw(1))),
    ext(list(type = 1L, data = 1L)), ext(list(type = NA_integer_, data = raw(1))),
    ext(list(type = 200L, data = raw(1))), ext(list(type = -129, data = raw(1))),
    ext(list(type = 1.5, data = raw(1))), ext(1L))
  local_mocked_s3_method("as_msgpack", "zmp_test_shape", function(x, ...) unclass(x)[[1]])
  for (b in bad) {
    label <- paste(deparse(unclass(b)), collapse = "")
    for (x in list(b, list(b), list(k = b), structure(list(b), class = "zmp_test_shape"))) {
      e <- expect_error(msgpack_encode(x), class = "zumsgpack_invalid_argument", info = label)
      expect_identical(e$status, "ZMP_ERR_INVALID_VALUE", info = label)
    }
  }
  # The constructors' own shapes, and the decoder's, are accepted.
  expect_msgpack(map(list(keys = list(1L), values = list(2L))), "81 01 02")
  expect_msgpack(ext(list(type = 5, data = raw(1))), "d4 05 00")
  expect_identical(msgpack_encode(dec("81 01 02")), hex_raw("81 01 02"))
  expect_identical(msgpack_encode(dec("d4 05 00")), hex_raw("d4 05 00"))
})

test_that("map order is the same whatever order the entries come in", {
  withr::local_seed(1)
  keys <- c(letters, paste0(letters, letters), strrep("q", 40))
  for (i in 1:20) {
    k <- sample(keys)
    x <- stats::setNames(as.list(seq_along(k)), k)
    expect_identical(msgpack_encode(x),
                     msgpack_encode(x[order(nchar(names(x)), names(x))]))
  }
})

test_that("values with no MessagePack form are refused", {
  bad <- list(1i, function(x) x, globalenv(), as.POSIXlt("2026-01-01", tz = "UTC"),
              quote(a + b), as.name("a"))
  for (b in bad) expect_error(msgpack_encode(b), class = "zumsgpack_unsupported_type")
  expect_error(msgpack_encode(list(a = list(b = 1i))), class = "zumsgpack_unsupported_type")
})

test_that("an S4 object that no as_msgpack() method converts is refused (#61)", {
  where <- new.env()
  money <- methods::setClass("zmpTestMoney", contains = "numeric",
                             slots = c(cur = "character"), where = where)
  bag <- methods::setClass("zmpTestBag", contains = "list", where = where)
  label <- methods::setClass("zmpTestLabel", contains = "character", where = where)
  plain <- methods::setClass("zmpTestPlain", slots = c(a = "numeric"), where = where)
  withr::defer(for (cl in c("zmpTestMoney", "zmpTestBag", "zmpTestLabel", "zmpTestPlain"))
    methods::removeClass(cl, where = where))
  objects <- list(money(5, cur = "EUR"), bag(list(1, 2)), label("a"), plain(a = 1))
  for (x in objects) {
    expect_true(isS4(x))
    for (v in list(x, list(x), list(a = x), msgpack_map(list(x), list(1L)))) {
      e <- expect_error(msgpack_encode(v), class = "zumsgpack_unsupported_type", info = class(x))
      expect_identical(e$status, "ZMP_ERR_UNSUPPORTED_TYPE")
    }
  }
  # One with a method encodes as the method's result.
  local_mocked_s3_method("as_msgpack", "zmpTestMoney",
                         function(x, ...) list(amount = x@.Data, cur = x@cur))
  expect_msgpack(money(5, cur = "EUR"), "82 a3 63 75 72 a3 45 55 52 a6 61 6d 6f 75 6e 74 05")
  expect_msgpack(list(money(5, cur = "EUR")), "91 82 a3 63 75 72 a3 45 55 52 a6 61 6d 6f 75 6e 74 05")
  # A method's result is not converted again: an S4 one is refused.
  local_mocked_s3_method("as_msgpack", "zmpTestLabel", function(x, ...) money(1, cur = "x"))
  expect_error(msgpack_encode(label("a")), class = "zumsgpack_unsupported_type")
})

test_that("the encoder never writes what the decoder refuses at the same max_depth", {
  leaves <- list(1L, msgpack_ext(5, raw(1)), list(1L), c(a = 1L), msgpack_map(list(1L), list(2L)),
                 msgpack_ext(5, raw(20)))
  wrap <- function(x, n) {
    for (i in seq_len(n)) x <- list(x)
    x
  }
  for (leaf in leaves) for (n in 0:4) {
    x <- wrap(leaf, n)
    bytes <- tryCatch(msgpack_encode(x, max_depth = 4), zumsgpack_depth_limit = function(e) NULL)
    decodable <- msgpack_validate(msgpack_encode(x, max_depth = 20), max_depth = 4)
    expect_identical(!is.null(bytes), decodable, info = paste(n, class(leaf)[1]))
  }
  e <- expect_error(msgpack_encode(wrap(1L, 3), max_depth = 2), class = "zumsgpack_depth_limit")
  expect_identical(e$limit, "max_depth")
  expect_identical(e$limit_value, 2)
  expect_error(msgpack_encode(1, max_depth = 0), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_encode(1, max_depth = 1024), class = "zumsgpack_invalid_argument")
})

test_that("msgpack_encode_seq() writes one object per element", {
  expect_msgpack_seq <- function(x, hex) expect_identical(msgpack_encode_seq(x), hex_raw(hex))
  expect_msgpack_seq(list(1L, "a", TRUE), "01 a1 61 c3")
  expect_msgpack_seq(list(), "")
  expect_error(msgpack_encode_seq(1:3), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_encode_seq(msgpack_map()), class = "zumsgpack_invalid_argument")
})

test_that("arguments are checked", {
  expect_error(msgpack_encode(1, auto_unbox = NA), class = "zumsgpack_invalid_argument")
  expect_error(msgpack_encode(1, floats = "half"), class = "zumsgpack_invalid_argument")
})

test_that("an error deep in a map leaves no buffer behind and the next call works", {
  # The output and every key buffer are owned by external pointers, so the
  # longjmp of the error frees them at the next collection; ASan checks it
  # in the sanitizer job, and gctorture here.
  bad <- msgpack_map(list(list(1L, 2L), "b"), list(1L, list(x = 1i)))
  for (i in 1:20) {
    expect_error(msgpack_encode(bad), class = "zumsgpack_unsupported_type")
    expect_identical(msgpack_encode(list(a = 1L)), hex_raw("81 a1 61 01"))
  }
})

test_that("the cross-platform fixture is byte-identical", {
  # A checked-in encoding of mp_mixed_value(), which exercises every encoder
  # path of Stage 3. Every CI platform must produce exactly these bytes:
  # determinism across machines, not only across calls.
  want <- readLines(test_path("fixtures", "msgpack", "encode-stage3.hex"))
  got <- raw_hex(msgpack_encode(mp_mixed_value()))
  expect_identical(got, paste(want, collapse = " "))
  expect_identical(msgpack_encode(mp_mixed_value()), msgpack_encode(mp_mixed_value()))
})

test_that("a pairlist as msgpack_encode_seq()'s x is refused in R (#69)", {
  for (x in list(pairlist(1, 2), pairlist(a = 1))) {
    e <- expect_error(msgpack_encode_seq(x), class = "zumsgpack_invalid_argument")
    expect_identical(e$arg, "x")
  }
  expect_identical(msgpack_encode_seq(list(1, 2)), hex_raw("01 02"))
})
