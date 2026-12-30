# Conditions raised by the MessagePack functions

Every error the MessagePack functions raise carries a condition class,
so it can be caught by kind rather than by matching the message, which
may change. Every class below inherits from `zumsgpack_error`.

## Details

- `zumsgpack_invalid_argument`:

  An argument was unusable: an input that is not a raw vector, a flag
  that is not `TRUE` or `FALSE`, or a limit that is not a positive whole
  number within its range, or is a classed one such as a bit64
  `integer64`. When encoding, also a value in `x` that cannot be written
  as it is: names that are partly missing, `NA` or empty; a string that
  is not valid UTF-8, cannot be translated to UTF-8 exactly or is marked
  `"bytes"`; a factor code with no level; a `msgpack_map`,
  `msgpack_ext`, `msgpack_bigint` or data frame not in the form its
  constructor gives, such as a type -1 ext whose payload is not a
  timestamp, a `msgpack_bigint` that is not character or a data frame
  that is not a list; or a data frame column without one element per
  row.

- `zumsgpack_parse_error`:

  The input is not well-formed MessagePack: it ends early (a head, a
  length or a count claims more bytes than there are), uses the reserved
  byte `0xc1`, or has bytes after the object.

- `zumsgpack_invalid_error`:

  The input is well-formed but not valid: a `str` that is not UTF-8, or
  a timestamp (ext type -1) whose payload is not 4, 8 or 12 bytes or
  whose nanoseconds exceed 999,999,999.

- `zumsgpack_duplicate_key`:

  A map has the same key twice and `duplicate_keys = FALSE`. Keys are
  compared by value.

- `zumsgpack_unrepresentable`:

  The input is valid but holds a value R cannot, such as a `str`
  containing U+0000. When encoding, `x` holds a value MessagePack
  cannot: a `msgpack_bigint` outside -2^63 .. 2^64 - 1, a time outside a
  timestamp's 64-bit seconds, or a string, raw vector, ext payload,
  array or map longer than 2^32 - 1. Running out of memory for the
  encoding is reported with this class too.

- `zumsgpack_unsupported_type`:

  An R value with no MessagePack form was given to the encoder.

- `zumsgpack_handler_error`:

  An extension handler raised an error.

- `zumsgpack_limit_error`:

  A limit was reached. The subclasses `zumsgpack_depth_limit`,
  `zumsgpack_size_limit`, `zumsgpack_item_limit` and
  `zumsgpack_cell_limit` name which one.

- `zumsgpack_io_error`:

  Opening or reading the input failed: a URL or file that cannot be
  opened, such as one that answers HTTP 404, or a connection whose read
  raises an error.

A fault while encoding says so: its message starts "cannot encode `x`".

A condition raised while checking input carries `offset`, the 0-based
byte offset of the object at fault, and `status`, the name of the
underlying status, such as `"ZMP_ERR_TRUNCATED"`. It is there for
diagnostics: branch on the class, not on it. A limit error also carries
`limit`, the argument's name, such as `"max_depth"`, and `limit_value`.
A `zumsgpack_invalid_argument` condition carries `arg`, the argument at
fault.

## Examples

``` r
tryCatch(
  msgpack_validate(as.raw(c(0x92, 0x01)), error = TRUE),
  zumsgpack_parse_error = function(e) e$offset
)
#> [1] 0
```
