# zucbor: Deterministic, Secure CBOR and MessagePack Encoding and Decoding

Encodes R values as Concise Binary Object Representation (CBOR, RFC
8949; Bormann and Hoffman (2020)
[doi:10.17487/RFC8949](https://doi.org/10.17487/RFC8949) ) and as
MessagePack, the binary serialization format of Furuhashi (2013)
"MessagePack specification"
<https://github.com/msgpack/msgpack/blob/master/spec.md>, and decodes
both into ordinary R vectors and lists. Decoding checks the whole input
against configurable depth, size and item limits before any R object is
built, so untrusted input from network peers and devices cannot drive
large allocations. Encoding is deterministic: identical R objects always
produce identical bytes. MessagePack timestamps convert to and from
POSIXct, and extension types can be given meaning by user handlers. Uses
a bundled copy of the 'TinyCBOR' library
(<https://github.com/intel/tinycbor>), so no system library is required.

## MessagePack

The `msgpack_*()` functions,
[`as_msgpack()`](https://pedrobtz.github.io/zucbor/dev/reference/as_msgpack.md)
and
[`zumsgpack_info()`](https://pedrobtz.github.io/zucbor/dev/reference/zumsgpack_info.md)
joined from the zumsgpack package in zucbor 0.2.0, unchanged, with their
condition classes (`zumsgpack_error` and its subclasses). They read and
write MessagePack as its current specification defines it, and leave
out:

- a text notation: MessagePack has none, and zucbor does not invent one;

- the pre-2013 `raw` type, which meant text and bytes alike: every `str`
  is read as text and must be valid UTF-8, and bytes are `bin`;

- a schema language;

- a canonical form: the specification defines none, so the rules under
  "Deterministic encoding" in
  [`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
  are this package's own, and another decoder is not entitled to expect
  them.

## See also

Useful links:

- <https://github.com/pedrobtz/zucbor>

- <https://pedrobtz.github.io/zucbor/>

- Report bugs at <https://github.com/pedrobtz/zucbor/issues>

## Author

**Maintainer**: Pedro Baltazar <pedrobtz@gmail.com> \[copyright holder\]

Authors:

- Pedro Baltazar <pedrobtz@gmail.com> \[copyright holder\]

- Thiago Macieira (Author of the bundled TinyCBOR library)

Other contributors:

- Intel Corporation (TinyCBOR, bundled in src/vendor/tinycbor)
  \[copyright holder\]
