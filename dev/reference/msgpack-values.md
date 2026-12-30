# MessagePack values without a native R type

Constructors for the three values the decoder returns when R has no
faithful type of its own. The encoder accepts them too, to write those
values back.

## Usage

``` r
msgpack_map(keys = list(), values = list())

msgpack_ext(type, data = raw())

msgpack_bigint(x)
```

## Arguments

- keys, values:

  Lists (or vectors, taken element by element) of equal length. One
  `msgpack_map`, `msgpack_ext` or data frame is refused: wrap it in
  [`list()`](https://rdrr.io/r/base/list.html) to make it one key or one
  value.

- type:

  A whole number from -128 to 127.

- data:

  A raw vector.

- x:

  Decimal strings, whole numbers, or a bit64 `integer64`.

## Value

An object of class `msgpack_map`, `msgpack_ext` or `msgpack_bigint`.

## Details

- `msgpack_map()` is a map whose keys are not all non-empty, unique
  `str`s: integer keys, for example. `keys` and `values` are lists of
  equal length, in order. It prints each value under its key, the key as
  the encoder would write it and whatever the session's options: strings
  quoted and escaped, numbers in the fewest digits that read back
  exactly, an array as `[..]` and a map as `{..}`.

- `msgpack_ext()` is an extension object: `type`, a whole number from
  -128 to 127, and `data`, its payload as a raw vector. Type -1 is the
  timestamp, so its `data` must be one: 4, 8 or 12 bytes, with
  nanoseconds below 10^9 in the two layouts that carry them. The other
  negative types are reserved by the specification.

- `msgpack_bigint()` is an integer outside what a double holds exactly,
  stored as canonical decimal text. It accepts decimal strings, or whole
  numbers within 2^53, or a bit64 `integer64`, by its digits. An empty
  input gives an empty `msgpack_bigint`. MessagePack holds integers from
  -2^63 to 2^64 - 1, and the encoder refuses one outside that range.

A `msgpack_bigint` keeps its class through `[`, `[[`,
[`as.list()`](https://rdrr.io/r/base/list.html),
[`rep()`](https://rdrr.io/r/base/rep.html), and
[`c()`](https://rdrr.io/r/base/c.html) when its first argument is one,
so its elements stay integers wherever they go:
`msgpack_map(<msgpack_bigint>, values)` writes integer keys.
[`c()`](https://rdrr.io/r/base/c.html) takes other `msgpack_bigint`s,
whole numbers within 2^53, decimal strings and `NULL`, and refuses
anything else as `zumsgpack_invalid_argument`.

Comparison is exact: `==`, `!=`, `<`, `<=`, `>`, `>=`, and through them
[`sort()`](https://rdrr.io/r/base/sort.html),
[`order()`](https://rdrr.io/r/base/order.html),
[`rank()`](https://rdrr.io/r/base/rank.html),
[`min()`](https://rdrr.io/r/base/Extremes.html),
[`max()`](https://rdrr.io/r/base/Extremes.html) and
[`range()`](https://rdrr.io/r/base/range.html), compare values by sign,
number of digits and then digits, never as text (where `"9"` sorts after
`"10"`) nor as doubles (which tie beyond 2^53). The other side of a
comparison is converted as `msgpack_bigint()` converts it. Arithmetic,
[`sum()`](https://rdrr.io/r/base/sum.html),
[`prod()`](https://rdrr.io/r/base/prod.html) and the `Math` functions
such as [`abs()`](https://rdrr.io/r/base/MathFun.html) are
`zumsgpack_invalid_argument`, since a double does not hold every value:
convert with [`as.double()`](https://rdrr.io/r/base/double.html) first,
accepting its rounding beyond 2^53.

## Examples

``` r
msgpack_map(list(1L, 3L), list(-7L, "ES256"))
#> <msgpack_map: 2 entries>
#> [[1]]
#> [1] -7
#> [[3]]
#> [1] "ES256"
msgpack_ext(5, as.raw(c(0x01, 0x02)))
#> <msgpack_ext type 5, 2 bytes>
#> [1] 01 02
msgpack_bigint("18446744073709551615")
#> <msgpack_bigint[1]>
#> [1] 18446744073709551615
```
