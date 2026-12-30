#' @section MessagePack:
#' The `msgpack_*()` functions, [as_msgpack()] and [zumsgpack_info()]
#' joined from the zumsgpack package in zucbor 0.2.0, unchanged, with their
#' condition classes (`zumsgpack_error` and its subclasses). They read and
#' write MessagePack as its current specification defines it, and leave out:
#'
#' * a text notation: MessagePack has none, and zucbor does not invent one;
#' * the pre-2013 `raw` type, which meant text and bytes alike: every `str`
#'   is read as text and must be valid UTF-8, and bytes are `bin`;
#' * a schema language;
#' * a canonical form: the specification defines none, so the rules under
#'   "Deterministic encoding" in [msgpack_encode()] are this package's own,
#'   and another decoder is not entitled to expect them.
#'
#' @keywords internal
"_PACKAGE"

## usethis namespace: start
#' @useDynLib zucbor, .registration = TRUE
## usethis namespace: end
NULL
