# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** `lifecycle` is not declared. Nothing the package returns
  outlives the call: the encoder's two external pointers are freed before
  `cbor_encode()` returns, and a connection `cbor_read()` opens is closed
  on exit. The MessagePack encoder's zubin buffers are finalized external
  pointers that the call frees on success and the collector frees on an
  error; a connection passed in is the caller's, and one opened from a path
  is closed by `on.exit()`. So there is no Objects table.
- **Tables:** one row per boundary in each direction, and one per limit.
- **Two halves:** MessagePack joined from zumsgpack on 2026-12-29 (#137,
  design §21). Its rows follow the CBOR ones in each table, with its paths
  in zucbor.

## Kinds

`compiled` `untrusted-input` `spec` `emits`

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

<!-- markdownlint-disable MD013 -->
| Check         | Status    | Where                                                                                       |
| ------------- | --------- | ------------------------------------------------------------------------------------------- |
| sanitizers    | done      | native-checks.yaml (both halves: UBSan over the suite; the ASan containers run `tools/sanitizer-exercise.R` and `tools/msgpack/sanitizer-exercise.R`) |
| valgrind      | done      | native-checks.yaml (both halves)                                                            |
| rchk          | done      | native-checks.yaml (both halves)                                                            |
| gctorture     | done      | native-checks.yaml (both halves; zumsgpack's gctorture.yaml joined it)                      |
| analyzers     | done      | native-checks.yaml (all of `src/`, both halves, the vendored TinyCBOR reported apart; the CBOR half's first findings are to be read under #76) |
| alloc-failure | gap #77 | nothing injects allocation failures into the CBOR half                                      |
| alloc-failure (MessagePack) | done | alloc-failure.yaml (`tools/msgpack/alloc-exercise.R`)                                  |
| mutation      | gap #78 | `tools/run-mutation-check` (hardening.yaml) mutates the 14 walk guards only, not the C code |
| mutation (MessagePack) | done | mutation.yaml (29 of 189 mutants of `zmp_walk.c` survive: 28 equivalent, each with its reason in roadmap-msgpack.md's Stage 10, and 357:32, which hardening.yaml's exact-size ASan replays (`tools/msgpack/run-standalone`) kill, zumsgpack#78) |
| fuzz          | done      | fuzz.yaml (MessagePack: r-actions' libFuzzer over `fuzz/msgpack/fuzz_check.c`)              |
| fuzz (CBOR)   | done      | hardening.yaml (own): libFuzzer over the check phase, `fuzz/fuzz_check.c`, metamorphic oracles across modes, canary first |
| fuzz-reach    | gap #79 | no reach report or floor for the CBOR half; its build, encoder and printers are not fuzzed  |
| fuzz-reach (MessagePack) | done | fuzz.yaml (`reach-floor: 97` over the check phase, which reaches 99.2% of its lines)  |
<!-- markdownlint-enable MD013 -->

Where the halves differ, the row named for the check is the package's
status, and a row named for a half says how that half meets it. The
MessagePack rows came from zumsgpack's assurance file with zumsgpack's
issue numbers, written `zumsgpack#<n>`.

`hardening.yaml` (own) also runs, for the MessagePack half, what r-actions
has no workflow for: the symbol check, the standalone check phase under
ASan and UBSan over every seed in every mode, the Python conformance run,
the gcc and clang lint, the guard mutation check
(`tools/msgpack/run-mutation-check`), the no-network check, the seed
generators' agreement and the fuzz canary.

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

<!-- markdownlint-disable MD013 -->
| Boundary | Oracle | Carried by |
| --- | --- | --- |
| RFC 8949 item, decode | RFC 8949 Appendix A, all rows, `identical()` to the stated values; RFC 8392 CWT, RFC 8428 SenML and WebAuthn values as their specs state | tests/testthat/test-decode.R, tests/testthat/test-conformance.R |
| RFC 8949 item, decode | an independent decoder (Python `cbor2`) over the fixtures and the fuzz corpus: values and accept/reject verdicts | gap #80 |
| Not-well-formed input, reject | RFC 8949 Appendix F, QCBOR's 122 not-well-formed vectors, and every truncation of every Appendix A row, each exactly `zucbor_parse_error` | tests/testthat/test-validate.R, tests/testthat/test-decode.R, tests/testthat/test-conformance.R |
| Well-formedness verdict, check phase | metamorphic invariants: relaxing an option accepts more; item, sequence, prefix and stream modes agree | fuzz/fuzz_check.c |
| RFC 8949 item, encode | Appendix A exact bytes through decode then encode; 345 COSE ToBeSign/ToMac/AAD structures and 15 WebAuthn objects re-encode to the bytes another implementation signed | tests/testthat/test-roundtrip.R, tests/testthat/test-conformance.R, tests/testthat/test-encode.R |
| Deterministic encoding (RFC 8949 §4.2.1), encode | TinyCBOR's `CborValidateCanonicalFormat` over 300 random values and 600 random tags; Appendix A float rows; all 65,536 half patterns | tests/testthat/test-roundtrip.R, tests/testthat/test-encode.R |
| Deterministic encoding and float width, encode | an independent deterministic encoder (`cbor2` canonical, or `fxamacker/cbor` core deterministic) over random values, float32 width included | gap #81 |
| Deterministic validation (`deterministic = TRUE`), decode | on COSE, "deterministic" equals "decode then encode is exact"; Appendix A shortest rows pass | tests/testthat/test-deterministic.R, tests/testthat/test-conformance.R |
| Deterministic validation (`deterministic = TRUE`), decode | borrowed must-reject vectors for non-deterministic encodings | gap #82 |
| RFC 8742 sequence, decode | the Appendix A concatenation decoded as a sequence equals the rows decoded one by one, and read in blocks of 1, 2, 3 and 7 equals `cbor_decode_seq()` | tests/testthat/test-decode.R, tests/testthat/test-read-each.R |
| RFC 8742 sequence, encode | exact bytes, and round trip | tests/testthat/test-encode.R |
| Item at the start of framing (`cbor_decode_prefix()`), decode | an Appendix A row followed by random bytes equals `cbor_decode()` of the row, with the right `consumed`; fuzz invariant that the consumed bytes pass as one item | tests/testthat/test-prefix.R, fuzz/fuzz_check.c |
| File path, read | equals the raw vector and the `file://` URL of the same bytes, for each compression magic number | tests/testthat/test-read.R |
| Stream (`cbor_read_seq(each =)`), decode | equals `cbor_decode_seq()` over every block size tested; every truncation reads as truncation; fault class and offset equal the in-memory path; fuzz stream invariants | tests/testthat/test-read-each.R, fuzz/fuzz_check.c |
| Tags 0 and 1 (dates), decode | Appendix A tag 0 and tag 1 rows, exact values | tests/testthat/test-decode.R |
| Tags 100 and 1004 (RFC 8943), both directions | RFC 8943's own examples | gap #83 |
| Tags 2 and 3 (bignums), both directions | the four Appendix A bignum rows each way | tests/testthat/test-decode.R, tests/testthat/test-encode.R |
| Tags 2 and 3 (bignums), both directions | random magnitudes compared with an independent bignum library (`gmp`, or Python `int.from_bytes`) | gap #84 |
| Self-describe tag 55799, encode | the RFC's `d9d9f7` prefix, and round trip | tests/testthat/test-encode.R |
| Typed arrays (RFC 8746), decode | R's `writeBin()` builds each element for every tag 64–86 except reserved 76 | tests/testthat/test-typed-arrays.R |
| Typed arrays (RFC 8746), encode | exact bytes from `writeBin()` for the three tags the encoder writes (78, 86, 1040), and round trip | tests/testthat/test-typed-arrays.R |
| Multi-dimensional arrays (tags 40, 1040), both directions | round trip, and element order checked against a row-major index computed in the test | tests/testthat/test-typed-arrays.R |
| Data frames (R mapping), both directions | round trip, and RFC 8428 SenML packs | tests/testthat/test-data-frame.R |
| Diagnostic notation (RFC 8949 §8), emit | Appendix A diagnostic column, all 81 rows; cose-wg `cbor_diag` strings for 304 of 306 messages; libc `strtod()` reads 20,000 random doubles back exactly | tests/testthat/test-diagnose.R, tests/testthat/test-conformance.R |
| Annotated hex dump (`cbor_annotate()`), emit | the hex column concatenates back to the input with consistent offsets, over Appendix A and COSE | tests/testthat/test-annotate.R |
| Diagnostic notation and annotation text beyond Appendix A and COSE, emit | the `cbor-diag` tools (`cbor2diag.rb`, `cbor2pretty.rb`) over the same corpus | gap #85 |
| UTF-8 validation, decode | `base::validUTF8()` over random byte strings, and Markus Kuhn's UTF-8 stress test | gap #86 |
| Duplicate-key detection, decode | "validation refuses" equals "the decoded keys contain a repeat", over random maps | gap #87 |
| cbor/test-vectors, both directions | each vector validates, re-encodes exactly and diagnoses as stated, with differences held to rule-attributed baselines | tools/run-conformance, in native-checks.yaml |
| MessagePack decoding, every format, to R | `kawanet/msgpack-test-suite`'s value for every listed encoding of every case; Python `msgpack` 1.1.1's recorded decoding of each object it wrote; Python decoding the same objects live, any difference by a named rule | tests/testthat/test-msgpack-decode.R, tests/testthat/test-msgpack-conformance.R, hardening.yaml (`tools/msgpack/run-conformance`) |
| MessagePack encoding from R, design-msgpack.md §8 form | checked-in bytes on every platform (`fixtures/msgpack/encode-stage3.hex`, `encode-stage4.hex`, `expect_msgpack()`), and Python `msgpack` 1.1.1's recorded reading of those two files against `msgpack_decode()`'s and against `canon_r()`, design-msgpack.md §7.1 written in R apart from the encoder (zumsgpack#83); Python `msgpack` decoding the encoding of every design-msgpack.md §7.1 row; decode then encode a fixed point over the suite and 300 generated values; each head width at its limit and limit + 1, against heads Python decoded (zumsgpack#88); text by its mark and the session, against Python's `cp1252` codec and `iconv()`, every refusal classed and never an escape (zumsgpack#55); a data frame column against the same vector in a list (zumsgpack#52, zumsgpack#54); a factor's NA level against `as.character()` (zumsgpack#53); a decoded `msgpack_map` re-encoded at both `auto_unbox` (zumsgpack#59); a `msgpack_bigint` split by `[[`, `as.list()`, `c()` and `rep()`, and as `msgpack_map()` keys, against checked-in integer bytes and the element-wise construction (zumsgpack#58) | tests/testthat/test-msgpack-encode.R, tests/testthat/test-msgpack-handlers.R, tests/testthat/test-msgpack-roundtrip.R, hardening.yaml (`tools/msgpack/run-conformance`), tests/testthat/test-encode-review.R, tests/testthat/test-msgpack-classes.R |
| MessagePack malformed input refused: truncation, `0xc1`, trailing bytes, length and count headers | every proper prefix of every suite encoding is `ZMP_ERR_TRUNCATED`; design-msgpack.md §15's hostile inputs with their exact status and offset; the fuzz invariants (relaxing an option accepts more; one, prefix, sequence and stream agree; every proper prefix of an accepted object truncates) | tests/testthat/test-msgpack-validate.R, tests/testthat/test-msgpack-limits.R, fuzz/msgpack/fuzz_check.c, fuzz/msgpack/mutation_check.c |
| MessagePack: which inputs are accepted, against an independent decoder | gap #138 (zumsgpack#38, renumbered when #138 transfers it) | gap #138 (zumsgpack#38, renumbered when #138 transfers it) |
| The MessagePack build phase over hostile input that passed the check | the R suite's expected values under UBSan, valgrind, gctorture and alloc-failure; under ASan only `tools/msgpack/sanitizer-exercise.R`, since its containers have no testthat: every seed through every entry point as a crash oracle, and checked answers for the readers, hand-built encoder objects, the stream's faults by path and the interrupt unwinds in the check, the build, the shape scan, the stream and the encoder (zumsgpack#77); no coverage-guided target reaches `zmp_build.c` | gap #138 (zumsgpack#39, renumbered when #138 transfers it) |
| MessagePack `str` payloads as UTF-8 | every invalid class of RFC 3629 (overlong, surrogate, above U+10FFFF, five-byte, lone continuation, cut short) refused as `zumsgpack_invalid_error` in all four `str` heads, one of them checked as `ZMP_ERR_INVALID_UTF8` at its offset; the same bytes in a `bin` accepted; two- to four-byte forms accepted | tests/testthat/test-msgpack-validate.R |
| Timestamp extension (type -1), decoding | every suite timestamp decodes to its instant in UTC; Python's timestamp objects; a `"-1"` handler recovers the exact fields; payload lengths other than 4, 8 and 12, and nanoseconds of 10^9, refused | tests/testthat/test-timestamp.R, tests/testthat/test-msgpack-validate.R, tests/testthat/test-msgpack-conformance.R |
| Timestamp extension (type -1), encoding `POSIXct` and `Date` | checked-in bytes at each layout's boundaries (2^32 - 1, 2^32, 2^34 - 1, 2^34, -1, -1.5) and for the rounding rule; Python decoding the `POSIXct` and `Date` rows; suite timestamps a double holds are fixed points; a fractional `Date` against `as.POSIXct(format(d), tz = "UTC")` (zumsgpack#56); ext -1 payloads of 0 to 13 bytes and nanoseconds of 10^9 refused in `msgpack_ext()` and hand-built, every accepted one validating (zumsgpack#57) | tests/testthat/test-timestamp.R, hardening.yaml (`tools/msgpack/run-conformance`), tests/testthat/test-msgpack-classes.R |
| MessagePack map keys compared by value, duplicates refused | equivalent inputs compared: one key in every integer width and signedness, `float 32` and its `float 64`, every NaN, every `str` head, fixext and `ext 8`, refused as duplicates; keys distinct by value accepted; a 32,768-key map with one duplicate, at the later copy's offset; the sort's cost, 32,768 reversed and shuffled keys held to n ceiling(log2 n) + n key comparisons counted in C, which an insertion sort (536,887,295) fails (zumsgpack#76) | tests/testthat/test-msgpack-duplicate-keys.R |
| Sequences and streams (`msgpack_decode_seq()`, `msgpack_read_seq(each =)`) | equivalent inputs compared: every suite encoding, concatenated and fed in blocks of 1, 2, 3, 7 and 65,536 bytes, equals `msgpack_decode_seq()` of the whole; Python's Fluentd forward stream; each kind of fault (`0xc1`, a duplicate key, U+0000 in a `str`, `big_integers = "error"`, a `map_keys = "string"` collision, `max_cells`, a handler's error, `max_size` per object) after good objects, by path and in blocks of 1, 7 and 65,536 bytes: `each` receives `msgpack_decode_seq()` of the good prefix, then the fault at `msgpack_decode_seq()`'s offset in the stream (zumsgpack#46, zumsgpack#51); a stream sent in pieces with reads that find nothing yet between them, scripted through the read primitive, gives every reader every object (zumsgpack#63); the reads' sizes, and the read after which each object reaches `each`, for objects of 65,535, 65,536, 65,537 and 300,000 bytes (zumsgpack#64) | tests/testthat/test-stream.R, tests/testthat/test-msgpack-read.R, tests/testthat/test-msgpack-conformance.R |
| Prefixes (`msgpack_decode_prefix()`) | every suite encoding with random bytes appended decodes as itself and reports its own length consumed; trailing bytes of every kind left unread | tests/testthat/test-msgpack-prefix.R |
| Annotated hex dump (`msgpack_annotate()`) | the hex column of every suite and Python object is the input, each byte once and in order; checked-in lines; a `str` preview's escapes, every C1 and bidirectional control and its neighbours, and its cut at 32 bytes, against checked-in text (zumsgpack#91) | tests/testthat/test-msgpack-annotate.R |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

<!-- markdownlint-disable MD013 -->
| Limit | Unit | Straddled by |
| --- | --- | --- |
| `max_depth`, decode | containers and tags; a scalar is no level | tests/testthat/test-limits.R, through `cbor_validate()` for arrays and tags |
| `max_depth`, decode, other paths | containers and tags | tests/testthat/test-limit-paths.R: arrays, maps and tags at depth 2, 3 and 4 under `max_depth = 3` on all ten decode, diagnose, annotate and read paths |
| `ZU_MAX_DEPTH_CAP` 1023 (TinyCBOR `CBOR_PARSER_MAX_RECURSIONS` - 1) | containers and tags | tests/testthat/test-limits.R at 1023 and 1024; src/zu_tinycbor_check.c fails the build on drift |
| `ZU_MAX_DEPTH_CAP` under `deterministic = TRUE`, and for maps | containers and tags | tests/testthat/test-limit-paths.R: arrays, maps and tags at 1022, 1023 and 1024 with `deterministic = TRUE` on every path |
| `max_depth`, encode | containers and tags, as on decode | tests/testthat/test-encode.R, tests/testthat/test-typed-arrays.R, tests/testthat/test-data-frame.R, tests/testthat/test-handlers.R |
| `max_depth`, encode, under `cbor_encode_seq()`, `self_describe` and the cap | containers and tags | tests/testthat/test-encode.R: the smallest `max_depth` that encodes, decoded at it and one below, over eleven shapes, both encoders, with and without `self_describe`; the cap at 1022, 1023 and 1024 on every path; argument edges |
| `max_items` | items, every tag and string chunk included; summed over a sequence, per item with `each =` | tests/testthat/test-limits.R (`cbor_validate()`), tests/testthat/test-read-each.R (`each =`) |
| `max_items`, other paths and the sum over a sequence | items | tests/testthat/test-limit-paths.R: 5, 6 and 7 for a six-item value on every path; two three-item values summed at 5, 6 and 7 on the six sequence paths, and per item with `each =` at 2 and 3 |
| `max_size` | input bytes; for `cbor_read()`, bytes read from the connection; for `each =`, one item's bytes | tests/testthat/test-limits.R (`cbor_validate()`), tests/testthat/test-read.R (path) |
| `max_size`, other paths, the 64 KiB read chunk and the `each =` block | input bytes | tests/testthat/test-limit-paths.R: every path at limit ± 1; `cbor_read()` and `cbor_read_seq()` at 65,535 to 65,537 with the bytes taken from the connection; a 70,000-byte item after a short one under `each =` |
| `max_cells` | rows times columns of one data frame | tests/testthat/test-data-frame.R (`cbor_decode()`) |
| `max_cells`, sequence, prefix and read paths | cells | tests/testthat/test-limit-paths.R: a 2×3 frame at 5, 6 and 7 on the seven paths that build, and per item in a sequence |
| Limit arguments: whole number from 1 to 2^53, `Inf` for size and items | argument value | tests/testthat/test-limits.R, through `cbor_validate()` only |
| Limit arguments at every entry point, and 2^53 accepted | argument value | tests/testthat/test-limit-paths.R: every path × every limit argument × ten bad values, `e$arg` checked; 1, 2^53 and `Inf` accepted (1 and 1023 for `max_depth`) |
| `ZU_BIGNUM_MAX_BYTES` 128 | bignum payload bytes | tests/testthat/test-decode.R, tag 2 at 128 and 129 |
| `ZU_BIGNUM_MAX_BYTES` for tag 3 | bignum payload bytes | gap #84 |
| `cbor_annotate()` caps: indent 16 levels, preview 32 bytes, row 16 bytes | levels; content bytes | tests/testthat/test-annotate.R: arrays and tags at 15, 16 and 17 levels; text and byte strings of 15 to 17 and 31 to 33 bytes, with exact indentation, preview and row widths, and the hex column concatenating back to the input |
| Length headers beyond the remaining input (TinyCBOR and the walk) | input bytes | tests/testthat/test-limits.R, the Appendix F vectors, and the `length-headers` case of tools/run-mutation-check |
| MessagePack `max_size`, decoding, validating and reading | wire bytes of the whole input | tests/testthat/test-msgpack-limits.R (19, 20 and 21 bytes at 20 on all eight paths that read an input, zumsgpack#35; validating: 4 passes, 3 refused), tests/testthat/test-msgpack-decode.R (decoding: 3 refused), tests/testthat/test-msgpack-read.R (a file at 12 and 11; `max_size + 1` bytes read from an endless connection) |
| MessagePack `max_size`, `msgpack_read_seq(each =)` | wire bytes of each object | tests/testthat/test-stream.R (an object of 19, 20 and 21 bytes at 20 after a one-byte one, in one block, byte by byte and split across two, zumsgpack#35; `each` receives exactly the object before the one refused, zumsgpack#46), fuzz/msgpack/mutation_check.c (a 4-byte object at 3, 4 and 5 in stream mode, and a pending one), fuzz/msgpack/fuzz_check.c (a stream held to a random cap agrees with the uncapped stream) |
| MessagePack `max_depth`, decoding | levels: arrays, maps and exts | tests/testthat/test-msgpack-limits.R (3 and 4 at 3; an ext at 1 and 2; through `msgpack_validate()`, whose walk decoding shares), tests/testthat/test-msgpack-decode.R, tests/testthat/test-stream.R |
| MessagePack `max_depth`, encoding | levels: arrays, maps and exts | tests/testthat/test-msgpack-encode.R (nesting 0 to 4 at 4, against the decoder at the same depth), tests/testthat/test-timestamp.R, tests/testthat/test-encode-review.R (zero-row frames, and frames with rows, at d - 1, d and d + 1 against the decoder, zumsgpack#72) |
| MessagePack `max_depth` ceiling, `ZMP_MAX_DEPTH_CAP` and `zmp_max_depth_cap()` | levels | tests/testthat/test-msgpack-limits.R (1023 levels of arrays and of maps at `max_depth = 1023`, 1024 refused, on decode, `data_frame = TRUE`, encode, annotate and `msgpack_read_seq(each =)`; `max_depth = 1024` an argument error on every path; the C and R values equal, zumsgpack#40) |
| MessagePack `max_items`, the general walk | objects, per input; per object in a stream | tests/testthat/test-msgpack-limits.R (4 and 3 for an array, 3 and 2 for a map), tests/testthat/test-stream.R (10 and 9 per object), fuzz/msgpack/fuzz_check.c (every accepted input's least limit k, in one, sequence and stream mode, refused at k - 1 and a limit drawn from the input passing exactly at k or more; a sequence's k the sum of its objects', a stream's the largest, zumsgpack#90) |
| MessagePack `max_items`, inside a run of fixed-size scalars | objects, counted in blocks of 65,536 | tests/testthat/test-msgpack-limits.R (mid-run at 2, 3 and 4; 70,000 fixints at 70,002, 70,001 and 70,000, and at 65,535, 65,536 and 65,537 where the limit meets the block; `float 64`s; on validate, decode and the stream, zumsgpack#41), fuzz/msgpack/mutation_check.c (the same offsets) |
| MessagePack `max_cells` | data frame cells, rows times columns | tests/testthat/test-msgpack-dataframe.R (`n * n` and `n * n - 1`; `n * n - 1`, `n * n` and `n * n + 1` for a nested frame, at its offset, on all six decode routes, `msgpack_read_seq(each =)` among them, and `max_cells = 0` refused on each, zumsgpack#80), tests/testthat/test-stream.R (a frame over `max_cells` after good objects in a stream, zumsgpack#46) |
| MessagePack `msgpack_bigint` on encoding | the 64-bit integer range | tests/testthat/test-msgpack-encode.R (2^64 - 1 and 2^64, -2^63 and -2^63 - 1) |
| MessagePack timestamp seconds on encoding | signed 64-bit seconds | tests/testthat/test-timestamp.R (-2^63 and -2^63 - 2^11; 2^63 - 1024 and 2^63, and the last whole day below 2^63 s and the day after, for `POSIXct` and `Date`, zumsgpack#42) |
| MessagePack `str` decoded to an R string, `INT_MAX` | bytes of one `str` (R's string limit) | gap #138 (zumsgpack#43, renumbered when #138 transfers it) |
| MessagePack encoded lengths and counts, 2^32 - 1 | bytes of a `bin` or ext, elements of an array or map | gap #138 (zumsgpack#44, renumbered when #138 transfers it) |
| MessagePack encoding as one raw vector, `R_XLEN_T_MAX` | output bytes | n/a: 2^52 bytes of output, which no machine that runs R can hold |
<!-- markdownlint-enable MD013 -->
