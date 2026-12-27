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
#'   equal length, in order.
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
#'   length.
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
  keys <- as.list(keys)
  values <- as.list(values)
  if (length(keys) != length(values)) {
    zmp_invalid_argument("values", "`keys` and `values` must have the same length.", call)
  }
  structure(list(keys = unname(keys), values = unname(values)), class = "msgpack_map")
}

#' @rdname msgpack-values
#' @export
msgpack_ext <- function(type, data = raw()) {
  call <- sys.call()
  if (!is.numeric(type) || length(type) != 1L || is.na(type) ||
      type != trunc(type) || type < -128 || type > 127) {
    zmp_invalid_argument("type", "`type` must be a whole number from -128 to 127.", call)
  }
  if (!is.raw(data)) {
    zmp_invalid_argument("data", "`data` must be a raw vector.", call)
  }
  if (type == -1 && !zmp_timestamp_ok(data)) {
    zmp_invalid_argument("data", paste(
      "`data` of type -1 must be a timestamp: 4, 8 or 12 bytes,",
      "with nanoseconds below 10^9."), call)
  }
  structure(list(type = as.integer(type), data = data), class = "msgpack_ext")
}

# A timestamp payload as the check phase accepts one (src/zmp_walk.c,
# check_timestamp(); the encoder's twin is zmp_timestamp_ok() in
# src/zmp_ext.c): 4, 8 or 12 bytes, and in the 8- and 12-byte layouts a
# nanoseconds field (the top 30 bits, or the first 32) below 10^9.
zmp_timestamp_ok <- function(data) {
  n <- length(data)
  if (n == 4L) return(TRUE)
  if (n != 8L && n != 12L) return(FALSE)
  first <- sum(as.numeric(data[1:4]) * 256^(3:0))
  nanos <- if (n == 8L) first %/% 4 else first
  nanos < 1e9
}

#' @rdname msgpack-values
#' @export
msgpack_bigint <- function(x) {
  if (inherits(x, "msgpack_bigint")) return(x)
  structure(zmp_bigint_text(x, "x", sys.call()), class = "msgpack_bigint")
}

# x as canonical decimal text, or a zumsgpack_invalid_argument naming arg.
# An integer64 (bit64) is a double holding the integer's bits, so it is
# read by its as.character() method, never as a number (#66).
zmp_bigint_text <- function(x, arg, call) {
  if (inherits(x, "msgpack_bigint")) return(as.vector(unclass(x)))
  if (inherits(x, "integer64")) x <- as.character(x)
  if (is.null(x) || is.logical(x) && all(is.na(x))) x <- rep(NA_character_, length(x))
  if (is.numeric(x)) {
    if (!all(is.na(x) | (is.finite(x) & x == trunc(x) & abs(x) <= 2^53))) {
      zmp_invalid_argument(arg, sprintf(
        "`%s` must be whole numbers within 2^53; give larger ones as text.", arg), call)
    }
    text <- rep(NA_character_, length(x))
    ok <- !is.na(x)
    text[ok] <- formatC(as.double(x[ok]), format = "f", digits = 0, big.mark = "")
    x <- text
  }
  if (!is.character(x)) {
    zmp_invalid_argument(arg, sprintf("`%s` must be decimal strings or whole numbers.", arg), call)
  }
  x <- as.vector(unname(x))
  if (!all(is.na(x) | grepl("^-?(0|[1-9][0-9]*)$", x))) {
    zmp_invalid_argument(arg, sprintf(
      "`%s` must be canonical decimal integers, such as \"-12\".", arg), call)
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
`[.msgpack_bigint` <- function(x, i) structure(unclass(x)[i], class = "msgpack_bigint")

#' @export
`[[.msgpack_bigint` <- function(x, i) structure(unclass(x)[[i]], class = "msgpack_bigint")

#' @export
as.list.msgpack_bigint <- function(x, ...) lapply(seq_along(x), function(i) x[i])

#' @export
rep.msgpack_bigint <- function(x, ...) structure(rep(unclass(x), ...), class = "msgpack_bigint")

# rep_len() is not generic: rep(length.out =) is the route.

#' @export
c.msgpack_bigint <- function(...) {
  call <- sys.call()
  parts <- lapply(list(...), zmp_bigint_text, "...", call)
  structure(as.character(unlist(parts, use.names = FALSE)), class = "msgpack_bigint")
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
    zmp_invalid_argument(if (inherits(e1, "msgpack_bigint")) "e1" else "e2", paste0(
      "`", .Generic, "` is not defined for msgpack_bigint, whose values a double ",
      "may not hold: convert with as.double() first."), call)
  }
  a <- zmp_bigint_text(e1, "e1", call)
  b <- zmp_bigint_text(e2, "e2", call)
  if (!length(a) || !length(b)) return(logical())
  n <- max(length(a), length(b))
  r <- zmp_bigint_rank(c(rep_len(a, n), rep_len(b, n)))
  get(.Generic, baseenv())(r[seq_len(n)], r[n + seq_len(n)])
}

#' @export
Summary.msgpack_bigint <- function(..., na.rm = FALSE) {
  call <- sys.call()
  if (!.Generic %in% c("min", "max", "range")) {
    zmp_invalid_argument("...", paste0(
      "`", .Generic, "()` is not defined for msgpack_bigint, whose values a double ",
      "may not hold: convert with as.double() first."), call)
  }
  x <- do.call(c.msgpack_bigint, list(...))
  if (na.rm) x <- x[!is.na(unclass(x))]
  if (anyNA(unclass(x))) {
    return(structure(rep(NA_character_, if (.Generic == "range") 2L else 1L),
                     class = "msgpack_bigint"))
  }
  if (!length(x)) {
    zmp_invalid_argument("...", paste0("`", .Generic, "()` of no msgpack_bigint values."), call)
  }
  r <- zmp_bigint_rank(x)
  pick <- switch(.Generic, min = which.min(r), max = which.max(r),
                 range = c(which.min(r), which.max(r)))
  x[pick]
}

#' @export
Math.msgpack_bigint <- function(x, ...) {
  zmp_invalid_argument("x", paste0(
    "`", .Generic, "()` is not defined for msgpack_bigint, whose values a double ",
    "may not hold: convert with as.double() first."), sys.call())
}

#' @export
print.msgpack_bigint <- function(x, ...) {
  cat("<msgpack_bigint[", length(x), "]>\n", sep = "")
  if (length(x)) print(unclass(x), quote = FALSE)
  invisible(x)
}

#' @export
format.msgpack_ext <- function(x, ...) {
  d <- unclass(x)$data
  shown <- paste(sprintf("%02x", as.integer(utils::head(d, 16L))), collapse = "")
  if (length(d) > 16L) shown <- paste0(shown, "...")
  paste0("ext(", unclass(x)$type, ", h'", shown, "')")
}

#' @export
as.character.msgpack_ext <- function(x, ...) format(x)

#' @export
print.msgpack_ext <- function(x, ...) {
  cat("<msgpack_ext type ", unclass(x)$type, ", ", length(unclass(x)$data),
      if (length(unclass(x)$data) == 1L) " byte>\n" else " bytes>\n", sep = "")
  if (length(unclass(x)$data)) print(unclass(x)$data)
  invisible(x)
}

#' @export
length.msgpack_map <- function(x) length(unclass(x)$keys)

#' @export
format.msgpack_map <- function(x, ...) {
  paste0("<msgpack_map: ", length(x), if (length(x) == 1L) " entry>" else " entries>")
}

#' @export
as.character.msgpack_map <- function(x, ...) format(x)

#' @export
print.msgpack_map <- function(x, ...) {
  cat(format(x), "\n", sep = "")
  m <- unclass(x)
  for (i in seq_along(m$keys)) {
    key <- m$keys[[i]]
    label <- if (is.atomic(key) && length(key) == 1L && !is.raw(key)) format(key)
             else if (inherits(key, "msgpack_ext")) format(key)
             else paste(utils::capture.output(utils::str(key, give.head = FALSE)), collapse = " ")
    cat("[[", trimws(label), "]]\n", sep = "")
    print(m$values[[i]], ...)
  }
  invisible(x)
}
