# zumsgpack 0.0.0.9000

* Package identity: `zumsgpack_info()`, and links to zufast and zubin
  through `LinkingTo` (roadmap Stage 0).
* `msgpack_validate()` checks MessagePack without building any R value:
  every head, length and count against the bytes there are, UTF-8 in every
  `str`, the timestamp extension's three layouts, duplicate map keys by
  value, and the `max_depth`, `max_size` and `max_items` limits. Faults are
  classed conditions inheriting `zumsgpack_error`, with the byte offset
  (roadmap Stage 1).
* `msgpack_decode()`, `msgpack_decode_seq()` and `msgpack_read()` build R
  values from checked input: integers by size, floats exactly, arrays
  simplified by zucbor's lattice, maps as named lists or `msgpack_map`,
  exts as `msgpack_ext`, and integers beyond 2^53 by `big_integers`.
  `msgpack_map()`, `msgpack_ext()` and `msgpack_bigint()` construct the
  values R has no type for (roadmap Stage 2).
* `msgpack_encode()` and `msgpack_encode_seq()` write R values
  deterministically: the smallest integer form, `float 64` (or `float 32`
  when exact, with `floats = "shortest"`), one canonical NaN, `str` and
  `bin`, and map entries sorted by their encoded keys with no duplicates.
  The output buffer is zubin's, owned by an external pointer (roadmap
  Stage 3).
* Timestamps (ext type -1) decode to `POSIXct` in UTC and `POSIXct` and
  `Date` encode as the smallest of the three layouts that holds the
  instant, nanoseconds rounded by one rule on every host. `ext = "keep"`
  leaves them as `msgpack_ext`. `ext_handlers` gives meaning to extension
  types, and the `as_msgpack()` generic teaches the encoder a class
  (roadmap Stage 4).
* `msgpack_decode_prefix()` decodes the object a raw vector starts with and
  says how many bytes it used. `msgpack_read_seq()` reads objects back to
  back; with `each =` it passes each one on as soon as it has been checked
  whole, in memory bounded by the largest object (roadmap Stage 5).
* `data_frame = TRUE` decodes an array of records as a data frame, within a
  `max_cells` budget checked before allocation; data frames encode as an
  array of maps. `msgpack_annotate()` prints an annotated hex dump. Python's
  msgpack is the conformance oracle (roadmap Stage 6).
* Arrays of numbers decode faster and with a third of the memory: the
  check skips runs of fixed-size scalars by the head table, and the build
  writes an all-number array straight into its vector (roadmap Stage 7).
* Documentation: a vignette on decoding untrusted MessagePack, a
  getting-started article and an examples article (roadmap Stage 8).
* `msgpack_read()` and `msgpack_read_seq()` raise `zumsgpack_io_error`,
  with the cause, for a URL or file that cannot be opened, such as an HTTP
  404, instead of an unclassed error after a warning. The failed connection
  is closed at once (zuxml#74).
* `msgpack_read_seq(each =)` holds every object to `max_size`, as
  documented, however the stream arrives: an object longer than `max_size`
  is now `zumsgpack_size_limit` at its offset, and never reaches `each`,
  also when all of it comes in one read. Before, only an object split
  across reads was refused (#35).
