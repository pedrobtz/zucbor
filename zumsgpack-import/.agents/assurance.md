# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** delete the ones that do not apply.
- **Tables:** delete a table only when no kind requires it. Delete the
  example rows.

Written on 2026-12-26 by `pkg-assurance`, after roadmap Stage 9, from the
code and the tests' assertions. `lifecycle` is not declared: nothing
returned to R outlives the call. The encoder's zubin buffers are
finalized external pointers that the call frees on success and the
collector frees on an error; a connection passed in is the caller's, and
one opened from a path is closed by `on.exit()`. So there is no Objects
table.

Updated on 2026-12-26 by roadmap Stage 10 (#29), which closed the
gaps #35, #36, #37, #40, #41 and #42. The gaps #38, #39, #43 and #44
stay open: the roadmap defers them past 0.1.0.

## Kinds

`compiled` `untrusted-input` `spec` `emits`

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

<!-- markdownlint-disable MD013 -->
| Check         | Status  | Where                                                                                                                 |
| ------------- | ------- | --------------------------------------------------------------------------------------------------------------------- |
| sanitizers    | done    | native-checks.yaml                                                                                                    |
| valgrind      | done    | native-checks.yaml                                                                                                    |
| rchk          | done    | native-checks.yaml                                                                                                    |
| gctorture     | done    | gctorture.yaml                                                                                                        |
| analyzers     | done    | native-checks.yaml                                                                                                    |
| alloc-failure | done    | alloc-failure.yaml                                                                                                    |
| mutation      | done    | mutation.yaml (29 of 189 mutants of `zmp_walk.c` survive, each equivalent, with its reason in the roadmap's Stage 10) |
| fuzz          | done    | fuzz.yaml                                                                                                             |
| fuzz-reach    | done    | fuzz.yaml (`reach-floor: 97` over the check phase, which reaches 99.2% of its lines)                                  |
<!-- markdownlint-enable MD013 -->

`gates.yaml` (own) runs what r-actions has no workflow for: the symbol
check, the standalone check phase under ASan and UBSan over every seed in
every mode, the Python conformance run, the gcc and clang lint, the guard
mutation check (`tools/run-mutation-check`), the no-network check, the
seed generators' agreement and the fuzz canary.

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

<!-- markdownlint-disable MD013 -->
| Boundary                                                                              | Oracle                                                                                                                                                                                                                                                                                                         | Carried by                                                                                                                          |
| ------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| MessagePack decoding, every format, to R                                              | `kawanet/msgpack-test-suite`'s value for every listed encoding of every case; Python `msgpack` 1.1.1's recorded decoding of each object it wrote; Python decoding the same objects live, any difference by a named rule                                                                                        | tests/testthat/test-decode.R, tests/testthat/test-conformance.R, gates.yaml (`tools/run-conformance`)                               |
| MessagePack encoding from R, design §8 form                                           | checked-in bytes on every platform (`fixtures/encode-stage3.hex`, `encode-stage4.hex`, `expect_msgpack()`); Python `msgpack` decoding the encoding of every §7.1 row; decode then encode a fixed point over the suite and 300 generated values                                                                 | tests/testthat/test-encode.R, tests/testthat/test-handlers.R, tests/testthat/test-roundtrip.R, gates.yaml (`tools/run-conformance`) |
| Malformed input refused: truncation, `0xc1`, trailing bytes, length and count headers | every proper prefix of every suite encoding is `ZMP_ERR_TRUNCATED`; design §15's hostile inputs with their exact status and offset; the fuzz invariants (relaxing an option accepts more; one, prefix, sequence and stream agree; every proper prefix of an accepted object truncates)                         | tests/testthat/test-validate.R, tests/testthat/test-limits.R, fuzz/fuzz_check.c, fuzz/mutation_check.c                              |
| Which inputs are accepted, against an independent decoder                             | gap #38                                                                                                                                                                                                                                                                                                        | gap #38                                                                                                                             |
| The build phase over hostile input that passed the check                              | the R suite's expected values under ASan, UBSan, valgrind, gctorture and alloc-failure; no coverage-guided target reaches `zmp_build.c`                                                                                                                                                                        | gap #39                                                                                                                             |
| `str` payloads as UTF-8                                                               | every invalid class of RFC 3629 (overlong, surrogate, above U+10FFFF, five-byte, lone continuation, cut short) refused as `zumsgpack_invalid_error` in all four `str` heads, one of them checked as `ZMP_ERR_INVALID_UTF8` at its offset; the same bytes in a `bin` accepted; two- to four-byte forms accepted | tests/testthat/test-validate.R                                                                                                      |
| Timestamp extension (type -1), decoding                                               | every suite timestamp decodes to its instant in UTC; Python's timestamp objects; a `"-1"` handler recovers the exact fields; payload lengths other than 4, 8 and 12, and nanoseconds of 10^9, refused                                                                                                          | tests/testthat/test-timestamp.R, tests/testthat/test-validate.R, tests/testthat/test-conformance.R                                  |
| Timestamp extension (type -1), encoding `POSIXct` and `Date`                          | checked-in bytes at each layout's boundaries (2^32 - 1, 2^32, 2^34 - 1, 2^34, -1, -1.5) and for the rounding rule; Python decoding the `POSIXct` and `Date` rows; suite timestamps a double holds are fixed points                                                                                             | tests/testthat/test-timestamp.R, gates.yaml (`tools/run-conformance`)                                                               |
| Map keys compared by value, duplicates refused                                        | equivalent inputs compared: one key in every integer width and signedness, `float 32` and its `float 64`, every NaN, every `str` head, fixext and `ext 8`, refused as duplicates; keys distinct by value accepted; a 20,000-key map with one duplicate                                                         | tests/testthat/test-duplicate-keys.R                                                                                                |
| Sequences and streams (`msgpack_decode_seq()`, `msgpack_read_seq(each =)`)            | equivalent inputs compared: every suite encoding, concatenated and fed in blocks of 1, 2, 3, 7 and 65,536 bytes, equals `msgpack_decode_seq()` of the whole; Python's Fluentd forward stream; a malformed object's offset in the stream                                                                        | tests/testthat/test-stream.R, tests/testthat/test-conformance.R                                                                     |
| Prefixes (`msgpack_decode_prefix()`)                                                  | every suite encoding with random bytes appended decodes as itself and reports its own length consumed; trailing bytes of every kind left unread                                                                                                                                                                | tests/testthat/test-prefix.R                                                                                                        |
| Annotated hex dump (`msgpack_annotate()`)                                             | the hex column of every suite and Python object is the input, each byte once and in order; checked-in lines                                                                                                                                                                                                    | tests/testthat/test-annotate.R                                                                                                      |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

<!-- markdownlint-disable MD013 -->
| Limit                                                              | Unit                                                 | Straddled by                                                                                                                                                                                                                                                                                                                 |
| ------------------------------------------------------------------ | ---------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `max_size`, decoding, validating and reading                       | wire bytes of the whole input                        | tests/testthat/test-limits.R (19, 20 and 21 bytes at 20 on all eight paths that read an input, #35; validating: 4 passes, 3 refused), tests/testthat/test-decode.R (decoding: 3 refused), tests/testthat/test-read.R (a file at 12 and 11; `max_size + 1` bytes read from an endless connection)                             |
| `max_size`, `msgpack_read_seq(each =)`                             | wire bytes of each object                            | tests/testthat/test-stream.R (an object of 19, 20 and 21 bytes at 20 after a one-byte one, in one block, byte by byte and split across two, #35), fuzz/mutation_check.c (a 4-byte object at 3, 4 and 5 in stream mode, and a pending one), fuzz/fuzz_check.c (a stream held to a random cap agrees with the uncapped stream) |
| `max_depth`, decoding                                              | levels: arrays, maps and exts                        | tests/testthat/test-limits.R (3 and 4 at 3; an ext at 1 and 2; through `msgpack_validate()`, whose walk decoding shares), tests/testthat/test-decode.R, tests/testthat/test-stream.R                                                                                                                                         |
| `max_depth`, encoding                                              | levels: arrays, maps and exts                        | tests/testthat/test-encode.R (nesting 0 to 4 at 4, against the decoder at the same depth), tests/testthat/test-timestamp.R                                                                                                                                                                                                   |
| `max_depth` ceiling, `ZMP_MAX_DEPTH_CAP` and `zmp_max_depth_cap()` | levels                                               | tests/testthat/test-limits.R (1023 levels of arrays and of maps at `max_depth = 1023`, 1024 refused, on decode, `data_frame = TRUE`, encode, annotate and `msgpack_read_seq(each =)`; `max_depth = 1024` an argument error on every path; the C and R values equal, #40)                                                     |
| `max_items`, the general walk                                      | objects, per input; per object in a stream           | tests/testthat/test-limits.R (4 and 3 for an array, 3 and 2 for a map), tests/testthat/test-stream.R (10 and 9 per object)                                                                                                                                                                                                   |
| `max_items`, inside a run of fixed-size scalars                    | objects, counted in blocks of 65,536                 | tests/testthat/test-limits.R (mid-run at 2, 3 and 4; 70,000 fixints at 70,002, 70,001 and 70,000, and at 65,535, 65,536 and 65,537 where the limit meets the block; `float 64`s; on validate, decode and the stream, #41), fuzz/mutation_check.c (the same offsets)                                                          |
| `max_cells`                                                        | data frame cells, rows times columns                 | tests/testthat/test-dataframe.R (`n * n` and `n * n - 1`)                                                                                                                                                                                                                                                                    |
| `msgpack_bigint` on encoding                                       | the 64-bit integer range                             | tests/testthat/test-encode.R (2^64 - 1 and 2^64, -2^63 and -2^63 - 1)                                                                                                                                                                                                                                                        |
| Timestamp seconds on encoding                                      | signed 64-bit seconds                                | tests/testthat/test-timestamp.R (-2^63 and -2^63 - 2^11; 2^63 - 1024 and 2^63, and the last whole day below 2^63 s and the day after, for `POSIXct` and `Date`, #42)                                                                                                                                                         |
| A `str` decoded to an R string, `INT_MAX`                          | bytes of one `str` (R's string limit)                | gap #43                                                                                                                                                                                                                                                                                                                      |
| Encoded lengths and counts, 2^32 - 1                               | bytes of a `bin` or ext, elements of an array or map | gap #44                                                                                                                                                                                                                                                                                                                      |
| The encoding as one raw vector, `R_XLEN_T_MAX`                     | output bytes                                         | n/a: 2^52 bytes of output, which no machine that runs R can hold                                                                                                                                                                                                                                                             |
<!-- markdownlint-enable MD013 -->
