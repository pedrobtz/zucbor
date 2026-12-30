# How MessagePack maps to R

``` r

library(zucbor)
```

This article is for readers who have done
[`vignette("msgpack", package = "zucbor")`](https://pedrobtz.github.io/zucbor/dev/articles/msgpack.md)
and want to know what they will get back: what each MessagePack type
becomes in R, what each R value is written as, and which conversions do
not round-trip. The complete tables are “MessagePack to R” in
[`?msgpack_decode`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
and “R to MessagePack” in
[`?msgpack_encode`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md);
here each rule is shown with a short example.

## Vectors, lists and missing values

An atomic vector is an array; a length-one vector is a single value
unless it is wrapped in [`I()`](https://rdrr.io/r/base/AsIs.html) or
`auto_unbox = FALSE`.

``` r

msgpack_encode(1:3)
#> [1] 93 01 02 03
msgpack_encode(5L)
#> [1] 05
msgpack_encode(I(5L))
#> [1] 91 05
msgpack_encode(5L, auto_unbox = FALSE)
#> [1] 91 05
```

On the way back, an array becomes an atomic vector when its elements
agree and a list otherwise. A one-element array comes back marked with
[`I()`](https://rdrr.io/r/base/AsIs.html), so that encoding it again
gives the same bytes.

``` r

msgpack_decode(msgpack_encode(list(1L, 2.5)))     # numbers combine
#> [1] 1.0 2.5
msgpack_decode(msgpack_encode(list(1L, "a")))     # mixed kinds: a list
#> [[1]]
#> [1] 1
#> 
#> [[2]]
#> [1] "a"
str(msgpack_decode(msgpack_encode(I(5L))))     # an array of one, marked I()
#>  'AsIs' int 5
```

`NULL` and `NA` are both `nil`. Inside a vector, `nil` comes back as
`NA`; on its own, as `NULL`.

``` r

msgpack_encode(c(1L, NA, 3L))
#> [1] 93 01 c0 03
msgpack_decode(msgpack_encode(c(1L, NA, 3L)))
#> [1]  1 NA  3
msgpack_decode(msgpack_encode(NA))
#> NULL
```

Use `simplify = "none"` to get every array as a list.

``` r

msgpack_decode(msgpack_encode(1:3), simplify = "none")
#> [[1]]
#> [1] 1
#> 
#> [[2]]
#> [1] 2
#> 
#> [[3]]
#> [1] 3
```

## Maps

A fully named list or vector is a map with string keys, and a map whose
keys are all non-empty, unique strings comes back as a named list.

``` r

msgpack_decode(msgpack_encode(c(a = 1L, b = 2L)))
#> $a
#> [1] 1
#> 
#> $b
#> [1] 2
```

Map entries are written sorted by their encoded keys, which puts shorter
keys first, so the names come back in that order rather than the order
the list was built in:

``` r

names(msgpack_decode(msgpack_encode(list(ccc = 1, b = 2, aa = 3))))
#> [1] "b"   "aa"  "ccc"
```

Maps with other keys – integers, binary, nested values – are
`msgpack_map` objects, which keep the keys as they are and print each
value under its key. Build one with
[`msgpack_map()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md):

``` r

m <- msgpack_map(list(10L, 20L), list("ten", "twenty"))
b <- msgpack_encode(m)
msgpack_decode(b)
#> <msgpack_map: 2 entries>
#> [[10]]
#> [1] "ten"
#> [[20]]
#> [1] "twenty"
```

`map_keys` changes how maps are decoded: `"map"` always gives a
`msgpack_map`, and `"string"` always gives a named list, naming
non-string keys by a text rendering of them.

``` r

msgpack_decode(b, map_keys = "string")
#> $`10`
#> [1] "ten"
#> 
#> $`20`
#> [1] "twenty"
msgpack_decode(msgpack_encode(list(a = 1L)), map_keys = "map")
#> <msgpack_map: 1 entry>
#> [["a"]]
#> [1] 1
```

## Numbers

Integers come back as `integer` when R’s integer type holds them, as
`double` up to 2^53, and beyond that as `msgpack_bigint`, which keeps
the exact value as decimal text. `big_integers` chooses otherwise.

``` r

big <- msgpack_encode(msgpack_bigint("18446744073709551615"))   # 2^64 - 1
msgpack_decode(big)
#> <msgpack_bigint[1]>
#> [1] 18446744073709551615
msgpack_decode(big, big_integers = "double")
#> [1] 1.844674e+19
```

A whole double is written as an integer, since R has no integer literal:
`1` and `1L` encode the same. Other doubles are `float 64`; with
`floats = "shortest"`, a `float 32` when it holds the value exactly.

``` r

msgpack_encode(1)
#> [1] 01
msgpack_encode(0.5)
#> [1] cb 3f e0 00 00 00 00 00 00
msgpack_encode(0.5, floats = "shortest")
#> [1] ca 3f 00 00 00
```

## Strings and bytes

Character vectors are UTF-8 `str`; raw vectors are `bin`.

``` r

msgpack_encode("héllo")
#> [1] a6 68 c3 a9 6c 6c 6f
msgpack_decode(msgpack_encode(as.raw(c(0xde, 0xad, 0xbe, 0xef))))
#> [1] de ad be ef
```

## Timestamps and dates

`POSIXct` is written as MessagePack’s timestamp extension, in the
smallest of its three layouts, and comes back as a `POSIXct` in UTC. A
`Date` is a timestamp at midnight UTC.

``` r

when <- as.POSIXct("2026-10-09 12:30:00.25", tz = "UTC")
b <- msgpack_encode(when)
b
#>  [1] d7 ff 3b 9a ca 00 6a c8 de 48
format(msgpack_decode(b), "%Y-%m-%d %H:%M:%OS3 %Z")
#> [1] "2026-10-09 12:30:00.250 UTC"
msgpack_decode(msgpack_encode(as.Date("2026-10-09")))
#> [1] "2026-10-09 UTC"
```

`ext = "keep"` leaves timestamps as raw extension objects.

``` r

msgpack_decode(b, ext = "keep")
#> <msgpack_ext type -1, 8 bytes>
#> [1] 3b 9a ca 00 6a c8 de 48
```

## Extension types

An extension object is a type number and some bytes. Types without a
conversion come back as `msgpack_ext`, and
[`msgpack_ext()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md)
builds one.

``` r

e <- msgpack_ext(5, charToRaw("hi"))
msgpack_decode(msgpack_encode(e))
#> <msgpack_ext type 5, 2 bytes>
#> [1] 68 69
```

`ext_handlers` gives a type meaning on decode: each handler gets the
payload as a raw vector and returns any R value.

``` r

msgpack_decode(msgpack_encode(list(e, e)), ext_handlers = list("5" = rawToChar))
#> [[1]]
#> [1] "hi"
#> 
#> [[2]]
#> [1] "hi"
```

The encoding half is the
[`as_msgpack()`](https://pedrobtz.github.io/zucbor/dev/reference/as_msgpack.md)
generic: a method for your class returns something zucbor can encode,
often a
[`msgpack_ext()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md).
“Send a type of your own” in
[Recipes](https://pedrobtz.github.io/zucbor/dev/articles/msgpack-examples.md)
does both halves for a class of its own.

## Tables

`data_frame = TRUE` turns an array of records – one map per row, the way
most services send a table – into a data frame. Each column simplifies
as an array does. In an atomic column such as `score`, a key a row lacks
is `NA`; a column whose values do not simplify, such as `tags`, which
holds an array, is a list column, and there a missing key is `NULL`.

``` r

rows <- msgpack_encode(list(
  list(id = 1L, name = "a", score = 1.5),
  list(id = 2L, name = "b"),
  list(id = 3L, score = NULL, tags = c("x", "y"))
))
msgpack_decode(rows, data_frame = TRUE)
#>   id name score tags
#> 1  1    a   1.5 NULL
#> 2  2    b    NA NULL
#> 3  3 <NA>    NA x, y
```

A data frame encodes as such an array, and its columns come back in
sorted key order, since map keys are sorted on encode.

``` r

df <- data.frame(name = c("a", "b", NA), id = 1:3, score = c(1.5, NA, 3))
msgpack_decode(msgpack_encode(df), data_frame = TRUE)
#>   id name score
#> 1  1    a   1.5
#> 2  2    b    NA
#> 3  3 <NA>   3.0
```

## What does not round-trip

Decoding what
[`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
wrote gives back the value, with the exceptions listed under
“Conversions that do not round-trip” in
[`?msgpack_encode`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md).
Some are shown above: `NA` on its own comes back as `NULL`, a whole
double as an integer, a `Date` as a `POSIXct`, and a data frame with its
columns in sorted order. A factor comes back as its labels:

``` r

msgpack_decode(msgpack_encode(factor(c("low", "high", "low"))))
#> [1] "low"  "high" "low"
```

For input you do not control, see
[`vignette("msgpack-untrusted", package = "zucbor")`](https://pedrobtz.github.io/zucbor/dev/articles/msgpack-untrusted.md);
for worked protocol tasks, see
[Recipes](https://pedrobtz.github.io/zucbor/dev/articles/msgpack-examples.md).
