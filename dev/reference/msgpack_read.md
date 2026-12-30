# Read MessagePack from a file or connection

Reads the input and decodes it as
[`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
would. At most `max_size + 1` bytes are ever read, so an oversized file
or an endless connection fails with `zumsgpack_size_limit` rather than
exhausting memory.

## Usage

``` r
msgpack_read(file, ..., max_size = 64 * 1024^2)
```

## Arguments

- file:

  A file path, a URL, or a connection.

- ...:

  Arguments passed on to
  [`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md).
  They are checked before the input is opened, and any other argument is
  `zumsgpack_invalid_argument`.

- max_size:

  Largest input allowed, in bytes, or `Inf`.

## Value

The decoded value, as
[`msgpack_decode()`](https://pedrobtz.github.io/zucbor/dev/reference/msgpack_decode.md)
returns it.

## Details

A string with an `http`, `https`, `ftp`, `ftps` or `file` scheme is read
with [`url()`](https://rdrr.io/r/base/connections.html), any other
string as a file path. A file's bytes are read as they are, never
decompressed, whatever they start with; pass
[`gzfile()`](https://rdrr.io/r/base/connections.html) for a compressed
file. A connection that is not open is opened in `"rb"` mode and closed
afterwards; an open one must be binary, is read from its current
position, and is left open. A URL or file that does not exist or cannot
be opened fails with `zumsgpack_io_error`, whose message gives the
cause.

On a non-blocking connection, which
[`socketConnection()`](https://rdrr.io/r/base/connections.html) opens by
default, a read that finds no bytes yet is not the end of the input: it
waits for more, and the input ends when the peer closes the connection.
A peer silent for longer than `getOption("timeout")` seconds fails with
`zumsgpack_io_error`. On a blocking connection, R reports a read that
its own `timeout` ends as the end of the input, and the readers cannot
tell the two apart (#99).

## Examples

``` r
path <- tempfile(fileext = ".msgpack")
writeBin(as.raw(c(0x81, 0xa1, 0x61, 0x01)), path)
msgpack_read(path)
#> $a
#> [1] 1
#> 
unlink(path)
```
