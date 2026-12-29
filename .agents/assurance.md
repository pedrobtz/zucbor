# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** `lifecycle` is not declared. Nothing the package returns
  outlives the call: the encoder's two external pointers are freed before
  `cbor_encode()` returns, and a connection `cbor_read()` opens is closed
  on exit. So there is no Objects table.
- **Tables:** one row per boundary in each direction, and one per limit.

## Kinds

`compiled` `untrusted-input` `spec` `emits`

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

<!-- markdownlint-disable MD013 -->
| Check         | Status    | Where                                                                                       |
| ------------- | --------- | ------------------------------------------------------------------------------------------- |
| sanitizers    | done      | native-checks.yaml                                                                          |
| valgrind      | done      | native-checks.yaml                                                                          |
| rchk          | done      | native-checks.yaml                                                                          |
| gctorture     | done      | native-checks.yaml                                                                          |
| analyzers     | gap #76 | nothing runs `-fanalyzer`; `tools/run-lint` is compiler warnings only                       |
| alloc-failure | gap #77 | nothing injects allocation failures                                                         |
| mutation      | gap #78 | `tools/run-mutation-check` (hardening.yaml) mutates the 14 walk guards only, not the C code |
| fuzz          | done      | hardening.yaml (own): libFuzzer over the check phase, `fuzz/fuzz_check.c`, metamorphic oracles across modes, canary first |
| fuzz-reach    | gap #79 | no reach report or floor; build, encoder and printers are not fuzzed                        |
<!-- markdownlint-enable MD013 -->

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
<!-- markdownlint-enable MD013 -->
