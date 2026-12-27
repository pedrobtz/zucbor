# zumsgpack 0.1.0

First release.

## Decoding

* `msgpack_decode()` turns MessagePack bytes into ordinary R values:
  integers as integer or double vectors by size, floats exactly, `str` as
  UTF-8 character, `bin` as raw, arrays as atomic vectors when their
  elements agree and lists otherwise, and maps as named lists, or as
  `msgpack_map` when a key is not a string.
* Every input is checked whole before any R value is built: each length
  and count against the bytes there are, UTF-8 in every string, duplicate
  map keys by value, and the `max_depth`, `max_size` and `max_items`
  limits, each with a default. `msgpack_validate()` runs the check alone.
* Every failure is a classed condition inheriting `zumsgpack_error`, with
  the byte offset at fault and the call as you typed it.
* Timestamps (extension type -1) become `POSIXct` in UTC; other extension
  types become `msgpack_ext`, or what an `ext_handlers` function makes of
  them. Integers beyond 2^53 follow `big_integers`: `msgpack_bigint`,
  the nearest double, or an error.
* `data_frame = TRUE` reads an array of maps as a data frame, within a
  `max_cells` budget checked before anything is allocated.

## Encoding

* `msgpack_encode()` writes R values deterministically: the same value
  gives the same bytes on every platform. Integers take their smallest
  form, doubles are `float 64` (or `float 32` when exact, with
  `floats = "shortest"`), and map entries are sorted by their encoded
  keys, with duplicates refused.
* `POSIXct` and `Date` are written as timestamps, factors as their labels,
  and data frames as an array of maps, one per row. `msgpack_map()`,
  `msgpack_ext()` and `msgpack_bigint()` build the values R has no type
  for, and an `as_msgpack()` method teaches the encoder a class of your
  own.
* Values with no MessagePack form are refused, never approximated: complex
  numbers, environments, S4 objects without an `as_msgpack()` method,
  strings that cannot be translated to UTF-8, and data frame columns with
  no per-row form, such as nested data frames and matrices.

## Sequences, files and streams

* `msgpack_encode_seq()` and `msgpack_decode_seq()` write and read objects
  back to back; `msgpack_decode_prefix()` decodes the object a raw vector
  starts with and says how many bytes it used.
* `msgpack_read()` reads one object from a file, a URL or a connection,
  and `msgpack_read_seq()` a sequence. With `each =`, `msgpack_read_seq()`
  passes each object on in turn, in memory bounded by the largest object,
  and every object before a malformed one reaches it. Files are read as
  their bytes, never decompressed, and a file or URL that cannot be opened
  is `zumsgpack_io_error`.

## Tools

* `msgpack_annotate()` prints an annotated hex dump: what every byte is,
  with offsets and nesting.
* `zumsgpack_info()` reports the limits' defaults and the versions of
  zubin and zufast the package was built against.
* A vignette on decoding untrusted MessagePack, a Get started vignette,
  and website articles on how MessagePack maps to R and on recipes:
  nanosecond timestamps, a type of your own, a Fluentd forward stream.
