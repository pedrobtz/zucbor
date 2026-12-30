# Get started with MessagePack

``` r

library(zucbor)
```

MessagePack is a binary format: every value is written as a **head**,
one byte or a few that say what the value is and how long, followed by
its contents. In this vignette we encode one small record, look at its
bytes, decode it back, check bytes before decoding them, and then write
several records to files and read them back, one at a time and as a
table. Afterwards you can turn R values into MessagePack and back, and
read MessagePack from files. How every type maps, extension types and
input from peers you do not trust are left to the articles listed at the
end.

## Encode a record

Our running example is one reading from a sensor: a name, a time, two
values and a flag.
[`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
turns it into a raw vector of MessagePack bytes.

``` r

reading <- list(
  sensor = "t-01",
  at = as.POSIXct("2026-12-27 09:30:00", tz = "UTC"),
  values = c(20.5, 21.5),
  ok = TRUE
)
b <- msgpack_encode(reading)
b
#>  [1] 84 a2 61 74 d6 ff 6b 30 da 98 a2 6f 6b c3 a6 73 65 6e 73 6f 72 a4 74 2d 30
#> [26] 31 a6 76 61 6c 75 65 73 92 cb 40 34 80 00 00 00 00 00 cb 40 35 80 00 00 00
#> [51] 00 00
```

The encoding is **deterministic**: the same value always gives the same
bytes, on every platform. Here the four fields in the reverse order give
an identical vector, because map entries are written sorted.

``` r

identical(b, msgpack_encode(rev(reading)))
#> [1] TRUE
```

## Look at the bytes

[`msgpack_annotate()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_annotate.md)
says what each byte is: one line per head, with its offset, its bytes in
hex and what it means, indented by nesting. The bytes of a string or an
extension follow their head on a line of their own.

``` r

msgpack_annotate(b)
#>  0  84                          fixmap(4)
#>  1  a2                            fixstr(2) "at"
#>  2  61 74
#>  4  d6 ff                         fixext 4 type -1, timestamp 32: 1798363800 s
#>  6  6b 30 da 98
#> 10  a2                            fixstr(2) "ok"
#> 11  6f 6b
#> 13  c3                            true
#> 14  a6                            fixstr(6) "sensor"
#> 15  73 65 6e 73 6f 72
#> 21  a4                            fixstr(4) "t-01"
#> 22  74 2d 30 31
#> 26  a6                            fixstr(6) "values"
#> 27  76 61 6c 75 65 73
#> 33  92                            fixarray(2)
#> 34  cb 40 34 80 00 00 00 00 00      float 64 20.5
#> 43  cb 40 35 80 00 00 00 00 00      float 64 21.5
```

The record is a `fixmap(4)`, a map of four entries. Its keys are sorted
by their encoded bytes, which puts the two-letter keys first. The time
is the timestamp extension, type -1, and the two values are an array of
two `float 64`s.

## Decode it back

[`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
turns the bytes into R values. The map becomes a named list, its names
in the order the keys were written, which here is sorted; the timestamp
becomes a `POSIXct`, and the array a double vector, since its elements
agree.

``` r

str(msgpack_decode(b))
#> List of 4
#>  $ at    : POSIXct[1:1], format: "2026-12-27 09:30:00"
#>  $ ok    : logi TRUE
#>  $ sensor: chr "t-01"
#>  $ values: num [1:2] 20.5 21.5
```

A value R has no type for comes back as one of zucbor’s own classes: a
map whose keys are not all strings as a **`msgpack_map`**, an extension
type zucbor does not convert as a `msgpack_ext`, and an integer beyond
2^53, which a double cannot hold exactly, as a `msgpack_bigint`. A
`msgpack_map` keeps its keys as they are, and
[`msgpack_map()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack-values.md)
builds one to write such a map. It prints each value under its key, here
the integers 0 and 17.

``` r

codes <- msgpack_map(list(0L, 17L), list("ok", "low battery"))
msgpack_decode(msgpack_encode(codes))
#> <msgpack_map: 2 entries>
#> [[0]]
#> [1] "ok"
#> [[17]]
#> [1] "low battery"
```

## Check before building

[`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
checks the whole input before it builds anything: every length and count
against the bytes there are, the UTF-8 of every string, duplicate keys
and the limits.
[`msgpack_validate()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_validate.md)
runs that check alone. It passes the record, and fails the same bytes
with the last one missing.

``` r

msgpack_validate(b)
#> [1] TRUE
msgpack_validate(b[-length(b)])
#> [1] FALSE
```

**Limits** bound what an input may cost. Each has a default, so a call
that sets none is bounded too. The record holds 11 objects, counting the
map, its four keys, its four values and the two elements of the array,
so `max_items = 10` refuses it. Every error zucbor raises has a class
that inherits from `zumsgpack_error`, so you can catch it by kind, here
as a `zumsgpack_limit_error`.

``` r

tryCatch(
  msgpack_decode(b, max_items = 10),
  zumsgpack_limit_error = function(e) conditionMessage(e)
)
#> [1] "MessagePack has more than max_items = 10 objects at byte 43"
```

The message names the limit and the byte where the input passed it: 43,
the second element of the array, the eleventh object.

## Read a file of records

A log or a network stream holds many separate MessagePack objects
written back to back, with nothing around them: a **sequence**.
[`msgpack_encode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
writes a list that way. We write three readings, a minute apart, to a
file; the third is not ok.

``` r

readings <- list(
  reading,
  modifyList(reading, list(at = reading$at + 60, values = c(21.5, 22.5))),
  modifyList(reading, list(at = reading$at + 120, values = c(35.5, 36.5), ok = FALSE))
)
path <- tempfile(fileext = ".msgpack")
writeBin(msgpack_encode_seq(readings), path)
```

[`msgpack_read()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_read.md)
reads exactly one object from a file or a connection, so it refuses this
file. This is the mistake to expect the first time you read a stream,
and the message names it: there are bytes after the first object.

``` r

msgpack_read(path)
#> Error in `msgpack_read()`:
#> ! MessagePack parse error at byte 52: bytes after the object
```

[`msgpack_read_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_read_seq.md)
reads a sequence. Without `each`, it returns a list with one element per
object; here we take the flag from each.

``` r

records <- msgpack_read_seq(path)
length(records)
#> [1] 3
vapply(records, function(r) r$ok, logical(1))
#> [1]  TRUE  TRUE FALSE
```

With `each`, it passes one object at a time to your function and keeps
none of them, so memory is bounded by the largest object rather than the
file. Here the function prints the time of the reading that is not ok,
and the call returns the number of objects it read.

``` r

n <- msgpack_read_seq(path, each = function(r) if (!r$ok) print(r$at))
#> [1] "2026-12-27 09:32:00 UTC"
n
#> [1] 3
```

## Make a table

Many services send a table as one array of records, one map per row.
Written with
[`msgpack_encode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md)
rather than
[`msgpack_encode_seq()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_encode.md),
the three readings are such an array, and `data_frame = TRUE` turns it
into a data frame. Each key is a column, and `values`, two numbers in
every row, is a list column.

``` r

writeBin(msgpack_encode(readings), path)
tab <- msgpack_read(path, data_frame = TRUE)
tab
#>                    at    ok sensor     values
#> 1 2026-12-27 09:30:00  TRUE   t-01 20.5, 21.5
#> 2 2026-12-27 09:31:00  TRUE   t-01 21.5, 22.5
#> 3 2026-12-27 09:32:00 FALSE   t-01 35.5, 36.5
class(tab$values)
#> [1] "list"
unlink(path)
```

## Where next

- [`vignette("msgpack-untrusted", package = "zucbor")`](https://pedrobtz.github.io/zucbor/dev/articles/msgpack-untrusted.md),
  Decode untrusted MessagePack: what the check covers, the four limits
  and their defaults, duplicate keys, and reading a stream from a
  network peer.
- [How MessagePack maps to
  R](https://pedrobtz.github.io/zucbor/articles/msgpack-mapping.html):
  what each type becomes in both directions, the classes for values R
  has no type for (`msgpack_map`, `msgpack_ext`, `msgpack_bigint`), and
  what does not round-trip.
- [Recipes](https://pedrobtz.github.io/zucbor/articles/msgpack-examples.html):
  exact nanosecond timestamps, an extension type of your own, a Fluentd
  forward stream, and MessagePack inside other framing.
- [The reference
  index](https://pedrobtz.github.io/zucbor/reference/index.html): every
  function and argument.
  [`?zucbor`](https://pedrobtz.github.io/zucbor/dev/reference/zucbor-package.md)
  says what the MessagePack functions leave out.
