test_that("every suite encoding annotates with each byte exactly once", {
  s <- suite()
  ok <- vapply(s$hex, function(h) {
    b <- hex_raw(h)
    identical(annotated_bytes(msgpack_annotate(b)), b)
  }, NA)
  expect_true(all(ok), info = paste(s$hex[!ok], collapse = "; "))
})

test_that("Python's objects annotate with each byte exactly once", {
  p <- python_fixtures()
  for (i in seq_len(nrow(p))) {
    b <- hex_raw(p$hex[i])
    seq <- p$name[i] == "fluentd forward stream"
    expect_identical(annotated_bytes(msgpack_annotate(b, sequence = seq)), b, info = p$name[i])
  }
})

test_that("lines say what each head is, indented by depth", {
  a <- unclass(msgpack_annotate(msgpack_encode(list(a = 300L, b = list(-1L, "xy", NULL)))))
  expect_identical(a, c(
    " 0  82        fixmap(2)",
    " 1  a1          fixstr(1) \"a\"",
    " 2  61",
    " 3  cd 01 2c    uint 16 300",
    " 6  a1          fixstr(1) \"b\"",
    " 7  62",
    " 8  93          fixarray(3)",
    " 9  ff            fixint -1",
    "10  a2            fixstr(2) \"xy\"",
    "11  78 79",
    "13  c0            nil"))
  expect_output(print(msgpack_annotate(hex_raw("c3"))), "0  c3  true", fixed = TRUE)
})

test_that("timestamps, exts, floats and long payloads are described", {
  a <- unclass(msgpack_annotate(hex_raw("d7 ff a1 dc d7 c8 5a 4a f6 a5")))
  expect_match(a[1], "timestamp 64: 1514862245 s 678901234 ns", fixed = TRUE)
  a <- unclass(msgpack_annotate(hex_raw("c7 0c ff 3b 9a c9 ff ff ff ff ff ff ff ff ff")))
  expect_match(a[1], "timestamp 96: -1 s 999999999 ns", fixed = TRUE)
  expect_match(unclass(msgpack_annotate(hex_raw("c7 03 05 01 02 03")))[1], "ext 8(3) type 5", fixed = TRUE)
  expect_match(unclass(msgpack_annotate(hex_raw("ca 3f c0 00 00")))[1], "float 32 1.5", fixed = TRUE)
  expect_match(unclass(msgpack_annotate(hex_raw("cb 3f f0 00 00 00 00 00 00")))[1], "float 64 1.0", fixed = TRUE)
  long <- msgpack_encode(strrep("é", 40))
  a <- unclass(msgpack_annotate(long))
  expect_match(a[1], "str 8(80) \"", fixed = TRUE)
  expect_match(a[1], "...$")
  expect_length(a, 1L + 5L)          # head, then 80 bytes in rows of 16
  expect_identical(Encoding(a[1]), "UTF-8")
})

test_that("input is checked before it is annotated", {
  expect_error(msgpack_annotate(hex_raw("92 01")), class = "zumsgpack_parse_error")
  expect_error(msgpack_annotate(hex_raw("82 01 c0 01 c0")), class = "zumsgpack_duplicate_key")
  expect_error(msgpack_annotate(hex_raw("91 91 c0"), max_depth = 1L), class = "zumsgpack_depth_limit")
  expect_length(msgpack_annotate(raw(), sequence = TRUE), 0L)
  expect_length(msgpack_annotate(hex_raw("01 02"), sequence = TRUE), 2L)
})

test_that("deep nesting is indented at most 16 levels", {
  x <- c(rep(as.raw(0x91), 40), as.raw(0xc0))
  a <- unclass(msgpack_annotate(x))
  # Line k is at depth k - 1: the nil at depth 40 lines up with depth 16.
  expect_identical(as.integer(regexpr("nil", a[41])), as.integer(regexpr("fixarray", a[17])))
  expect_gt(as.integer(regexpr("fixarray", a[17])), as.integer(regexpr("fixarray", a[16])))
})

test_that("a str preview escapes quotes, controls and bidirectional marks (#91)", {
  text <- function(s) sub("^.*fixstr\\([0-9]+\\) ", "", unclass(msgpack_annotate(msgpack_encode(s)))[1])
  expect_identical(text("a\"b\\c\n\u202e"), "\"a\\\"b\\\\c\\x0a\\u{202e}\"")
  expect_identical(text("\x01\x1f\x7f"), "\"\\x01\\x1f\\x7f\"")
  # C1 controls, U+0080 to U+009F, and the characters either side of them.
  expect_identical(text("\u007e\u0080\u0085\u009b\u009f\u00a0"),
                   "\"~\\u{0080}\\u{0085}\\u{009b}\\u{009f}\u00a0\"")
  # Every bidirectional control, and their neighbours, passed through.
  bidi <- c(0x061c, 0x200e, 0x200f, 0x202a:0x202e, 0x2066:0x2069)
  for (cp in bidi) {
    expect_identical(text(intToUtf8(cp)), sprintf("\"\\u{%04x}\"", cp), info = sprintf("U+%04X", cp))
  }
  near <- c(0x061b, 0x061d, 0x200d, 0x2010, 0x2029, 0x202f, 0x2065, 0x206a, 0x1f600)
  for (cp in near) {
    expect_identical(text(intToUtf8(cp)), paste0("\"", intToUtf8(cp), "\""), info = sprintf("U+%04X", cp))
  }
})

test_that("a str preview stops at 32 bytes, at the start of a character (#91)", {
  preview <- function(s) {
    sub("^[^\"]*", "", unclass(msgpack_annotate(msgpack_encode(enc2utf8(s))))[1])
  }
  a <- function(n) strrep("a", n)
  # A two-byte character at bytes 31 and 32 is left out whole.
  expect_identical(preview(paste0(a(31), "\u00e9")), paste0("\"", a(31), "\"..."))
  # One that ends at byte 32 is kept, and nothing is cut.
  expect_identical(preview(paste0(a(30), "\u00e9")), paste0("\"", a(30), "\u00e9\""))
  # An escaped control at the cut: all of U+202E or none of it.
  expect_identical(preview(paste0(a(31), "\u202e")), paste0("\"", a(31), "\"..."))
  expect_identical(preview(paste0(a(30), "\u202e")), paste0("\"", a(30), "\"..."))
  expect_identical(preview(paste0(a(29), "\u202e", "b")), paste0("\"", a(29), "\\u{202e}\"..."))
  expect_identical(preview(paste0(a(29), "\u202e")), paste0("\"", a(29), "\\u{202e}\""))
  # 32 escaped controls fit, with the mark that more follows.
  expect_identical(preview(strrep("\x01", 33)), paste0("\"", strrep("\\x01", 32), "\"..."))
  expect_identical(preview(strrep("\u0085", 17)), paste0("\"", strrep("\\u{0085}", 16), "\"..."))
  expect_identical(preview(strrep("\u202e", 11)), paste0("\"", strrep("\\u{202e}", 10), "\"..."))
})
