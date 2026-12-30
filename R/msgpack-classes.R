# Values R has no native type for (design sections 6 and 7). Users build
# them as well as receive them, so the constructors validate.

#' MessagePack values without a native R type
#'
#' Constructors for the three values the decoder returns when R has no
#' faithful type of its own. The encoder accepts them too, to write those
#' values back.
#'
#' * `msgpack_map()` is a map whose keys are not all non-empty, unique
#'   `str`s: integer keys, for example. `keys` and `values` are lists of
#'   equal length, in order. It prints each value under its key, the key
#'   as the encoder would write it and whatever the session's options:
#'   strings quoted and escaped, numbers in the fewest digits that read
#'   back exactly, an array as `[..]` and a map as `{..}`.
#' * `msgpack_ext()` is an extension object: `type`, a whole number from
#'   -128 to 127, and `data`, its payload as a raw vector. Type -1 is the
#'   timestamp, so its `data` must be one: 4, 8 or 12 bytes, with
#'   nanoseconds below 10^9 in the two layouts that carry them. The other
#'   negative types are reserved by the specification.
#' * `msgpack_bigint()` is an integer outside what a double holds exactly,
#'   stored as canonical decimal text. It accepts decimal strings, or whole
#'   numbers within 2^53, or a bit64 `integer64`, by its digits. An empty
#'   input gives an empty `msgpack_bigint`. MessagePack holds integers from
#'   -2^63 to 2^64 - 1, and the encoder refuses one outside that range.
#'
#' A `msgpack_bigint` keeps its class through `[`, `[[`, `as.list()`,
#' `rep()`, and `c()` when its first argument is one, so its elements stay
#' integers wherever they go: `msgpack_map(<msgpack_bigint>, values)` writes
#' integer keys. `c()` takes other `msgpack_bigint`s, whole numbers within
#' 2^53, decimal strings and `NULL`, and refuses anything else as
#' `zumsgpack_invalid_argument`.
#'
#' Comparison is exact: `==`, `!=`, `<`, `<=`, `>`, `>=`, and through them
#' `sort()`, `order()`, `rank()`, `min()`, `max()` and `range()`, compare
#' values by sign, number of digits and then digits, never as text (where
#' `"9"` sorts after `"10"`) nor as doubles (which tie beyond 2^53). The
#' other side of a comparison is converted as `msgpack_bigint()` converts
#' it. Arithmetic, `sum()`, `prod()` and the `Math` functions such as
#' `abs()` are `zumsgpack_invalid_argument`, since a double does not hold
#' every value: convert with `as.double()` first, accepting its rounding
#' beyond 2^53.
#'
#' @param keys,values Lists (or vectors, taken element by element) of equal
#'   length. One `msgpack_map`, `msgpack_ext` or data frame is refused: wrap
#'   it in [list()] to make it one key or one value.
#' @param type A whole number from -128 to 127.
#' @param data A raw vector.
#' @param x Decimal strings, whole numbers, or a bit64 `integer64`.
#' @return An object of class `msgpack_map`, `msgpack_ext` or
#'   `msgpack_bigint`.
#' @name msgpack-values
#' @examples
#' msgpack_map(list(1L, 3L), list(-7L, "ES256"))
#' msgpack_ext(5, as.raw(c(0x01, 0x02)))
#' msgpack_bigint("18446744073709551615")
NULL

#' @rdname msgpack-values
#' @export
msgpack_map <- function(keys = list(), values = list()) {
  call <- sys.call()
  zmp_arg_entries(keys, "keys", call)
  zmp_arg_entries(values, "values", call)
  keys <- as.list(keys)
  values <- as.list(values)
  if (length(keys) != length(values)) {
    zmp_invalid_argument(
      "values",
      "`keys` and `values` must have the same length.",
      call
    )
  }
  structure(
    list(keys = unname(keys), values = unname(values)),
    class = "msgpack_map"
  )
}

# One msgpack_map, msgpack_ext or data frame is one value: as.list() would
# take it apart into its fields or columns, each a key or value of its own.
zmp_arg_entries <- function(x, arg, call) {
  if (inherits(x, c("msgpack_map", "msgpack_ext", "data.frame"))) {
    zmp_invalid_argument(
      arg,
      sprintf(
        "`%s` must be a list or vector of entries; wrap one %s in list().",
        arg,
        class(x)[1L]
      ),
      call
    )
  }
}

#' @rdname msgpack-values
#' @export
msgpack_ext <- function(type, data = raw()) {
  call <- sys.call()
  if (
    !is.numeric(type) ||
      length(type) != 1L ||
      is.na(type) ||
      type != trunc(type) ||
      type < -128 ||
      type > 127
  ) {
    zmp_invalid_argument(
      "type",
      "`type` must be a whole number from -128 to 127.",
      call
    )
  }
  if (!is.raw(data)) {
    zmp_invalid_argument("data", "`data` must be a raw vector.", call)
  }
  if (type == -1 && !zmp_timestamp_ok(data)) {
    zmp_invalid_argument(
      "data",
      paste(
        "`data` of type -1 must be a timestamp: 4, 8 or 12 bytes,",
        "with nanoseconds below 10^9."
      ),
      call
    )
  }
  structure(list(type = as.integer(type), data = data), class = "msgpack_ext")
}

# A timestamp payload as the check phase accepts one (src/zmp_walk.c,
# check_timestamp(); the encoder's twin is zmp_timestamp_ok() in
# src/zmp_ext.c): 4, 8 or 12 bytes, and in the 8- and 12-byte layouts a
# nanoseconds field (the top 30 bits, or the first 32) below 10^9.
zmp_timestamp_ok <- function(data) {
  n <- length(data)
  if (n == 4L) {
    return(TRUE)
  }
  if (n != 8L && n != 12L) {
    return(FALSE)
  }
  first <- sum(as.numeric(data[1:4]) * 256^(3:0))
  nanos <- if (n == 8L) first %/% 4 else first
  nanos < 1e9
}

#' @rdname msgpack-values
#' @export
msgpack_bigint <- function(x) {
  if (inherits(x, "msgpack_bigint")) {
    return(x)
  }
  structure(zmp_bigint_text(x, "x", sys.call()), class = "msgpack_bigint")
}

# x as canonical decimal text, or a zumsgpack_invalid_argument naming arg.
# An integer64 (bit64) is a double holding the integer's bits, so it is
# read by its as.character() method, never as a number (#66).
zmp_bigint_text <- function(x, arg, call) {
  if (inherits(x, "msgpack_bigint")) {
    return(as.vector(unclass(x)))
  }
  if (inherits(x, "integer64")) {
    x <- as.character(x)
  }
  if (is.null(x) || is.logical(x) && all(is.na(x))) {
    x <- rep(NA_character_, length(x))
  }
  if (is.numeric(x)) {
    if (!all(is.na(x) | (is.finite(x) & x == trunc(x) & abs(x) <= 2^53))) {
      zmp_invalid_argument(
        arg,
        sprintf(
          "`%s` must be whole numbers within 2^53; give larger ones as text.",
          arg
        ),
        call
      )
    }
    text <- rep(NA_character_, length(x))
    ok <- !is.na(x)
    text[ok] <- formatC(
      as.double(x[ok]),
      format = "f",
      digits = 0,
      big.mark = ""
    )
    x <- text
  }
  if (!is.character(x)) {
    zmp_invalid_argument(
      arg,
      sprintf("`%s` must be decimal strings or whole numbers.", arg),
      call
    )
  }
  x <- as.vector(unname(x))
  if (!all(is.na(x) | grepl("^-?(0|[1-9][0-9]*)$", x))) {
    zmp_invalid_argument(
      arg,
      sprintf(
        "`%s` must be canonical decimal integers, such as \"-12\".",
        arg
      ),
      call
    )
  }
  x[!is.na(x) & x == "-0"] <- "0"
  x
}

#' @export
format.msgpack_bigint <- function(x, ...) format(unclass(x), ...)

#' @export
as.character.msgpack_bigint <- function(x, ...) as.vector(unclass(x))

#' @export
as.double.msgpack_bigint <- function(x, ...) as.double(unclass(x))

#' @export
`[.msgpack_bigint` <- function(x, i) {
  structure(unclass(x)[i], class = "msgpack_bigint")
}

#' @export
`[[.msgpack_bigint` <- function(x, i) {
  structure(unclass(x)[[i]], class = "msgpack_bigint")
}

#' @export
as.list.msgpack_bigint <- function(x, ...) {
  lapply(seq_along(x), function(i) x[i])
}

#' @export
rep.msgpack_bigint <- function(x, ...) {
  structure(rep(unclass(x), ...), class = "msgpack_bigint")
}

# rep_len() is not generic: rep(length.out =) is the route.

#' @export
c.msgpack_bigint <- function(...) {
  call <- sys.call()
  parts <- lapply(list(...), zmp_bigint_text, "...", call)
  structure(
    as.character(unlist(parts, use.names = FALSE)),
    class = "msgpack_bigint"
  )
}

# The order of canonical decimal text, exactly: by sign, then by length,
# then digit by digit, which radix ordering does bytewise, whatever the
# locale. A negative number's digits are complemented so that one order
# serves both signs. Returns, for each element, its rank among the distinct
# values (ties equal), NA for NA (#67).
zmp_bigint_rank <- function(x) {
  x <- as.vector(unclass(x))
  u <- unique(x[!is.na(x)])
  neg <- startsWith(u, "-")
  digits <- sub("^-", "", u)
  len <- ifelse(neg, -nchar(digits), nchar(digits))
  key <- ifelse(neg, chartr("0123456789", "9876543210", digits), digits)
  sorted <- u[order(!neg, len, key, method = "radix")]
  match(x, sorted)
}

#' @export
xtfrm.msgpack_bigint <- function(x) zmp_bigint_rank(x)

#' @export
Ops.msgpack_bigint <- function(e1, e2) {
  call <- sys.call()
  if (!.Generic %in% c("==", "!=", "<", "<=", ">", ">=")) {
    zmp_invalid_argument(
      if (inherits(e1, "msgpack_bigint")) "e1" else "e2",
      paste0(
        "`",
        .Generic,
        "` is not defined for msgpack_bigint, whose values a double ",
        "may not hold: convert with as.double() first."
      ),
      call
    )
  }
  a <- zmp_bigint_text(e1, "e1", call)
  b <- zmp_bigint_text(e2, "e2", call)
  if (!length(a) || !length(b)) {
    return(logical())
  }
  n <- max(length(a), length(b))
  r <- zmp_bigint_rank(c(rep_len(a, n), rep_len(b, n)))
  get(.Generic, baseenv())(r[seq_len(n)], r[n + seq_len(n)])
}

#' @export
Summary.msgpack_bigint <- function(..., na.rm = FALSE) {
  call <- sys.call()
  if (!.Generic %in% c("min", "max", "range")) {
    zmp_invalid_argument(
      "...",
      paste0(
        "`",
        .Generic,
        "()` is not defined for msgpack_bigint, whose values a double ",
        "may not hold: convert with as.double() first."
      ),
      call
    )
  }
  x <- do.call(c.msgpack_bigint, list(...))
  if (na.rm) {
    x <- x[!is.na(unclass(x))]
  }
  if (anyNA(unclass(x))) {
    return(structure(
      rep(NA_character_, if (.Generic == "range") 2L else 1L),
      class = "msgpack_bigint"
    ))
  }
  if (!length(x)) {
    zmp_invalid_argument(
      "...",
      paste0("`", .Generic, "()` of no msgpack_bigint values."),
      call
    )
  }
  r <- zmp_bigint_rank(x)
  pick <- switch(
    .Generic,
    min = which.min(r),
    max = which.max(r),
    range = c(which.min(r), which.max(r))
  )
  x[pick]
}

#' @export
Math.msgpack_bigint <- function(x, ...) {
  zmp_invalid_argument(
    "x",
    paste0(
      "`",
      .Generic,
      "()` is not defined for msgpack_bigint, whose values a double ",
      "may not hold: convert with as.double() first."
    ),
    sys.call()
  )
}

#' @export
print.msgpack_bigint <- function(x, ...) {
  cat("<msgpack_bigint[", length(x), "]>\n", sep = "")
  if (length(x)) {
    print(unclass(x), quote = FALSE)
  }
  invisible(x)
}

#' @export
format.msgpack_ext <- function(x, ...) {
  d <- unclass(x)$data
  shown <- paste(
    sprintf("%02x", as.integer(utils::head(d, 16L))),
    collapse = ""
  )
  if (length(d) > 16L) {
    shown <- paste0(shown, "...")
  }
  paste0("ext(", unclass(x)$type, ", h'", shown, "')")
}

#' @export
as.character.msgpack_ext <- function(x, ...) format(x)

#' @export
print.msgpack_ext <- function(x, ...) {
  cat(
    "<msgpack_ext type ",
    unclass(x)$type,
    ", ",
    length(unclass(x)$data),
    if (length(unclass(x)$data) == 1L) " byte>\n" else " bytes>\n",
    sep = ""
  )
  if (length(unclass(x)$data)) {
    print(unclass(x)$data)
  }
  invisible(x)
}

#' @export
length.msgpack_map <- function(x) length(unclass(x)$keys)

#' @export
format.msgpack_map <- function(x, ...) {
  paste0(
    "<msgpack_map: ",
    length(x),
    if (length(x) == 1L) " entry>" else " entries>"
  )
}

#' @export
as.character.msgpack_map <- function(x, ...) format(x)

#' @export
print.msgpack_map <- function(x, ...) {
  cat(format(x), "\n", sep = "")
  m <- unclass(x)
  for (i in seq_along(m$keys)) {
    cat("[[", zmp_key_label(m$keys[[i]]), "]]\n", sep = "")
    print(m$values[[i]], ...)
  }
  invisible(x)
}

# A map key as print.msgpack_map labels it: what the encoder would write,
# in text that does not depend on the session's options (#75). Strings are
# quoted and escaped, bidirectional controls included, so a key cannot
# reorder the lines after it; numbers are exact, in the fewest digits that
# read back as the same double; a vector of other than one element, or
# I()-marked, is [..], and a named list or msgpack_map is {..}.
zmp_key_label <- function(key) {
  if (is.null(key)) {
    return("NULL")
  }
  if (inherits(key, "msgpack_ext")) {
    return(format(key))
  }
  if (inherits(key, "msgpack_map")) {
    m <- unclass(key)
    return(paste0(
      "{",
      paste(
        vapply(m$keys, zmp_key_label, ""),
        vapply(m$values, zmp_key_label, ""),
        sep = ": ",
        collapse = ", "
      ),
      "}"
    ))
  }
  if (is.raw(key)) {
    return(paste0(
      "h'",
      paste(sprintf("%02x", as.integer(key)), collapse = ""),
      "'"
    ))
  }
  nm <- names(key)
  if (is.list(key)) {
    items <- vapply(key, zmp_key_label, "")
  } else {
    items <- zmp_scalar_labels(key)
    if (length(key) == 1L && is.null(nm) && !inherits(key, "AsIs")) {
      return(items)
    }
  }
  if (!is.null(nm)) {
    return(paste0(
      "{",
      paste(zmp_scalar_labels(nm), items, sep = ": ", collapse = ", "),
      "}"
    ))
  }
  paste0("[", paste(items, collapse = ", "), "]")
}

zmp_scalar_labels <- function(x) {
  if (is.factor(x)) {
    x <- as.character(x)
  }
  if (inherits(x, "msgpack_bigint")) {
    return(ifelse(is.na(unclass(x)), "NA", unclass(x)))
  }
  if (is.character(x)) {
    out <- encodeString(x, quote = "\"", na.encode = FALSE)
    out <- zmp_escape_bidi(out)
    out[is.na(x)] <- "NA"
    return(out)
  }
  if (is.double(x)) {
    x <- as.vector(unclass(x))
    out <- sprintf("%.17g", x)
    for (digits in 16:15) {
      fewer <- sprintf(paste0("%.", digits, "g"), x)
      exact <- !is.na(x) & as.numeric(fewer) == x
      out[exact] <- fewer[exact]
    }
    # A whole number the encoder writes as an integer, in all its digits.
    whole <- is.finite(x) &
      x == trunc(x) &
      abs(x) < 2^64 &
      !(x == 0 & 1 / x < 0)
    out[whole] <- zmp_whole_text(x[whole])
    out[is.na(x)] <- "NA"
    out[is.nan(x)] <- "NaN"
    return(out)
  }
  out <- as.character(unclass(x))
  out[is.na(x)] <- "NA"
  out
}

# The decimal digits of whole doubles below 2^64 in magnitude, exactly.
# sprintf("%.0f") is not exact beyond 2^53 everywhere: R on Windows arm64
# prints 2^63 as 9223372036854776028. So the magnitude is held as two
# base-2^32 digits, each exact in a double, and divided by ten in those one
# decimal digit at a time; no intermediate reaches 2^36.
zmp_whole_text <- function(x) {
  a <- abs(x)
  hi <- floor(a / 4294967296)
  lo <- a - hi * 4294967296
  out <- character(length(x))
  for (i in 1:20) {
    r <- hi %% 10
    hi <- (hi - r) / 10
    t <- r * 4294967296 + lo
    d <- t %% 10
    lo <- (t - d) / 10
    out <- paste0(as.character(0:9)[d + 1], out)
  }
  out <- sub("^0+(?=.)", "", out, perl = TRUE)
  neg <- x < 0
  out[neg] <- paste0("-", out[neg])
  out
}

# Bidirectional controls as \u escapes: encodeString() passes them, since
# they print as nothing.
zmp_escape_bidi <- function(s) {
  bidi <- "[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]"
  hit <- grepl(bidi, s, perl = TRUE)
  s[hit] <- vapply(
    s[hit],
    function(t) {
      cps <- utf8ToInt(enc2utf8(t))
      is_bidi <- cps %in%
        c(0x061c, 0x200e, 0x200f, 0x202a:0x202e, 0x2066:0x2069)
      parts <- ifelse(
        is_bidi,
        sprintf("\\u%04x", cps),
        vapply(cps, intToUtf8, "")
      )
      enc2native(paste(parts, collapse = ""))
    },
    "",
    USE.NAMES = FALSE
  )
  s
}
