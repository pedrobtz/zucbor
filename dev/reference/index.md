# Package index

## CBOR: decode

- [`cbor_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_decode.md)
  [`cbor_decode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_decode.md)
  : Decode CBOR
- [`cbor_decode_prefix()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_decode_prefix.md)
  : Decode the CBOR item at the start of a raw vector
- [`cbor_read()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_read.md)
  [`cbor_read_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_read.md)
  : Read CBOR from a file or connection
- [`cbor_validate()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_validate.md)
  : Validate CBOR
- [`cbor_diagnose()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_diagnose.md)
  : CBOR diagnostic notation
- [`cbor_annotate()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_annotate.md)
  : Annotated hex dump of CBOR

## CBOR: encode

- [`cbor_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_encode.md)
  [`cbor_encode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_encode.md)
  : Encode R values as CBOR

## CBOR: tags and classes of your own

- [`as_cbor()`](https://pedrobtz.github.io/zucbor/dev/reference/as_cbor.md)
  :

  Teach
  [`cbor_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor_encode.md)
  a class

## CBOR: values without an R type

- [`cbor_map()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor-values.md)
  [`cbor_tag()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor-values.md)
  [`cbor_simple()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor-values.md)
  [`cbor_bigint()`](https://pedrobtz.github.io/zucbor/dev/reference/cbor-values.md)
  : CBOR values without a native R type

## CBOR: errors and build information

- [`zucbor-conditions`](https://pedrobtz.github.io/zucbor/dev/reference/zucbor-conditions.md)
  : Conditions raised by zucbor
- [`zucbor_info()`](https://pedrobtz.github.io/zucbor/dev/reference/zucbor_info.md)
  : Build information
- [`zucbor`](https://pedrobtz.github.io/zucbor/dev/reference/zucbor-package.md)
  [`zucbor-package`](https://pedrobtz.github.io/zucbor/dev/reference/zucbor-package.md)
  : zucbor: Deterministic, Secure CBOR and MessagePack Encoding and
  Decoding

## MessagePack: decode

- [`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
  [`msgpack_decode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
  : Decode MessagePack
- [`msgpack_decode_prefix()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode_prefix.md)
  : Decode the MessagePack object at the start of a raw vector
- [`msgpack_read()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_read.md)
  : Read MessagePack from a file or connection
- [`msgpack_read_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_read_seq.md)
  : Read a sequence of MessagePack objects
- [`msgpack_validate()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_validate.md)
  : Validate MessagePack
- [`msgpack_annotate()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_annotate.md)
  : Annotated hex dump of MessagePack

## MessagePack: encode

- [`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
  [`msgpack_encode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
  : Encode R values as MessagePack

## MessagePack: classes of your own

- [`as_msgpack()`](https://pedrobtz.github.io/zucbor/dev/reference/as_msgpack.md)
  :

  Teach
  [`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
  a class

## MessagePack: values without an R type

- [`msgpack_map()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md)
  [`msgpack_ext()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md)
  [`msgpack_bigint()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md)
  : MessagePack values without a native R type

## MessagePack: errors and build information

- [`zumsgpack-conditions`](https://pedrobtz.github.io/zucbor/dev/reference/zumsgpack-conditions.md)
  : Conditions raised by the MessagePack functions
- [`zumsgpack_info()`](https://pedrobtz.github.io/zucbor/dev/reference/zumsgpack_info.md)
  : Build information
