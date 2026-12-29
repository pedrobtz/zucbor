#' @section Scope:
#' zumsgpack reads and writes MessagePack as its current specification
#' defines it, and leaves out:
#'
#' * a text notation: MessagePack has none, and zumsgpack does not invent
#'   one;
#' * the pre-2013 `raw` type, which meant text and bytes alike: every `str`
#'   is read as text and must be valid UTF-8, and bytes are `bin`;
#' * a schema language;
#' * a canonical form: the specification defines none, so the rules under
#'   "Deterministic encoding" in [msgpack_encode()] are zumsgpack's own,
#'   and another decoder is not entitled to expect them.
#'
#' @keywords internal
"_PACKAGE"

## usethis namespace: start
#' @useDynLib zumsgpack, .registration = TRUE
## usethis namespace: end
NULL
