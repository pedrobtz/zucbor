# Helpers each used by one test file. They live here, not at the top of
# that file, for helper-expect.R's reason: testthat's shuffle = TRUE
# reorders a test file's top-level expressions, definitions included, so a
# test could run before the helper it calls was defined.

# test-annotate.R

# The hex column of an annotation, joined, is the input: every byte exactly once.
annotated_bytes <- function(a) {
  # offset, two spaces, hex pairs separated by single spaces, then padding.
  hex <- sub("^\\s*[0-9]+  ((?:[0-9a-f]{2} ?)+).*$", "\\1", unclass(a), perl = TRUE)
  hex_raw(paste(hex, collapse = " "))
}

# test-dataframe.R

records <- function(...) msgpack_encode(list(...))

# test-head.R

# The head table written independently of zmp_head.c, from the MessagePack
# specification's format list (msgpack/spec.md, "Overview").
spec_formats <- function() {
  # first, last, kind, head length, field width, fixext payload length
  rows <- list(
    list(0x00, 0x7f, "uint", 1, 0, 0),   # positive fixint
    list(0x80, 0x8f, "map", 1, 0, 0),    # fixmap
    list(0x90, 0x9f, "array", 1, 0, 0),  # fixarray
    list(0xa0, 0xbf, "str", 1, 0, 0),    # fixstr
    list(0xc0, 0xc0, "nil", 1, 0, 0),
    list(0xc1, 0xc1, "reserved", 1, 0, 0),
    list(0xc2, 0xc2, "false", 1, 0, 0),
    list(0xc3, 0xc3, "true", 1, 0, 0),
    list(0xc4, 0xc4, "bin", 2, 1, 0),
    list(0xc5, 0xc5, "bin", 3, 2, 0),
    list(0xc6, 0xc6, "bin", 5, 4, 0),
    list(0xc7, 0xc7, "ext", 3, 1, 0),
    list(0xc8, 0xc8, "ext", 4, 2, 0),
    list(0xc9, 0xc9, "ext", 6, 4, 0),
    list(0xca, 0xca, "f32", 5, 4, 0),
    list(0xcb, 0xcb, "f64", 9, 8, 0),
    list(0xcc, 0xcc, "uint", 2, 1, 0),
    list(0xcd, 0xcd, "uint", 3, 2, 0),
    list(0xce, 0xce, "uint", 5, 4, 0),
    list(0xcf, 0xcf, "uint", 9, 8, 0),
    list(0xd0, 0xd0, "int", 2, 1, 0),
    list(0xd1, 0xd1, "int", 3, 2, 0),
    list(0xd2, 0xd2, "int", 5, 4, 0),
    list(0xd3, 0xd3, "int", 9, 8, 0),
    list(0xd4, 0xd4, "ext", 2, 0, 1),
    list(0xd5, 0xd5, "ext", 2, 0, 2),
    list(0xd6, 0xd6, "ext", 2, 0, 4),
    list(0xd7, 0xd7, "ext", 2, 0, 8),
    list(0xd8, 0xd8, "ext", 2, 0, 16),
    list(0xd9, 0xd9, "str", 2, 1, 0),
    list(0xda, 0xda, "str", 3, 2, 0),
    list(0xdb, 0xdb, "str", 5, 4, 0),
    list(0xdc, 0xdc, "array", 3, 2, 0),
    list(0xdd, 0xdd, "array", 5, 4, 0),
    list(0xde, 0xde, "map", 3, 2, 0),
    list(0xdf, 0xdf, "map", 5, 4, 0),
    list(0xe0, 0xff, "int", 1, 0, 0)     # negative fixint
  )
  kinds <- c("nil", "false", "true", "uint", "int", "f32", "f64", "str", "bin",
             "array", "map", "ext", "reserved")
  out <- data.frame(kind = integer(256), hlen = integer(256), width = integer(256),
                    fixlen = integer(256))
  seen <- logical(256)
  for (r in rows) {
    i <- (r[[1]]:r[[2]]) + 1L
    stopifnot(!any(seen[i]))
    seen[i] <- TRUE
    out$kind[i] <- match(r[[3]], kinds) - 1L
    out$hlen[i] <- r[[4]]
    out$width[i] <- r[[5]]
    out$fixlen[i] <- r[[6]]
  }
  stopifnot(all(seen))
  out
}

# test-conformance.R

# Python's msgpack's decoding of the encoder's golden fixtures, recorded by
# tools/decode-golden.py: per file, the whole object (key "") and each of
# its top-level entries, in helper-canon.R's text form (#83).
golden_decodings <- function() {
  utils::read.delim(test_path("fixtures", "msgpack", "encode-golden-python.tsv"), colClasses = "character",
                    quote = "", encoding = "UTF-8", na.strings = character())
}

# The canonical text of what an R value encodes to, by design section 7.1,
# written apart from the encoder and for the types the golden fixtures'
# entries use, msgpack_map aside (NA: not written here). A vector of one
# element is a scalar unless I() marks it; NA is nil; a whole double within
# 64 bits is an integer; a factor is its labels; names make a map with its
# keys sorted by their encoded bytes, head first, so shorter keys first; a
# time is seconds and the fraction rounded to the nearest nanosecond,
# carrying at 10^9 (#83).
canon_r <- function(x) {
  boxed <- inherits(x, "AsIs")
  if (boxed) class(x) <- setdiff(class(x), "AsIs")
  if (inherits(x, "msgpack_map")) return(NA_character_)
  if (inherits(x, "msgpack_ext")) return(canon(x))
  if (is.raw(x)) return(paste0("b:", canon_hex(x)))
  if (is.list(x) && !is.object(x)) {
    els <- vapply(x, canon_r, "")
    if (anyNA(els)) return(NA_character_)
    if (is.null(names(x))) return(paste0("[", paste(els, collapse = ","), "]"))
    return(canon_r_map(names(x), els))
  }
  one <- if (is.factor(x)) {
    function(i) canon_r_scalar(as.character(x)[i])
  } else if (inherits(x, "msgpack_bigint")) {
    function(i) {
      s <- unclass(x)[i]
      if (is.na(s)) "null" else if (abs(as.numeric(s)) <= 2^53) canon_double(as.numeric(s))
      else paste0("i:", s)
    }
  } else if (inherits(x, "Date")) {
    function(i) canon_r_time(unclass(x)[i] * 86400)
  } else if (inherits(x, "POSIXct")) {
    function(i) canon_r_time(unclass(x)[i])
  } else {
    function(i) canon_r_scalar(unclass(x)[i])
  }
  els <- vapply(seq_along(x), one, "")
  if (!is.null(names(x))) return(canon_r_map(names(x), els))
  if (length(x) == 1L && !boxed) els else paste0("[", paste(els, collapse = ","), "]")
}

# A map with string keys, in the order of their encoded bytes.
canon_r_map <- function(keys, values) {
  if (!length(keys)) return("{}")
  o <- order(vapply(keys, encoded_str_hex, ""), method = "radix")
  paste0("{", paste0(vapply(keys[o], canon_r_scalar, ""), "=", values[o], collapse = ","), "}")
}

# A string's MessagePack encoding as hex, from the specification's str heads.
encoded_str_hex <- function(s) {
  b <- charToRaw(enc2utf8(s))
  n <- length(b)
  head <- if (n < 32) as.raw(0xa0 + n) else if (n < 256) as.raw(c(0xd9, n))
    else as.raw(c(0xda, n %/% 256, n %% 256))
  canon_hex(c(head, b))
}

canon_r_scalar <- function(v) {
  if (is.na(v) && !is.nan(v)) return("null")
  if (is.logical(v)) return(if (v) "true" else "false")
  if (is.character(v)) return(paste0("s:", canon_hex(charToRaw(enc2utf8(v)))))
  if (is.nan(v)) return("n:7ff8000000000000")
  if (is.finite(v) && v == round(v) && abs(v) > 2^53 && v >= -2^63 && v < 2^64) {
    return(paste0("i:", whole_decimal(v)))
  }
  canon_double(v)
}

# A whole double below 2^64 in magnitude in decimal, exactly. sprintf("%.0f")
# is not exact beyond 2^53 on Windows arm64 (2^63 comes out as
# 9223372036854776028), so the digits come from the magnitude's base-2^32
# halves, hi * 4294967296 + lo, multiplied out column by column: not the
# package's zmp_whole_text(), which divides, so the two cannot share a slip.
whole_decimal <- function(v) {
  a <- abs(v)
  hi <- floor(a / 2^32)
  lo <- a - hi * 2^32
  # The digits of 2^32, least significant first, each times hi, then lo in
  # the units: every column stays far below 2^53 through the carries.
  d <- c(rev(as.numeric(strsplit("4294967296", "")[[1]])) * hi, rep(0, 11))
  d[1] <- d[1] + lo
  for (i in seq_len(length(d) - 1L)) {
    d[i + 1L] <- d[i + 1L] + d[i] %/% 10
    d[i] <- d[i] %% 10
  }
  digits <- sub("^0+(?=.)", "", paste(rev(d), collapse = ""), perl = TRUE)
  paste0(if (v < 0) "-", digits)
}

canon_r_time <- function(t) {
  if (is.na(t)) return("null")
  sec <- floor(t)
  ns <- round((t - sec) * 1e9)
  if (ns == 1e9) {
    sec <- sec + 1
    ns <- 0
  }
  paste0("t:", sprintf("%.0f", sec), ":", sprintf("%.0f", ns))
}

# test-read.R

# A connection whose reads are scripted, through the readers' primitives,
# so that a peer's timing is reproduced without opening a socket: read i
# returns pieces[[i]], and isIncomplete() is then incomplete[[i]], TRUE
# for a read that would have blocked. Past the script, every read is the
# end of the input, or with `forever`, nothing yet.
local_scripted_reads <- function(pieces, incomplete, forever = FALSE, env = parent.frame()) {
  state <- new.env()
  state$i <- 0L
  testthat::local_mocked_bindings(
    zmp_read_bin = function(con, n) {
      state$i <- state$i + 1L
      if (state$i > length(pieces)) raw() else pieces[[state$i]]
    },
    zmp_incomplete = function(con) {
      if (state$i > length(pieces)) forever else incomplete[[state$i]]
    },
    .package = "zucbor", .env = env)
  state
}

# test-stream.R

# msgpack_read_seq(each =)'s options, as zmp_read_stream() takes them.
stream_opts <- function(..., max_size = 64 * 1024^2) {
  zmp_read_options(..., .mode = zmp_mode[["stream"]], .max_size = max_size, .call = NULL)
}

stream_of <- function(bytes, chunk, each = function(v) NULL, ...) {
  con <- rawConnection(bytes)
  on.exit(close(con))
  zmp_read_stream(con, each, stream_opts(...), call = NULL, chunk = chunk)
}

collect <- function(bytes, chunk, ...) {
  out <- list()
  n <- stream_of(bytes, chunk, function(v) out[[length(out) + 1L]] <<- list(v), ...)
  list(n = n, values = lapply(out, `[[`, 1L))
}

# test-timestamp.R

ts_value <- function(sec, nsec) utc(sec + nsec / 1e9)

# test-classes.R, test-timestamp.R

# A timestamp payload whose nanoseconds field is ns: the top 30 bits of the
# 8-byte layout, the first 4 bytes of the 12-byte one (design section 6.1).
ts_payload <- function(n, ns) {
  be32 <- function(v) as.raw(c(v %/% 2^24, (v %/% 2^16) %% 256, (v %/% 2^8) %% 256, v %% 256))
  if (n == 8L) c(be32(ns * 4), raw(4)) else c(be32(ns), raw(8))
}

# test-encode-review.R

# Sets LC_CTYPE to the first of `locales` the platform can set, until the
# calling test ends, or skips the test. Returns the locale set.
local_ctype <- function(locales, frame = parent.frame()) {
  old <- Sys.getlocale("LC_CTYPE")
  for (l in locales) {
    if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", l)))) {
      withr::defer(Sys.setlocale("LC_CTYPE", old), envir = frame)
      return(invisible(l))
    }
  }
  testthat::skip(paste("cannot set LC_CTYPE to any of", paste(locales, collapse = ", ")))
}

# A string as a value, a name, a factor level and a data frame column name,
# and the encoding of each when the string's UTF-8 bytes are `hex`.
text_shapes <- function(s) {
  list(value = s, name = stats::setNames(list(1L), s), level = factor(s),
       column = stats::setNames(data.frame(1L), s))
}
text_shapes_hex <- function(hex) {
  n <- length(hex_raw(hex))
  str <- paste(if (n < 32) sprintf("%02x", 0xa0 + n) else sprintf("d9 %02x", n), hex)
  list(value = str, name = paste("81", str, "01"), level = str,
       column = paste("91 81", str, "01"))
}

# Every shape of s encodes as the shapes of hex, or every one is refused as
# zumsgpack_invalid_argument when hex is NA.
expect_text <- function(s, hex, label) {
  shapes <- text_shapes(s)
  want <- if (is.na(hex)) NULL else text_shapes_hex(hex)
  for (k in names(shapes)) {
    info <- paste(label, "as a", k)
    if (is.null(want)) {
      e <- expect_error(msgpack_encode(shapes[[k]]), class = "zumsgpack_invalid_argument",
                        info = info)
      expect_identical(e$status, "ZMP_ERR_INVALID_VALUE", info = info)
    } else {
      b <- msgpack_encode(shapes[[k]])
      expect_identical(raw_hex(b), raw_hex(hex_raw(want[[k]])), info = info)
      expect_true(msgpack_validate(b), info = info)
    }
  }
}

# Evaluates expr under an elapsed-time limit of `secs`, which fires at the
# next R_CheckUserInterrupt(), as Ctrl-C does. Returns the value, NULL if
# the limit stopped expr first, and the error.
under_time_limit <- function(expr, secs = 0.02) {
  value <- NULL
  error <- tryCatch({
    setTimeLimit(elapsed = secs, transient = TRUE)
    value <- expr
    NULL
  }, error = identity, finally = setTimeLimit())
  list(value = value, error = error)
}

# expr stopped by the time limit before it returned anything.
expect_time_limit <- function(expr, label) {
  r <- under_time_limit(expr)
  expect_null(r$value, info = label)
  expect_match(if (is.null(r$error)) "no error" else conditionMessage(r$error),
               "elapsed time limit", info = label)
}

# test-limits.R and test-handlers.R

# Every entry point that takes `arg`, as a function of its value, on input
# that decodes: the decoders, the validator, the annotator and the readers
# (all three routes), and with `encode = TRUE` the encoders. The readers
# read `path`, which holds `bytes`.
entry_routes <- function(arg, path, bytes = hex_raw("01"), encode = FALSE) {
  with_arg <- function(f, ...) {
    force(f)
    fixed <- list(...)
    function(value) do.call(f, c(fixed, stats::setNames(list(value), arg)))
  }
  routes <- list(
    msgpack_decode = with_arg(msgpack_decode, bytes),
    msgpack_decode_seq = with_arg(msgpack_decode_seq, bytes),
    msgpack_decode_prefix = with_arg(msgpack_decode_prefix, bytes),
    msgpack_read = with_arg(msgpack_read, path),
    msgpack_read_seq = with_arg(msgpack_read_seq, path),
    `msgpack_read_seq(each)` = with_arg(msgpack_read_seq, path, each = function(v) NULL)
  )
  if (arg %in% c("max_depth", "max_size", "max_items")) {
    routes$msgpack_validate <- with_arg(msgpack_validate, bytes)
    routes$msgpack_annotate <- with_arg(msgpack_annotate, bytes)
  }
  if (encode) {
    routes$msgpack_encode <- with_arg(msgpack_encode, 1L)
    routes$msgpack_encode_seq <- with_arg(msgpack_encode_seq, list(1L))
  }
  routes
}

# A stand-in for bit64's integer64: a double whose bits are the integer's,
# so its value as a double is not the integer's (#66).
fake_integer64 <- function(bits) structure(bits, class = "integer64")

# test-classes.R

# A msgpack_map with a key of each kind print.msgpack_map labels, every
# value TRUE, so that only the labels depend on the session's options (#75).
labelled_map <- function() {
  keys <- list(1L, "1", 0.1 + 0.2, 0.3, 123456789.123, 1e-20, 2^63, 1e300, neg_zero(), NaN, -Inf,
               "a\nb", "q\"\\", "\u202e", NA, NULL, TRUE,
               msgpack_bigint("18446744073709551615"), msgpack_ext(5, as.raw(1)),
               as.raw(c(0, 255)), I(1L), c(1.5, 2), list(a = 1L, b = "x"),
               msgpack_map(list(2L), list("y")))
  msgpack_map(keys, rep(list(TRUE), length(keys)))
}

# The label lines of a printed msgpack_map.
map_labels <- function(m) grep("^\\[\\[", utils::capture.output(print(m)), value = TRUE)

# test-interrupt.R, test-handlers.R and test-stream.R

# An array of n empty maps: no R code runs while it is checked or built,
# so only the C interrupt checks every 65,536 items can stop either.
empty_maps <- function(n) {
  c(hex_raw("dd"), as.raw(c(n %/% 2^24, (n %/% 2^16) %% 256, (n %/% 2^8) %% 256, n %% 256)),
    rep(as.raw(0x80), n))
}

# run() stopped by an elapsed-time limit of a twentieth of its own
# unlimited time, with R's time-limit error, well before it would have
# finished: the limit fires at the next R_CheckUserInterrupt(), as Ctrl-C
# does, so it is the C checks that stop it. Without them the call either
# finishes or stops only once it is back in R (#85). Returns the error.
# gc() first each time, so that collecting one run's garbage, which no
# interrupt check can cut short, does not land inside the next.
expect_stopped_in_c <- function(run, label) {
  invisible(gc())
  full <- system.time(run())[["elapsed"]]
  invisible(gc())
  started <- proc.time()[["elapsed"]]
  error <- tryCatch({
    setTimeLimit(elapsed = full / 20, transient = TRUE)
    run()
    NULL
  }, error = identity, finally = setTimeLimit())
  took <- proc.time()[["elapsed"]] - started
  msg <- if (is.null(error)) "finished" else conditionMessage(error)
  expect_match(msg, "reached elapsed time limit", fixed = TRUE, info = label)
  expect_lt(took, full / 2, label = paste(label, "time to stop"))
  invisible(error)
}

# test-duplicate-keys.R

# A map of the n uint 32 keys 0 to n - 1, each with the value nil, in
# descending order: the keys, the map's head, and its bytes.
reversed_int_map <- function(n) {
  keys <- lapply(seq_len(n) - 1L, function(i)
    as.raw(c(0xce, 0, 0, i %/% 256L, i %% 256L, 0xc0)))
  head <- as.raw(c(0xdf, 0, 0, n %/% 256L, n %% 256L))
  list(keys = keys, head = head, bytes = c(head, unlist(rev(keys))))
}

