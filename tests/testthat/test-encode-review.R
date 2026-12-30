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

# ---- text --------------------------------------------------------------------

test_that("a latin1 string is translated exactly, as R reads latin1, or refused (#55)", {
  latin1 <- function(bytes) {
    x <- rawToChar(as.raw(bytes))
    Encoding(x) <- "latin1"
    x
  }
  # R reads latin1 as Windows-1252 (?Encoding). Its 0x80 .. 0x9f as Python's
  # cp1252 codec gives them, NA for the five bytes it leaves unassigned;
  # 0xa0 .. 0xff are U+00A0 .. U+00FF.
  high <- c("e2 82 ac", NA, "e2 80 9a", "c6 92", "e2 80 9e", "e2 80 a6", "e2 80 a0",
            "e2 80 a1", "cb 86", "e2 80 b0", "c5 a0", "e2 80 b9", "c5 92", NA, "c5 bd", NA,
            NA, "e2 80 98", "e2 80 99", "e2 80 9c", "e2 80 9d", "e2 80 a2", "e2 80 93",
            "e2 80 94", "cb 9c", "e2 84 a2", "c5 a1", "e2 80 ba", "c5 93", NA, "c5 be", "c5 b8")
  want <- c(high, vapply(0xa0:0xff, function(b) raw_hex(as.raw(c(0xc0 + b %/% 64, 0x80 + b %% 64))),
                         character(1)))
  got <- vapply(0x80:0xff, function(b) tryCatch(raw_hex(msgpack_encode(latin1(b))),
                                               zumsgpack_invalid_argument = function(e) NA_character_),
                character(1))
  str <- ifelse(is.na(want), NA_character_,
                paste(sprintf("%02x", 0xa0 + (nchar(want) + 1) %/% 3), want))
  expect_identical(got, str)
  # Every shape takes the same translation: a hole, and one of each width.
  for (b in c(0x81, 0x80, 0x83, 0xa0, 0xff)) {
    expect_text(latin1(b), want[b - 0x7f], sprintf("latin1 0x%02x", b))
  }
  expect_text(latin1(c(0x63, 0x61, 0x66, 0xe9)), "63 61 66 c3 a9", "latin1 caf\\xe9")
  expect_text(latin1(c(0x6b, 0x81)), NA, "latin1 k\\x81")
  # The same text marked UTF-8 is the same key, and R's escape for 0x81 is
  # a different text, not a collision.
  expect_error(msgpack_encode(stats::setNames(list(1L, 2L),
                                              c(latin1(c(0x63, 0x61, 0x66, 0xe9)), "caf\u00e9"))),
               class = "zumsgpack_duplicate_key")
  expect_msgpack(stats::setNames(list(1L), "k<81>"), "81 a5 6b 3c 38 31 3e 01")
})

test_that("a UTF-8 string is written as it is, valid, in every session (#55, #81)", {
  utf8 <- function(bytes) {
    x <- rawToChar(as.raw(bytes))
    Encoding(x) <- "UTF-8"
    x
  }
  check <- function(session) {
    expect_text(utf8(c(0x63, 0x61, 0x66, 0xc3, 0xa9)), "63 61 66 c3 a9",
                paste("UTF-8 caf\\xc3\\xa9,", session))
    expect_text(utf8(c(0xe2, 0x82, 0xac)), "e2 82 ac", paste("UTF-8 euro,", session))
    expect_text(utf8(0xff), NA, paste("UTF-8 \\xff,", session))
    expect_text(utf8(c(0x61, 0xc3)), NA, paste("UTF-8 cut short,", session))
    expect_text(utf8(c(0xed, 0xa0, 0x80)), NA, paste("UTF-8 surrogate,", session))
    expect_text("plain", "70 6c 61 69 6e", paste("ASCII,", session))
  }
  check(Sys.getlocale("LC_CTYPE"))
  # C can be set on every CI leg.
  local_ctype("C")
  check("C")
})

test_that("an unmarked string in a UTF-8 session is UTF-8, validated (#55)", {
  if (!isTRUE(l10n_info()[["UTF-8"]])) local_ctype(c("C.UTF-8", "en_US.UTF-8", "UTF-8"))
  expect_true(l10n_info()[["UTF-8"]])
  # What readLines() or rawToChar() give for "caf\u00e9" read as UTF-8 bytes.
  cafe <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  expect_identical(Encoding(cafe), "unknown")
  expect_text(cafe, "63 61 66 c3 a9", "unmarked UTF-8, UTF-8 session")
  expect_text(rawToChar(as.raw(c(0x63, 0xff))), NA, "unmarked \\xff, UTF-8 session")
})

test_that("an unmarked string in another session is translated exactly, or refused (#55)", {
  # iconv() is the oracle: R's own translation from the session's encoding,
  # NA where it is not exact.
  translated <- function(x) {
    y <- tryCatch(iconv(x, "", "UTF-8"), error = function(e) NA_character_)
    if (is.na(y)) NA_character_ else raw_hex(charToRaw(y))
  }
  cafe <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  bad <- rawToChar(as.raw(c(0x63, 0xff)))
  # Under C every non-ASCII byte is refused, whatever it would be in UTF-8;
  # C can be set on every CI leg.
  local_ctype("C")
  expect_false(l10n_info()[["UTF-8"]])
  if (.Platform$OS.type == "unix") expect_identical(translated(cafe), NA_character_)
  expect_text(cafe, translated(cafe), "unmarked UTF-8, C session")
  expect_text(bad, translated(bad), "unmarked \\xff, C session")
  expect_text("plain", "70 6c 61 69 6e", "ASCII, C session")
})

test_that("an unmarked string in a Latin-1 session is Latin-1, translated (#55)", {
  # macOS has a Latin-1 locale; the Linux and Windows legs usually do not,
  # and skip.
  local_ctype(c("en_US.ISO8859-1", "en_US.ISO-8859-1", "de_DE.ISO8859-1", "en_US.iso88591"))
  expect_true(l10n_info()[["Latin-1"]])
  l1 <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xe9)))
  expect_text(l1, "63 61 66 c3 a9", "unmarked Latin-1, Latin-1 session")
  expect_identical(raw_hex(charToRaw(iconv(l1, "", "UTF-8"))), "63 61 66 c3 a9")
  # Bytes that are UTF-8 elsewhere are Latin-1 here: four characters.
  cafe <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  expect_text(cafe, "63 61 66 c3 83 c2 a9", "unmarked UTF-8 bytes, Latin-1 session")
})

test_that("a string marked \"bytes\" is refused in every shape (#55)", {
  x <- rawToChar(as.raw(c(0x61, 0xff)))
  Encoding(x) <- "bytes"
  expect_text(x, NA, "bytes")
})

# ---- interrupts ------------------------------------------------------------------

test_that("a time limit stops a long encode in each of its loops, with nothing returned (#68)", {
  mp_skip_heavy()
  withr::local_language("en")
  # None of these runs R code inside the loop, so only the encoder's own
  # checks every 65,536 items can stop it. Each takes 0.15 to 0.4 s here.
  withr::local_seed(1)
  n <- 6e5
  keys <- sample(sprintf("k%07d", seq_len(n)))
  expect_time_limit(msgpack_encode(runif(4e6)), "the element loop")
  expect_time_limit(msgpack_encode(rep(list(1L), 4e6)), "the list loop")
  expect_time_limit(msgpack_encode_seq(rep(list(1L), 4e6)), "the sequence loop")
  expect_time_limit(msgpack_encode(stats::setNames(rep(list(1L), n), keys)), "the map")
  # A duplicate is found only once the keys are sorted: the sort itself
  # must stop.
  expect_time_limit(msgpack_encode(stats::setNames(rep(list(1L), n + 1), c(keys, keys[1]))),
                    "the sort")
  expect_time_limit(msgpack_encode(msgpack_map(as.list(seq_len(1e6)), rep(list(NULL), 1e6))),
                    "the msgpack_map keys")
  expect_time_limit(msgpack_encode(data.frame(a = seq_len(2e6), b = 1)), "the data frame rows")
  # Nothing is left behind: the next encode works.
  expect_identical(msgpack_encode(list(a = 1L)), hex_raw("81 a1 61 01"))
})

# ---- messages --------------------------------------------------------------------

test_that("the encoder's faults read in the encoder's direction (#71)", {
  message_of <- function(expr, class) conditionMessage(expect_error(expr, class = class))
  fault <- function(status, detail, offset) {
    f <- list(status = status, detail = detail, offset = offset, limit = NA_character_,
              limit_value = NA_real_)
    zmp_fault_message(f, zmp_status_class[[status]])
  }
  expect_identical(
    message_of(msgpack_encode(msgpack_bigint("18446744073709551616")), "zumsgpack_unrepresentable"),
    "cannot encode `x`: a msgpack_bigint outside -2^63 .. 2^64 - 1 has no MessagePack form")
  expect_identical(
    message_of(msgpack_encode(utc(Inf)), "zumsgpack_unrepresentable"),
    "cannot encode `x`: a time outside what a timestamp's 64-bit seconds hold")
  # An allocation failure while encoding; tools/alloc-exercise.R makes the
  # real one in the alloc-failure job.
  expect_identical(fault("ZMP_ERR_UNREPRESENTABLE", "not enough memory for the encoding", NA_real_),
                   "cannot encode `x`: not enough memory for the encoding")
  expect_identical(message_of(msgpack_encode(1i), "zumsgpack_unsupported_type"),
                   "cannot encode `x`: complex numbers have no MessagePack form")
  expect_identical(message_of(msgpack_encode(list(a = 1, 2)), "zumsgpack_invalid_argument"),
                   "cannot encode `x`: names must be all present and non-empty, or absent")
  # The decoder's faults keep their direction, and a build-phase internal
  # fault, classed invalid_argument, does not say it was encoding.
  expect_identical(message_of(dec("a1 00"), "zumsgpack_unrepresentable"),
                   "MessagePack value R cannot hold at byte 0: a str contains U+0000")
  expect_identical(fault("ZMP_ERR_INVALID_VALUE", "internal: an unexpected head", 3),
                   "cannot decode the input at byte 3: internal: an unexpected head")
})

# ---- error branches no test reached (#81, #82) ---------------------------------------

test_that("a factor code with no level is refused (#81, #82)", {
  refused <- function(f, label) {
    for (x in list(f, list(f), structure(list(f = f), row.names = seq_along(f), class = "data.frame"))) {
      e <- expect_error(msgpack_encode(x), class = "zumsgpack_invalid_argument", info = label)
      expect_identical(e$status, "ZMP_ERR_INVALID_VALUE", info = label)
    }
  }
  refused(structure(5L, levels = "a", class = "factor"), "5 of 1 level")
  refused(structure(2L, levels = "a", class = "factor"), "2 of 1 level")
  refused(structure(0L, levels = "a", class = "factor"), "0")
  refused(structure(-1L, levels = "a", class = "factor"), "-1")
  refused(structure(1L, levels = 1L, class = "factor"), "integer levels")
  refused(structure(1L, class = "factor"), "no levels")
  # The last code that has a level, and NA, which needs none.
  expect_msgpack(structure(c(2L, 1L, NA), levels = c("a", "b"), class = "factor"), "93 a1 62 a1 61 c0")
})

test_that("a hand-built msgpack_bigint that is not canonical is refused (#82)", {
  for (s in c("", "-", "01", "-01", "00", "1x", "x", "+1", " 1", "1.0", "--1", "-0", "1-")) {
    e <- expect_error(msgpack_encode(structure(s, class = "msgpack_bigint")),
                      class = "zumsgpack_invalid_argument", info = s)
    expect_identical(e$status, "ZMP_ERR_INVALID_VALUE", info = s)
  }
  expect_msgpack(structure(c("0", "-1", "10", "9"), class = "msgpack_bigint"), "94 00 ff 0a 09")
})

test_that("an atomic object classed POSIXlt is refused, as the list one is (#82)", {
  lt <- structure(1, class = c("POSIXlt", "POSIXt"))
  for (x in list(lt, list(lt), list(a = lt))) {
    e <- expect_error(msgpack_encode(x), class = "zumsgpack_unsupported_type")
    expect_identical(e$status, "ZMP_ERR_UNSUPPORTED_TYPE")
  }
})

test_that("a data frame without column names is refused (#82)", {
  e <- expect_error(msgpack_encode(structure(list(1:2), row.names = 1:2, class = "data.frame")),
                    class = "zumsgpack_invalid_argument")
  expect_identical(e$status, "ZMP_ERR_INVALID_VALUE")
  expect_error(msgpack_encode(structure(list(1:2, 3:4), names = c("a", NA), row.names = 1:2,
                                        class = "data.frame")),
               class = "zumsgpack_invalid_argument")
})

test_that("a time limit stops msgpack_annotate() in its C loop, with nothing returned (#82)", {
  mp_skip_heavy()
  withr::local_language("en")
  # The .Call itself, not msgpack_annotate(): the R code after it would hit
  # the limit too, so only a value from C shows that C stopped.
  x <- msgpack_encode(seq_len(1e6))
  expect_true(msgpack_validate(x, max_items = Inf))
  expect_time_limit(.Call(zmp_annotate_raw, x, FALSE, 256L), "annotate's lines")
  # Nothing is left behind: the next annotation works.
  expect_length(msgpack_annotate(msgpack_encode(1:2)), 3L)
})

# ---- siblings of #52 and #60 that unit B found ------------------------------------

test_that("a list column of a class with no as_msgpack() method is refused, not split by field (#52)", {
  frame <- function(n, col) {
    structure(list(id = seq_len(n), r = col), row.names = seq_len(n), class = "data.frame")
  }
  rcrd <- structure(list(a = 1:3, b = 4:6), class = "rcrd")
  # Two fields: in a two-row frame the lengths agree, and row 1 had been
  # given field `a` whole. In a three-row frame they do not.
  for (n in 2:3) {
    e <- expect_error(msgpack_encode(frame(n, rcrd)), class = "zumsgpack_unsupported_type",
                      info = paste(n, "rows"))
    expect_identical(e$status, "ZMP_ERR_UNSUPPORTED_TYPE")
  }
  # vctrs' own classes take the same path.
  expect_error(msgpack_encode(frame(2, structure(list(a = 1:2, b = 3:4),
                                                 class = c("vctrs_rcrd", "vctrs_vctr")))),
               class = "zumsgpack_unsupported_type")
  # Outside a data frame a classed list is its underlying list, as before.
  expect_msgpack(list(rcrd), "91 82 a1 61 93 01 02 03 a1 62 93 04 05 06")
  # A method that converts it makes it a column, row i its element i.
  local_mocked_s3_method("as_msgpack", "rcrd", function(x, ...)
    Map(function(a, b) list(a = a, b = b), unclass(x)$a, unclass(x)$b))
  expect_msgpack(frame(3, rcrd)[c("r")],
                 paste("93 81 a1 72 82 a1 61 01 a1 62 04 81 a1 72 82 a1 61 02 a1 62 05",
                       "81 a1 72 82 a1 61 03 a1 62 06"))
  # An unclassed or I() list column is a list column, one cell per row.
  for (col in list(list(1L, "x"), I(list(1L, "x")))) {
    expect_msgpack(frame(2, col)["r"], "92 81 a1 72 01 81 a1 72 a1 78")
  }
})

test_that("a msgpack_bigint that is not character, or a data frame that is not a list, is refused (#60)", {
  refused <- function(x, label) {
    e <- expect_error(msgpack_encode(x), class = "zumsgpack_invalid_argument", info = label)
    expect_identical(e$status, "ZMP_ERR_INVALID_VALUE", info = label)
  }
  for (b in list(structure(1, class = "msgpack_bigint"), structure(1L, class = "msgpack_bigint"),
                 structure(TRUE, class = "msgpack_bigint"),
                 structure(list("1"), class = "msgpack_bigint"))) {
    refused(b, typeof(b))
    refused(list(b), paste("in a list:", typeof(b)))
    refused(structure(list(b = b), row.names = 1L, class = "data.frame"),
            paste("a column:", typeof(b)))
  }
  for (d in list(structure(1:3, class = "data.frame"), structure("a", class = "data.frame"),
                 structure(1:2, names = c("a", "b"), row.names = 1L, class = "data.frame"))) {
    refused(d, typeof(d))
    refused(list(d), paste("in a list:", typeof(d)))
  }
  # The constructors' shapes encode.
  expect_msgpack(msgpack_bigint("1"), "01")
  expect_msgpack(data.frame(a = 1L), "91 81 a1 61 01")
})
