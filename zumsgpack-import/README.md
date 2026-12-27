
<!-- README.md is generated from README.Rmd. Please edit that file -->

# zumsgpack

<!-- badges: start -->

[![R-CMD-check](https://github.com/pedrobtz/zumsgpack/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/pedrobtz/zumsgpack/actions/workflows/R-CMD-check.yaml)
[![coverage](https://raw.githubusercontent.com/pedrobtz/zumsgpack/gh-pages/badges/coverage.svg)](https://github.com/pedrobtz/zumsgpack/actions/workflows/coverage.yaml)
<!-- badges: end -->

zumsgpack encodes R values as [MessagePack](https://msgpack.org), the
binary format of Fluentd’s forward protocol and neovim’s RPC, and
decodes MessagePack into ordinary R vectors and lists.

- Decoding checks the whole input before it builds any R value, and
  refuses it when a length or count claims more bytes than there are, a
  string is not UTF-8, a map repeats a key, or a limit on size, depth or
  items is passed. Five bytes that claim more than four billion elements
  are refused before R allocates for them.
- Encoding is deterministic: the same R value gives the same bytes on
  every platform, so the bytes can be hashed or signed.
- Timestamps become `POSIXct`, arrays of records become data frames on
  request, and a stream can be read one object at a time, in memory
  bounded by the largest object.

## Installation

zumsgpack is not on CRAN yet. Install it from r-universe:

``` r
install.packages("zumsgpack", repos = c("https://pedrobtz.r-universe.dev", "https://cloud.r-project.org"))
```

or the development version from GitHub:

``` r
# install.packages("pak")
pak::pak("pedrobtz/zumsgpack")
```

## Usage

``` r
library(zumsgpack)
```

`msgpack_encode()` turns an R value into MessagePack bytes:

``` r
b <- msgpack_encode(list(name = "sensor-1", values = c(20.5, 21.5), ok = TRUE))
b
#>  [1] 83 a2 6f 6b c3 a4 6e 61 6d 65 a8 73 65 6e 73 6f 72 2d 31 a6 76 61 6c 75 65
#> [26] 73 92 cb 40 34 80 00 00 00 00 00 cb 40 35 80 00 00 00 00 00
```

`msgpack_decode()` turns the bytes back into R values. The names come
back in the order the encoder sorted the keys, shorter first, so the
bytes never depend on the order the list was built in:

``` r
str(msgpack_decode(b))
#> List of 3
#>  $ ok    : logi TRUE
#>  $ name  : chr "sensor-1"
#>  $ values: num [1:2] 20.5 21.5
```

zumsgpack also reads files and streams, refuses bad input with classed
errors, and shows where every byte went; [Get
started](https://pedrobtz.github.io/zumsgpack/articles/zumsgpack.html)
shows how.

## Learn more

- [Get
  started](https://pedrobtz.github.io/zumsgpack/articles/zumsgpack.html):
  encode a record, read its bytes, decode it, and read a file of
  records.
- [Decode untrusted
  MessagePack](https://pedrobtz.github.io/zumsgpack/articles/untrusted.html):
  what the decoder checks, the limits and their defaults, and streams
  from network peers.
- [Recipes](https://pedrobtz.github.io/zumsgpack/articles/examples.html):
  timestamps to the nanosecond, a type of your own, a Fluentd forward
  stream.
- [How MessagePack maps to
  R](https://pedrobtz.github.io/zumsgpack/articles/mapping.html): what
  each type becomes, both ways, and what does not round-trip.
- [Reference](https://pedrobtz.github.io/zumsgpack/reference/index.html):
  every function and argument, and what the package leaves out.

zumsgpack follows the design of
[zucbor](https://CRAN.R-project.org/package=zucbor), its sibling for
CBOR, so code for one reads like code for the other; to use MessagePack
from C++ in a package of your own, see
[RcppMsgPack](https://CRAN.R-project.org/package=RcppMsgPack), which
provides the msgpack-c headers.
