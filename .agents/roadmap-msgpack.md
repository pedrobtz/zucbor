# zumsgpack — Roadmap to 0.1.0 (first CRAN release)

> **zumsgpack's roadmap, kept as it stood** when zumsgpack joined zucbor on
> 2026-12-29 (#137). zucbor's [roadmap.md](roadmap.md) carries v0.2.0 from
> here, and [design.md](design.md) §21 says what joined. Paths below are
> zumsgpack's: `tools/` is now `tools/msgpack/` and `fuzz/` is
> `fuzz/msgpack/`.

Companion to [design-msgpack.md](design-msgpack.md). Section references (§) point there;
references to `zucbor` name its design (`zucbor` §n) or its roadmap
(`zucbor` Stage n) explicitly.

zumsgpack is `zucbor` with a different head reader (§1, D2), so this
roadmap is `zucbor`'s with the stages regrouped as §19 lists them and
with `zucbor`'s *What actually happened* notes turned into instructions.
Where a `zucbor` lesson applies, the stage says so in a **Carried over**
list, so that nothing `zucbor` paid for is paid for twice. Where a
`zucbor` criterion does not apply because of §6.5, the stage says that
too.

Status: re-planned 2026-12-26. Stages 0 to 8 were merged by 2026-10-09
(stage tiers did not exist then, so their CI column is empty). The re-plan
moves Stage 8's release items into Stages 9 and 12, adds the closing
stages the portfolio now requires (Assurance, Full CI, v0.1.0 readiness,
Review), and drops the human submission steps: 0.1.0 goes on r-universe
first, and CRAN is decided later (`pkg-submit`).
Target: v0.1.0, the first release.
Tracking: [v0.1.0 (#11)](https://github.com/pedrobtz/zumsgpack/issues/11),
with one sub-issue per stage.

## Stages

<!-- markdownlint-disable MD013 -->
| Stage | Title | CI | Issue | Pull request | Done |
| --- | --- | --- | --- | --- | --- |
| 0 | [Package identity and a clean baseline](#stage-0--package-identity-and-a-clean-baseline--s) | — | [#19](https://github.com/pedrobtz/zumsgpack/issues/19) | [#1](https://github.com/pedrobtz/zumsgpack/pull/1) | 2026-10-09 |
| 1 | [The head table and the check phase](#stage-1--the-head-table-and-the-check-phase--m) | — | [#20](https://github.com/pedrobtz/zumsgpack/issues/20) | [#2](https://github.com/pedrobtz/zumsgpack/pull/2) | 2026-10-09 |
| 2 | [The build phase: scalars, arrays, the lattice, maps](#stage-2--the-build-phase-scalars-arrays-the-lattice-maps--m) | — | [#21](https://github.com/pedrobtz/zumsgpack/issues/21) | [#3](https://github.com/pedrobtz/zumsgpack/pull/3) | 2026-10-09 |
| 3 | [The encoder on `zubin`'s buffer](#stage-3--the-encoder-on-zubins-buffer--m) | — | [#22](https://github.com/pedrobtz/zumsgpack/issues/22) | [#4](https://github.com/pedrobtz/zumsgpack/pull/4) | 2026-10-09 |
| 4 | [Timestamps, exts, handlers, `as_msgpack()`](#stage-4--timestamps-exts-handlers-as_msgpack--m) | — | [#23](https://github.com/pedrobtz/zumsgpack/issues/23) | [#5](https://github.com/pedrobtz/zumsgpack/pull/5) | 2026-10-09 |
| 5 | [Sequences, prefix, stream mode, `msgpack_read_seq(each =)`](#stage-5--sequences-prefix-stream-mode-msgpack_read_seqeach---m) | — | [#24](https://github.com/pedrobtz/zumsgpack/issues/24) | [#6](https://github.com/pedrobtz/zumsgpack/pull/6) | 2026-10-09 |
| 6 | [Data frames, annotate, conformance corpus](#stage-6--data-frames-annotate-conformance-corpus--m) | — | [#25](https://github.com/pedrobtz/zumsgpack/issues/25) | [#7](https://github.com/pedrobtz/zumsgpack/pull/7) | 2026-10-09 |
| 7 | [Hardening: fuzz, mutation, sanitizers, benchmarks](#stage-7--hardening-fuzz-mutation-sanitizers-benchmarks--m) | — | [#26](https://github.com/pedrobtz/zumsgpack/issues/26) | [#8](https://github.com/pedrobtz/zumsgpack/pull/8) | 2026-10-09 |
| 8 | [Documentation and release preparation](#stage-8--documentation-and-release-preparation--s) | — | [#27](https://github.com/pedrobtz/zumsgpack/issues/27) | [#9](https://github.com/pedrobtz/zumsgpack/pull/9) | 2026-10-09 |
| 9 | [CI on r-actions](#stage-9--ci-on-r-actions--m) | quick | [#28](https://github.com/pedrobtz/zumsgpack/issues/28) | [#34](https://github.com/pedrobtz/zumsgpack/pull/34) | 2026-12-26 |
| 10 | [Assurance](#stage-10--assurance--s) | quick | [#29](https://github.com/pedrobtz/zumsgpack/issues/29) | [#48](https://github.com/pedrobtz/zumsgpack/pull/48) | 2026-12-26 |
| 11 | [Full CI](#stage-11--full-ci--s) | full | [#30](https://github.com/pedrobtz/zumsgpack/issues/30) | [#49](https://github.com/pedrobtz/zumsgpack/pull/49) | 2026-12-26 |
| 12 | [v0.1.0 readiness](#stage-12--v010-readiness--s) | full | [#31](https://github.com/pedrobtz/zumsgpack/issues/31) | [#50](https://github.com/pedrobtz/zumsgpack/pull/50) | 2026-12-26 |
| 13 | [Review](#stage-13--review--m) | full | [#32](https://github.com/pedrobtz/zumsgpack/issues/32) | [#100](https://github.com/pedrobtz/zumsgpack/pull/100), [#101](https://github.com/pedrobtz/zumsgpack/pull/101), [#102](https://github.com/pedrobtz/zumsgpack/pull/102) | 2026-12-27 |
<!-- markdownlint-enable MD013 -->

## Sequencing principles

1. **The check phase lands before the builder.** Limits, duplicate keys
   and validation are the security core (§4, §12). Building R objects
   first means retrofitting limits into code that already assumes they
   hold.
2. **The check phase is R-free from its first commit.** `zucbor` made it
   R-free at Stage 7 to fuzz it; here `src/zmp_walk.c` compiles with
   `-DZMP_STANDALONE` from Stage 1, which is also what makes acceptance
   criterion 2 structural rather than behavioural.
3. **The encoder lands before hardening.** Round trip is the strongest
   oracle available (§15); every stage after Stage 3 gets a better suite
   for free.
4. **Fixtures come from other implementations, never by hand** (§15), and
   they arrive when the first test needs them (Stage 1), not at the
   conformance stage. Stage 6 adds the runner, the oracle and the rest of
   the corpus.
5. **Every stage ends with something runnable and tested,** and **a stage
   is done when its exit criteria pass in CI on all three platforms**, not
   when the code is written.
6. **Gates need canaries.** A gate (symbol check, lint, fuzz, mutation,
   conformance baseline) is trusted once it has been seen to fail on
   purpose, not before.
7. **Change the design in the same commit as the contract.** A stage that
   changes a decision in §17 or answers a question in §18 edits design.md
   in that commit, along with the roxygen table and the tests that state
   it.
8. **Stay in step with `zucbor`.** A decision that differs from `zucbor`'s
   goes into §6.5, or it is a bug. A lesson learnt here that applies to
   `zucbor` is filed there as an issue in the same week.

Sizes are §19's: **S** ≈ a sitting, **M** ≈ a few, **L** ≈ the stage is
the week. `zucbor`'s check and build stages were L; these are M because
the design, the lattice and the tests already exist, but if Stage 1 or 2
runs long, that is why.

**"v1" means the first release's scope** (§2 *In v0.1.0*). It ships as
0.1.0 at Stage 8; 1.0.0 comes after a real consumer has used the API.

**Status never goes in a heading.** A heading is
`## Stage N — Title · Size` and nothing else; a stage's state is the
**Status:** line directly under it. Status words in a heading change its
GitHub anchor, which breaks every issue that links to the stage.

**Tracking.** One pull request per stage, linking to its heading here,
merged when its CI is green. This file stays authoritative: a stage's
**Status:** line is updated in its own pull request.

---

## Stage 0 — Package identity and a clean baseline · S

**Issue.** [#19](https://github.com/pedrobtz/zumsgpack/issues/19), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

The repository is the `usethis` skeleton plus pkgdown. Clear it, give it
its family identity (§3), and prove the providers link before any format
code is written.

**Do**

- **Check the providers first.** D3 assumes `zufast` and `zubin` are on
  CRAN (§14). On 2026-10-05 `zubin` was not (its roadmap: waiting for
  `zufast`). Record what CRAN has today in this stage's notes. Until both
  are there, develop with `Remotes: pedrobtz/zufast, pedrobtz/zubin` in
  `DESCRIPTION`, and add a Stage 8 blocker that removes it. Nothing in
  Stages 1–7 waits on CRAN; Stage 8 does.
- `DESCRIPTION`: real `Title` and `Description`; `Authors@R` (Pedro
  Baltazar, `aut`/`cre`/`cph`); `URL` and `BugReports`;
  `Depends: R (>= 4.1)`; `Language: en-GB`;
  `LinkingTo: zubin (>= 0.1.0), zufast (>= 0.1.0)`;
  `Suggests: testthat (>= 3.0.0), withr` (the rest of §14's `Suggests`
  arrive with the stage that uses them).
- `LICENSE` / `LICENSE.md` name a real copyright holder. No vendored code,
  so no other `cph` (D1).
- `.Rbuildignore`: `^tools$`, `^fuzz$`, `^\.agents$`, and the
  `src/**/*.o`, `*.so`, `*.dll` patterns.
- `NEWS.md`: `# zumsgpack 0.0.0.9000`.
- **The shared object.** Replace `src/zumsgpack.c` with `src/init.c`:
  `R_init_zumsgpack` with `R_registerRoutines()`,
  `R_useDynamicSymbols(FALSE)` and `R_forceSymbols(TRUE)`, the only
  symbol given default visibility. `src/Makevars` with
  `PKG_CFLAGS = $(C_VISIBILITY)`, and nothing in `Makevars.win` (R falls
  back to `Makevars`).
- **Include both providers' headers from one translation unit** and call
  one function from each (`zuf_load_be32()`, `zb_r_buf_new()`), so the
  `LinkingTo` is exercised rather than declared.
- `zumsgpack_info()` (R1): package version, the `zufast` and `zubin`
  header versions it was built against, and the default limits (§5,
  §12), including the 1023 depth cap.
- `tools/check-symbols`: `nm` over the built shared object, failing on any
  exported symbol other than `R_init_zumsgpack` and on `stdout`, `stderr`,
  `printf`, `puts`, `abort`, `exit`, `__assert_fail` and `__assert_rtn`.
  **Plant a `fprintf(stderr, …)` in a scratch copy and see it fail.**
- **Verify the `zmp_` prefix again** (§3) against every checked-out
  sibling's `src/` and `inst/include/`, and record the command and the
  date here.
- **Consumer inventory.** Write down, in this file, which packages will
  call zumsgpack and how. §3 names none; check every sibling's design for
  MessagePack, Redis, Fluentd or neovim, and record the result even if it
  is "none".
- Replace the template test with `tests/testthat/test-init.R` (the DLL is
  loaded and registered) and `test-info.R`, in the same commit that
  removes the template, so `tests/testthat/` is never empty.
- Turn design.md's header from *RFC, Proposed* into the package's own
  design: status *Adopted*, the date, and a line saying the RFC text is
  kept as the starting point.

**Carried over from `zucbor`**

- An empty `tests/testthat/` next to `tests/testthat.R` is a hard check
  error (`zucbor` Stage 0).
- roxygen2 8.1.0 rewrites `RoxygenNote` into
  `Config/roxygen2/version`; keep 8.1.0 or newer.
- `R CMD check --as-cran` does not show the development-version NOTE
  locally; that comes from the incoming checks.
- The symbol check must list `assert`'s symbols and must look for the
  stream (`__stderrp`, `stderr`), not only function names: clang rewrites
  `fprintf` into `fwrite` (`zucbor` Stage 1).

**Exit**

- `R CMD check --as-cran` passes on the full CI matrix.
- `tools/check-symbols` passes and has been seen to fail.
- The providers' status, the prefix check and the consumer inventory are
  written here.

**Providers (2026-10-09).** Neither `zufast` nor `zubin` is on CRAN
(`available.packages()` from cloud.r-project.org lists neither). Both are
public on GitHub and come in through `Remotes:`. `zubin`'s headers are
still version `0.0.0`, so `LinkingTo: zubin` carries no version bound until
it is released; Stage 8 restores `(>= 0.1.0)`.

**Prefix (2026-10-09).** `grep -rlE '\b(zmp_|ZMP_)'` over the `.c`, `.h`,
`.cpp` and `.R` files of every checked-out sibling (26 `zu*` repositories
and the rest of `~/src/github.com/pedrobtz`) finds nothing outside
zumsgpack.

**Consumer inventory (2026-10-09)**

| Candidate | How it would consume zumsgpack | Confirmed? |
|---|---|---|
| any `zu*` sibling | — | No. No sibling design mentions MessagePack, Redis, Fluentd or neovim; `zubin/.agents/ideas.md` lists `RcppMsgPack` and `msgpackR` only as packages not to duplicate |

**No consumer is confirmed**, so v1 is the R API alone, as §3 says, and
nothing in it is shaped around a particular sibling.

**What actually happened**

- `git rm` of the template test removed `tests/testthat/`, as the roadmap
  warned; the tests were written into a recreated directory before
  anything was built.
- `zubin-r.h` does not include `zubin/version.h`; `ZUBIN_VERSION` needs
  `<zubin.h>` first.
- `tools/check-symbols` gained a second check beyond `zucbor`'s: the only
  defined external text symbol may be `R_init_zumsgpack`. Both halves were
  seen to fail: a planted `fprintf(stderr, …)` was caught through
  `___stderrp`, and a planted `visibility("default")` function by name.
- zubin already has big-endian puts (`zb_put_u16be` … `zb_put_f64be`), so
  the encoder needs `zufast`'s stores only for scratch bytes outside a
  `zb_buf`.
- The milestone and issues are not created: the stages are tracked by
  their pull requests instead, one per stage, each linking its heading.

---

## Stage 1 — The head table and the check phase · M

**Issue.** [#20](https://github.com/pedrobtz/zumsgpack/issues/20), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

The core. Everything after it relies on what this stage guarantees, and
the stage's output is a user-facing function, `msgpack_validate()`.

**Do**

- **Conditions.** `src/zmp_cond.c`: classed conditions raised from C with
  the user's call attached; the status enumerator and its name table
  (§11, "zumsgpack's own enumerator"). `R/conditions.R` for R-side
  argument errors of the same shape. `?"zumsgpack-conditions"` documents
  the §11 hierarchy.
- **Arguments.** Validation of `max_size`, `max_depth`, `max_items`:
  positive whole numbers, `Inf` where allowed, `max_depth` ≤ 1023
  (§12).
- **The head table.** `src/zmp_head.c` (or a `static const` table in the
  walk): 256 entries giving kind, head length (1, 2, 3, 5 or 9), what the
  head carries (count, payload length or value) and `fixext`'s fixed
  payload length (§9). `0xc1` is the only invalid byte. A test enumerates
  all 256 bytes against an independent table written from the spec's own
  format list.
- **The walk.** `src/zmp_walk.c` behind `src/zmp_check.h`, R-free and
  building with `-DZMP_STANDALONE` against an arena from this stage on
  (principle 2). Scratch memory, interrupts and offsets reach R through
  hooks in `zmp_check.h`, as `zucbor`'s do. One iterative walk with an
  explicit container stack sized from `max_depth`; byte offsets on every
  fault; a trailing-bytes check; interrupts every 65,536 items.
- **Guards**, each a single-line `/* GUARD: name */` marker so the
  mutation tool of Stage 7 can disable it:
  - `length-headers`: every `str`/`bin`/`ext` length against the bytes
    remaining, before the payload is touched;
  - `container-count`: every array count against the bytes remaining,
    and every map count against half of them;
  - `depth`, `items`, `size`, `trailing-bytes`;
  - `utf8`: every `str` payload through `zuf_utf8_valid()`, in the walk;
  - `duplicate-keys`: per-map key descriptors, merge-sorted (never
    `qsort()`), adjacent comparison by value (§6.1);
  - `timestamp`: ext −1 payload length 4, 8 or 12, and nanoseconds
    ≤ 999,999,999 in the 64- and 96-bit forms (§6.1, §9).
- **The plan.** The walk records every container's element count in
  preorder (§4), which the build phase of Stage 2 allocates from.
- **Check modes.** One object and a sequence now; prefix and stream arrive
  at Stage 5, but the mode is an enumerator from the start
  (`zucbor` Stage 11's `mode = 0, 1, 2`), not a growing set of flags.
- **Export `msgpack_validate(x, sequence = FALSE, ..., error = FALSE)`.**
  `error = TRUE` raises the classed condition rather than returning
  `FALSE`, which the tests need and so will users (`zucbor` Stage 2).
- **Fixtures, first instalment.** `tools/update-fixtures` fetches
  `kawanet/msgpack-test-suite` at a pinned revision and converts its YAML
  to JSON once, in `tools/` (§18 Q4, closed here as recommended). A
  manifest records source, revision, licence and SHA-256. Valid cases
  validate; the test helper decodes their hex, never hand-written bytes.
- **Hostile inputs** (§15), each a permanent regression: `0xdd` and `0xdf`
  with a count of 2^32−1 and no elements; `0xdb ff ff ff ff` with a short
  payload; `0x91` nested 10^6 deep; a map with the same key as `fixint`,
  `uint 8` and `uint 16`; a `str` with every invalid UTF-8 class; ext −1
  with a 5-byte payload; `timestamp 64` with nanoseconds of 10^9; `0xc1`;
  every proper prefix of every valid fixture.
- **`native-checks.yaml` now,** not at Stage 7 (`zucbor` brought it
  forward to its check stage for the same reason): UBSan over the suite
  with `-UNDEBUG`, the ASan containers over `tools/sanitizer-exercise.R`,
  valgrind, a blocking `rchk`, and `tools/check-symbols`.

**Duplicate keys: the comparison classes to test** (§6.1, `zucbor` §6.5)

- Same integer in every width: positive `fixint`, `uint 8/16/32/64`, and
  **a non-negative value in a signed form** (`int 8` holding 5), which
  MessagePack allows and CBOR cannot express.
- Same negative integer as negative `fixint`, `int 8/16/32/64`.
- `float 32` 1.0 against `float 64` 1.0: the same key.
- `int` 1 against `float` 1.0: different keys.
- `fixstr`, `str 8`, `str 16` with the same bytes: the same key.
- `str` "a" against `bin` "a": different keys.
- Equal `ext` objects by type and payload, including `fixext` against
  `ext 8` of the same length: the same key.
- Equal nested arrays and maps as keys.

**Not applicable from `zucbor`** (§6.5): indefinite lengths, string
chunks, the odd-map guard, tag-content rules, half floats, simple values,
`deterministic =` (D11), and TinyCBOR's status table.

**Carried over from `zucbor`**

- Check every length against the bytes left *before* any size arithmetic,
  so a 4 GiB claim is a `zumsgpack_parse_error` at offset 0
  (`zucbor` Stage 2).
- `NULL + 0` is undefined in C: test for the empty map before forming a
  pointer into the key array.
- Shared test helpers live in `helper-*.R`; `shuffle = TRUE` reorders a
  file's top-level definitions too.
- Bulk checks compute every outcome and assert once, naming the failing
  inputs; thousands of `expect_error()` calls made `zucbor`'s suite take
  20 s.

**Exit**

- Every valid case of the test suite validates; every hostile input above
  fails with its own class, `offset` and `status`, with no crash and no
  stack overflow, the deep cases also under a 1 MB stack in the sanitizer
  job.
- Each limit trips its own class with `limit` and `limit_value` set; a
  test asserts every status enumerator maps to a class.
- The standalone build compiles with no R headers on the include path.
- ASan, UBSan (`-UNDEBUG`) and `rchk` clean.

**What actually happened**

- **The suite already ships as JSON.** `kawanet/msgpack-test-suite` has
  `dist/msgpack-test-suite.json` beside its YAML, so §18 Q4 closed with no
  conversion of our own. `tools/update-fixtures` checks the download
  against a pinned SHA-256 and writes one TSV row per encoding (85 cases,
  233 encodings), the value as R source text, so the tests need no JSON
  parser.
- **The head table is built by the compiler.** A conditional expression
  over struct values is not a constant expression in C, and repeating a
  row through nested macros splits it at its commas. Each repeat macro
  takes a row macro's *name* and calls it, so the 128 positive fixints,
  the fix ranges and the 32 negative fixints are one line each, and the
  32 formats from `0xc0` to `0xdf` a row each. `test-head.R` compares all
  256 entries with a table written in the test from the spec.
- **The standalone gate arrived with the walk.** `fuzz/probe` (built by
  `tools/build-standalone` with no R include path) prints a status per
  file; `tools/run-standalone` runs it under ASan and UBSan over 1,922
  seeds (every suite encoding, each of its proper prefixes, and the
  hostile list) in all five modes, in the `gates` workflow. Clean.
- **Stream mode exists already.** The check modes are one enumerator, as
  planned, and the stream rule (stop before an object the input ends
  inside, with `max_items` per object) cost a dozen lines, so the walk has
  it now and Stage 5 only exposes it.
- **A count is refused at its container.** The count guard runs before the
  first element, so `93 01 02` (three elements promised, two there) is
  truncation at offset 0, not at offset 3. Every proper prefix is still
  `ZMP_ERR_TRUNCATED`; only the offset says which guard saw it.
- **Container keys compare by bytes,** as zucbor's do: `[1]` and
  `[uint 8 1]` are two keys. Scalar keys compare by value, including an
  `int 8` holding 5 against a positive fixint 5, and a `float 32` against
  the `float 64` it widens to. `-0.0` and `0.0` are two keys (by bits, as
  zucbor). `?msgpack_validate` says all of this.
- **An ext is a level.** `max_depth = 1` accepts a top-level ext and
  refuses one inside an array, so the encoder must charge the same at
  Stage 3.

---

## Stage 2 — The build phase: scalars, arrays, the lattice, maps · M

**Issue.** [#21](https://github.com/pedrobtz/zumsgpack/issues/21), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

**Do**

- `src/zmp_build.c`: recursion bounded by the checked depth, allocation
  from the plan only (never from a length header), one CHARSXP maker with
  the NUL guard (`zumsgpack_unrepresentable`, §6.1).
- **Integers** (§6.1): `integer`, then `double` up to 2^53, then
  `big_integers = c("bigint", "double", "error")`. `uint 64` above 2^63
  is the common case here; test both 64-bit boundaries in every form.
  `msgpack_bigint` holds at most 64 bits, so its decimal conversion is
  `zufast`'s integer formatting, not a bignum routine.
- **Floats**: `float 32` widened exactly; every `float 64` NaN payload
  kept, so `NA_real_`'s bits survive.
- **The lattice** (§6.2, `zucbor` §6.3 verbatim), staging scalar array
  elements in C rather than one R object per element (`zucbor` Stage 8's
  largest decode win).
- **Maps** under all three `map_keys` modes, and `duplicate_keys = TRUE`
  producing `msgpack_map`. Non-text keys under `map_keys = "string"` are
  named by a single formatter, floats by their shortest round-trip
  decimal (`zucbor` Stage 3 and 5).
- **Exts** decode to `msgpack_ext` (type and data) for now; the timestamp
  conversion and handlers are Stage 4's. Reserved types −2 to −128 are
  read, not refused (§18 Q2, closed here as recommended).
- **The value classes**: `msgpack_map()`, `msgpack_ext()`,
  `msgpack_bigint()` constructors that validate their input;
  `print`/`format`/`as.character`/`length`; `as.numeric.msgpack_bigint`
  (removed in Stage 13: S3 dispatch calls `as.double()`, #95).
- **Export `msgpack_decode()`, `msgpack_decode_seq()`, and
  `msgpack_read()`** over a bounded `readBin()` loop that reads at most
  `max_size + 1` bytes (§10). The source helper is `zucbor`'s
  `R/zu_source.R`, copied.
- **Write the §6 tables into roxygen now**, from design.md, with one test
  per row.

**Carried over from `zucbor`**

- **One-element arrays decode as `I()`**, and **logical is a kind of its
  own**: both were found by `zucbor`'s round-trip test and are already in
  §6.2; test them here so Stage 3 does not rediscover them.
- Make `-0` at run time (`neg_zero()`), never as a literal: R's byte-code
  compiler folds `-0` to `+0`.
- Build exact floats from their bits (`f64()`, `f32()`), not decimal
  literals: R's parser is off by one ulp on macOS arm64.
- Raise build-phase faults with the user's call wrapped in `quote()`, and
  never through `do.call()`, which re-evaluates the call.
- `PROTECT` every argument to `Rf_setAttrib()` that allocates (`rchk`
  found `Rf_mkString("UTC")` unprotected).
- `close()` destroys an R connection; a test must not ask a closed
  connection whether it is open.

**Exit**

- Every §6.1 row has a test; roxygen, design.md and tests agree.
- Every case of the test suite decodes to the value the suite states,
  checked with `identical()` (timestamps excepted until Stage 4).
- Clean under `gctorture(TRUE)`; the fifty-times interleaved
  failing/succeeding test passes.
- The interrupt test (`setTimeLimit(elapsed = 0.01)` inside the decoding
  expression, over millions of empty arrays) unwinds, and the same input
  then decodes in full.
- `msgpack_read()` on an endless connection stops one byte past
  `max_size`.

**What actually happened**

- **The builder is zucbor's, re-pointed.** `src/zmp_build.c` keeps the
  staged arrays, the lattice, the `I()` marking and the map paths line for
  line; what changed is that it reads heads with `zmp_read_head()` at a
  cursor instead of walking TinyCBOR's iterator. Containers still take
  their size from the plan, never from a head.
- **The head's integer form made the ladder free.** `zmp_read_head()`
  stores a negative integer as `-(v + 1)` with a flag, which is CBOR's own
  encoding of negatives, so zucbor's `integer_value()` applies unchanged:
  `integer` from -(2^31 - 1) to 2^31 - 1, `double` within 2^53 (both
  signs, so -2^53 is a double), then `big_integers`. `msgpack_bigint`'s
  decimal comes from `zuf_write_u64()`.
- **Key names for `map_keys = "string"` are zumsgpack's own.**
  MessagePack has no notation, so non-`str` keys are named by a small
  JSON-like formatter in the build phase: integers in decimal, floats by
  `zuf_format_f64_opt()` with a forced `.0` (so `1.0` never reads as `1`),
  `nil`, `true`, `h'..'`, `ext(t, h'..')`, `[..]` and `{..}`. Keys that
  collide once named are `zumsgpack_duplicate_key`
  (`ZMP_ERR_KEY_COLLISION`), as in zucbor.
- **The suite compares by shape.** jsonlite reads `{}` as an unnamed
  `list()`, the same as `[]`, and a one-element array decodes as an `I()`
  vector, so the suite test flattens both sides to one JSON-like shape;
  the per-row tests check types exactly. Timestamps wait for Stage 4.
- **The interrupt test runs unskipped locally** (1.5 million empty maps,
  interrupted by `setTimeLimit()`, then decoded in full), and the
  gctorture test compares five mixed inputs and one fault with the
  untortured results.
- `tools/sanitizer-exercise.R` now decodes every seed under all 36 option
  sets, as one object and as a sequence: 138,384 decodes, faults
  included, in about eleven seconds unsanitized.

---

## Stage 3 — The encoder on `zubin`'s buffer · M

**Issue.** [#22](https://github.com/pedrobtz/zumsgpack/issues/22), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

**Do**

- `src/zmp_encode.c`: one pass into a `zb_buf` owned by a finalized
  external pointer from `zb_r_buf_new()` (§4, §13). No measuring pass:
  that was the last of `zucbor`'s encoder slow-downs, and the buffer
  makes it unnecessary.
- **Map keys** encoded into per-key sub-buffers, merge-sorted with
  `memcmp`, checked for duplicates, then written (§8 rule 4). Partial,
  duplicate, `NA` and empty names refused (§7.1).
- **The §7.1 mapping** except timestamps and data frames: smallest
  integer forms for values and lengths (§8 rule 1, non-negative values
  always in the unsigned family); whole doubles within −2^63 … 2^64−1 and
  not `-0` as integers (D6); `float 64` for the rest (D4), and
  `floats = "shortest"` writing `float 32` when it round-trips exactly;
  `str` and `bin`, never the old `raw` (§8 rule 3); factors as labels;
  `msgpack_bigint` within 64 bits, otherwise
  `zumsgpack_unrepresentable`; `msgpack_map` and `msgpack_ext`;
  `auto_unbox` and `I()`.
- **Refuse what has no row yet.** `POSIXct` and `Date` arrive at Stage 4
  and data frames at Stage 6; until then each is
  `zumsgpack_unsupported_type`, so no interim encoding (a data frame as a
  map of columns) ever exists to be relied on.
- Floats written through `zuf_store_be32/64`, never `memcpy()`, so a
  big-endian host writes the same bytes.
- Depth charged exactly as the decoder charges it (§12).
- **Export `msgpack_encode()` and `msgpack_encode_seq()`.**
- **Round-trip property tests** (`test-roundtrip.R`, §15): 300 generated
  nested values, each encoded twice and decoded back; every test-suite
  case in §8 form satisfies `msgpack_encode(msgpack_decode(b)) == b`.
- **The cross-platform fixture**: a checked-in hex encoding of one large
  mixed value exercising every encoder path of this stage, compared byte
  for byte on every CI platform. Stage 4 adds a second fixture rather
  than changing this one.

**Carried over from `zucbor`**

- Each non-text key is encoded once, into its own buffer, so an
  `as_msgpack()` method on a key (Stage 4) never runs twice
  (`zucbor` Stage 10).
- If entry pools are kept per depth for map sorting, a map's end must
  forget every deeper pool: `zucbor` had a latent use after free there
  that no test caught until the sanitizer exerciser was given its shape.
- `rchk` cannot balance a `PROTECT` inside a two-pass loop, and objects
  held across allocations need protecting (`zucbor` Stage 7's findings in
  its encoder).

**Exit**

- Every test-suite case in §8 form encodes to its exact bytes.
- The cross-platform fixture is byte-identical on every CI platform.
- `msgpack_encode()` at `max_depth = d` never produces output
  `msgpack_decode(max_depth = d)` refuses, at `d` and `d + 1`, for every
  container kind.
- `gctorture(TRUE)` and `rchk` clean; an error from inside the encoder
  (unsupported type deep in a map) leaks no buffer under ASan.

**What actually happened**

- **NaN is canonical, which the design did not say.** §8 lists the rules
  that make output byte-identical across platforms, but R's `NaN` is
  `0/0`, whose bits differ by host: x86's default NaN has the sign bit
  set, ARM's does not. Writing a NaN's own bits would have made the
  cross-platform fixture depend on the CI runner. Every NaN is written as
  `cb 7f f8 00 …` (`ca 7f c0 00 00` under `floats = "shortest"`), and §8
  rule 2 says so now. `NA_real_` is not a float: it is `nil`, as §7.1
  already said, so no NaN payload needs keeping on encode; the decoder
  still keeps every payload it reads.
- **R's parser struck again.** The test for a double `float 32` cannot
  hold used the literal `1e300`, which R on macOS arm64 reads one ulp
  away from the nearest double (`…75a0`, not `…759c`). The encoder wrote
  exactly the bits it was given; the test and the fixture value now build
  that double from its bits, as zucbor's Stage 3 learnt to. Had the
  fixture kept the literal, it would have failed on every x86 runner.
- **The buffer is zubin's, so there is no measuring pass and no
  hand-written owner.** The output and each non-`str` key are a
  `zb_buf` from `zb_r_buf_new()`; zubin's big-endian puts write every
  field. zucbor's per-depth entry pools are gone: each map `R_alloc()`s
  its entries inside its own `vmax` mark, so no pool can outlive the map
  that made it, which is the use after free zucbor's Stage 10 found.
- **The order of `str` keys needs no encoding.** A `str` head grows with
  the length (`0xa0 + n`, then `0xd9`, `0xda`, `0xdb`), so the bytewise
  order of encoded `str` keys is length, then bytes, exactly as in CBOR.
- **Timestamps and data frames are refused until their stages,** as
  planned: `POSIXct`, `Date` and `data.frame` are
  `zumsgpack_unsupported_type`, so a data frame never falls through to
  the named-list path.
- The round-trip property holds over 300 generated values (including
  exts with random types and payloads), every suite case re-encodes to
  one of its listed encodings (numbers aside, whose whole-valued float
  forms come back as integers, §7.2), and the cross-platform fixture is
  1,094 bytes.

---

## Stage 4 — Timestamps, exts, handlers, `as_msgpack()` · M

**Issue.** [#23](https://github.com/pedrobtz/zumsgpack/issues/23), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

**Do**

- **Decoding timestamps** (§6.1, D8): `timestamp 32`, `64` and `96` to
  `POSIXct` in UTC under `ext = "convert"` (the default); `ext = "keep"`
  leaves them as `msgpack_ext`. `POSIXct` is kind "classed scalar" in the
  lattice and stays its class (§6.2).
- **Encoding timestamps** (§7.1, §8 rule 5, D7): `POSIXct` as the smallest
  of the three encodings that holds the instant, `Date` at midnight UTC.
  **Decide and write into §8 how a double becomes (seconds,
  nanoseconds)**: floor the seconds, round the fraction to the nearest
  nanosecond, carry at 10^9, and pre-1970 instants as `timestamp 96` with
  negative seconds and non-negative nanoseconds. The rule has to be one a
  big-endian or 32-bit platform computes identically; test values on
  either side of each encoding's boundary (2^32 s, 2^34 s, negative, a
  nanosecond carry).
- **`ext_handlers`** (§6.3): a named list keyed by type −128 … 127 as a
  string; names checked by their digits, not parsed as numbers. A handler
  receives the payload as `raw` and returns any R value, kind "other";
  `"-1"` overrides the timestamp conversion. Handlers run only after the
  check has accepted the whole input. An error inside one is
  `zumsgpack_handler_error` with `type` and `parent`.
- **`as_msgpack()`**, an exported S3 generic: called once for a class the
  encoder does not know; its result is not converted again (only its
  elements are); the default method returns its input; `I()` alone
  neither counts as known nor asks for a call. An error in a method
  propagates unchanged.
- **§18 Q1, closed as recommended:** no `timestamp =` argument; the
  examples article (Stage 8) shows a `"-1"` handler returning seconds and
  nanoseconds as integers.
- The second cross-platform fixture: `POSIXct`, `Date`, an `as_msgpack()`
  method and an `msgpack_ext`, byte-identical on every CI platform. Stage
  3's fixture is unchanged.

**Exit**

- Every timestamp case of the test suite decodes to its instant and
  re-encodes to its bytes when they are in §8 form.
- A `"-1"` handler and an `as_msgpack()` method round-trip a
  nanosecond-exact value.
- A handler that errors, one that returns a huge object, and one that
  calls `msgpack_decode()` again (seeing its own limits, not the outer
  call's) are each tested.
- gctorture, `rchk`, UBSan and ASan clean over the handler and method
  paths; the interrupt test passes with a handler in the input.
- Stage 3's fixture is unchanged.

**What actually happened**

- **The rule for nanoseconds is written into §8 rule 5:** `floor()` for
  the seconds, the fraction times 10^9 rounded half away from zero, a
  carry at 10^9. Each step is one correctly rounded IEEE operation (the
  subtraction is exact by Sterbenz's lemma), so the bytes cannot depend
  on the host. Tests pin the edges: `1 - 2^-40` is the whole second 1,
  2^-31 s rounds to no nanoseconds and 2^-29 s to 2, −1.5 s is −2 s plus
  500,000,000 ns, and the 32- and 34-bit boundaries choose their layouts.
- **Which suite timestamps survive a double is now measured, not argued.**
  Every case with whole seconds is a fixed point, and so is every case
  within 2^20 s of the epoch; `1514862245.678901234` is not, since near
  2018 a double resolves about 2^-22 s. That is §7.2's documented loss,
  and a `"-1"` handler keeps the fields exactly (a test reads all three
  layouts that way), which closes §18 Q1 as recommended: no `timestamp =`
  argument.
- **Handlers are a 256-slot table.** Types are small, so the build looks
  a handler up by `type + 128` rather than by binary search as zucbor
  does over 2^53 tag numbers. Names are still checked by their digits:
  `"05"`, `"+5"` and `"5.0"` would all parse as 5.
- **zucbor's design carried over unchanged** for the rest: a handler wins
  over the conversion whatever `ext` says, its result is kind "other",
  an error in it is `zumsgpack_handler_error` with `type` and `parent`,
  a nested `msgpack_decode()` sees its own limits, and nothing runs before
  the check has passed (a test shows a handler for a valid ext does not
  run when a later key is a duplicate). `as_msgpack()` runs once, its
  result is not converted again, a method returning its own class is
  refused, and a method on a map key runs exactly once.
- **The second fixture is 232 bytes**: every layout and boundary, pre-1970
  instants, Dates, an `I()`-wrapped `POSIXct`, a class with a method, and
  a raw ext −1. Stage 3's fixture did not change.
- **rchk could not see through `&x`.** The first version of the
  `as_msgpack()` hook took the value's address, and rchk ignores any
  variable whose address is taken, so it left `zmp_encode_value()`
  unanalysed and the blocking job failed on an incomplete result rather
  than a finding. The hook takes the value and returns whether it wrote
  it.

---

## Stage 5 — Sequences, prefix, stream mode, `msgpack_read_seq(each =)` · M

**Issue.** [#24](https://github.com/pedrobtz/zumsgpack/issues/24), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

MessagePack streams are unframed objects back to back (§10): Fluentd
forward, neovim RPC, `msgpack.Unpacker`. This stage makes them readable
in memory bounded by the largest object.

**Do**

- **Prefix mode** and **`msgpack_decode_prefix(x, ...)`**, returning
  `list(value = , consumed = )`. The check covers the first object only;
  the bytes after it are neither read nor trusted, and the documentation
  says so. An empty input is `zumsgpack_parse_error`.
- **Stream mode**: the walk stops without a fault when, and only when, the
  status is truncation (§4: in MessagePack every truncation is "fewer
  bytes than the head or the length says", one status). Anything else is
  a fault at its offset in the stream.
- **`msgpack_read_seq(file, ..., each = NULL)`**. Without `each`, a list
  of every object, the whole source bounded by `max_size`. With a
  function, each object is checked whole, built, passed on and dropped;
  the call returns the count, and `max_size` and `max_items` bound one
  object, not the stream (§12).
- Reading from a connection in blocks, keeping only the unconsumed tail
  between reads.

**Ahead of `zucbor`.** `zucbor` Stage 15 is the same feature and is not
started (checked 2026-10-09). Whichever package lands it first sets the
pattern: write the decisions into this design and file the matching
issue on `zucbor` (principle 8).

**Exit**

- The stream invariants (§15) over every fixture fed in blocks of 1, 2, 3
  and 7 bytes: the same objects as a whole-input decode.
- Every proper prefix of every fixture is truncation in stream mode and
  `zumsgpack_parse_error` in object mode.
- Prefix: trailing garbage, trailing valid objects, an object exactly
  filling the input, and every fixture with random bytes appended.
- 10^6 objects from a connection are read with `each =` in memory bounded
  by the largest object; an interrupt during the read unwinds; a
  malformed object stops the read with its offset in the stream.

**What actually happened**

- **Most of the stage was already built.** The walk got stream mode at
  Stage 1 and the builder needed one more case, so the stage is mostly
  R: `zmp_read_stream()` keeps the unconsumed tail, appends each block,
  runs check and build in stream mode over it, passes every complete
  object to `each`, and drops what was consumed.
- **Reads grow with the tail, so one large object stays linear.** A block
  is at least as long as the tail already held. Without that, a 64 MiB
  object arriving in 64 KiB blocks would be re-checked a thousand times,
  about 32 GiB of scanning; with it, the reads double and the work is a
  small multiple of the object. A pending tail longer than `max_size` is
  `zumsgpack_size_limit` at its offset, which is what stops a head
  claiming 4 GiB: in stream mode that claim is "read more", not a fault,
  so the size limit is the guard (tested).
- **Truncation is one status, as §4 said,** so the stream rule needed no
  new distinction in the walk: the stream invariants hold over every
  suite encoding fed in blocks of 1, 2, 3 and 7 bytes, and every proper
  prefix of an object at the end of a stream is a parse error at that
  object's offset.
- **zucbor has not built this yet** (its Stage 15 is not started), so the
  decisions are this package's: offsets are stream positions, an error in
  `each` propagates unchanged and the objects before it have been passed
  on, and the count is returned invisibly. They go to zucbor as an issue
  when its stage starts (principle 8).
- A million small maps stream through `each` in about a second, holding
  one block of values at a time.

---

## Stage 6 — Data frames, annotate, conformance corpus · M

**Issue.** [#25](https://github.com/pedrobtz/zumsgpack/issues/25), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete.

**Do**

- **Data frames** (§6.4, §7.1). Encoding: an array of one `str`-keyed map
  per row, keys sorted like any map's, `NA` as `nil`, row names dropped,
  list columns allowed. Decoding, opt-in with `data_frame = TRUE`: an
  array whose elements are all text-keyed maps becomes a data frame,
  columns in first-seen order, missing keys `NA`, each column through the
  lattice, bounded by `max_cells` before allocation. `zucbor` Stage 14 is
  the same feature, also not started; principle 8 applies.
- **`msgpack_annotate(x, sequence = FALSE, ...)`**: runs after the check;
  one line per head with offset (decimal, 0-based), hex, indentation by
  depth and meaning (`map(2)`, `str(1) "a"`, `ext(-1, 8) timestamp`,
  `float32 1.5`); payloads in rows of 16 bytes so every byte appears
  exactly once; previews capped at 32 bytes and indentation at 16 levels
  so output is bounded by a constant multiple of the input
  (`zucbor` Stage 13's refinement).
- **The rest of the corpus** (§15) through `tools/update-fixtures`:
  `msgpack/msgpack-c`'s test vectors at a pinned revision, and files
  written by Python's `msgpack` at a pinned version through
  `tools/make-fixtures.py` (every §7.1 shape, every integer boundary,
  every timestamp form, a Fluentd forward-mode stream). Manifest entries
  for each.
- **`tools/run-conformance`**: checks every fixture against its source's
  SHA-256 and runs the suites against baselines attributed by rule, not
  by file name, so a new deviation cannot hide inside a known one. It
  runs as the `conformance` job.
- **The oracle**: Python's `msgpack` through `reticulate`, in the
  conformance job only, never in the CRAN suite. Every fixture is
  decoded by both and compared; every §7.1 row is encoded by zumsgpack
  and unpacked by Python.

**Exit**

- Data frames round-trip modulo the documented losses (row names, factor
  levels, column order); the cell budget refuses a quadratic input (rows
  that share no keys) before allocating.
- Every test-suite case annotates with each input byte exactly once,
  checked mechanically.
- The conformance run has zero unexplained deviations and has been seen
  to fail with a baseline lowered and with a rule removed.
- The oracle agrees on every fixture in both directions.

**What actually happened**

- **msgpack-c has no test vectors to fetch.** Its `test/` directory is
  C++ code (`pack_unpack_c.cpp`, `streaming_c.cpp`), not data, so the
  corpus is the suite plus Python's objects; design §15 says so now.
- **Python's objects carry Python's own decoding.** `tools/make-fixtures.py`
  (msgpack 1.1.1, pinned and checked) writes 91 objects: every integer
  boundary, floats in both widths, every str, bin, array and map head up
  to 16 bits, exts, eleven timestamps, a table of records and a Fluentd
  forward-mode stream with EventTime exts. Each row records what Python
  read back in a canonical text form, so `test-conformance.R` compares
  zumsgpack with another implementation without running it. Python's
  writer is in zumsgpack's §8 form for all but eleven objects, and each
  of the eleven has a stated cause (float 32 rows, a whole float, three
  maps with unsorted keys, three timestamps with more nanoseconds than a
  double holds); the test pins exactly that set.
- **The oracle is a script, not `reticulate`.** The canonical form
  (`tools/canon.py`, `helper-canon.R`) lets `tools/oracle.py` compare
  346 objects (suite, Python's, and zumsgpack's encoding of every §7.1
  row) with no R-Python bridge, so the package gains no `Suggests`.
- **The oracle found one real difference, and a rule names it.** Python's
  `ExtType` refuses the reserved types −128 to −2 on unpack ("code must
  be 0~127"); zumsgpack reads them, as §18 Q2 decided. The rule
  `python-refuses-reserved-ext` attributes exactly one difference, the
  baseline says 1, and the runner refuses a corrupted row, a raised
  baseline and a lowered one before the real run.
- **Data frames reuse the array staging.** The per-element staging was
  factored out of `build_array()`, so a column is staged and simplified
  exactly as an array is. Detection is a pre-scan that builds nothing but
  the column names (found by CHARSXP pointer in an open-addressing
  table), and `max_cells` is checked between the scan and the first
  column: 4,000 rows sharing no keys (16 million cells from 36 kB) are
  refused at offset 0. Encoding sorts the column names once and writes
  every row with them. zucbor's Stage 14 is the same feature and is not
  started either; these choices go to it (principle 8).
- **`msgpack_annotate()`** walks iteratively with a stack of owed
  elements and writes every byte once: tested over every suite encoding
  and every Python object, the Fluentd stream included.

---

## Stage 7 — Hardening: fuzz, mutation, sanitizers, benchmarks · M

**Issue.** [#26](https://github.com/pedrobtz/zumsgpack/issues/26), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete, apart from the cumulative fuzzing hours, which the
nightly job accrues on the cached corpus (30 minutes a night).

**Do**

- **libFuzzer** over the standalone check phase: `fuzz/fuzz_check.c` with
  `zucbor`'s invariants (§4): relaxing an option never rejects what the
  stricter one accepted; a passing object passes as a prefix consuming
  every byte; a prefix consuming n bytes passes as one object over those
  n; every proper prefix of an object is truncation; a pass reports no
  container count larger than the input. Seeds from every fixture and the
  hostile list.
- `fuzz/fuzz_canary.c` must crash through the same code path before any
  real target runs; `tools/run-fuzz` exits non-zero if it does not, and
  captures the fuzzer's own exit status, not a pipe's.
- `hardening.yaml`: two minutes per target on pull requests, thirty
  minutes nightly on a cached corpus.
- **`tools/run-mutation-check`**: disables each `/* GUARD */` in turn in a
  throwaway copy and requires its hostile input's answer to change. It
  refuses to continue when a mutant equals the original. A guard whose
  removal makes the probe abort counts as load-bearing.
- **`tools/run-lint`**: `-Wall -Wextra -Wpedantic -Wshadow -Werror` under
  `-std=gnu17` (§14) over every project source, the standalone build
  included; R's headers as `-isystem`; `init.c` alone with
  `-Wno-cast-function-type`. Seen to fail on a planted warning.
- `tools/check-no-network`: no test opens a connection to the network.
- The R-bound phases (build, encode, annotate) are exercised under the
  sanitizers through `tools/sanitizer-exercise.R` and the property tests,
  as in `zucbor`; design §15 says so if it does not already.
- **`tools/run-benchmarks`** (§16) against `RcppMsgPack` and `zucbor` on
  the same values, not in CI. Record the numbers in design §16.
- `.covrignore` excludes `fuzz/` and the standalone stubs.
- Heavy tests call `skip_heavy()` (`ZUMSGPACK_SKIP_HEAVY`), which the
  gctorture job sets; gctorture runs at the quick step on pull requests
  and at step 100 after merge.

**Exit**

- Every guard is shown load-bearing by the mutation check.
- Zero warnings from project sources under the lint gate.
- The fuzz gate has been seen to fail on its canary, and the nightly job
  is accruing hours with no finding.
- Benchmarks meet §16 (within 1.5× of `zucbor`; faster than `RcppMsgPack`
  on arrays of numbers), or each gap is written into §16 with its
  measured reason.

**What actually happened**

- **The fuzz target asserts invariants, not just survival.** Beyond
  zucbor's (relaxing an option never rejects more, a prefix consumes
  every byte, a prefix of n bytes passes as one object), it holds that
  one object is a sequence and a stream of one, that a stream stops on
  an object boundary that passes as a sequence, and that every proper
  prefix of an accepted object is truncation. Apple's clang has no
  libFuzzer, so locally `tools/run-fuzz --replay` builds the target with
  ASan and UBSan and a driver that mutates each seed: 1,008,513 inputs,
  clean, with every invariant holding. The canary crashed on the first
  valid seed, as it must.
- **Every guard is load-bearing, and two say more than that.** Removing
  `depth` crashes the probe: the container stack is sized from
  `max_depth`, so the limit is what keeps it in bounds. Removing
  `length-headers` lets UTF-8 validation run past the payload into the
  rest of the buffer. Removing `container-count` only moves the
  truncation from offset 0 to 5: here that guard is early refusal, not a
  memory guard, since nothing is sized from a count until the check has
  passed. The script refuses a mutant equal to its original and requires
  every marker to have a case and every case a marker.
- **The first benchmark measured the wrong build.** `R CMD INSTALL .`
  reused the `-O0` objects `devtools::load_all()` had left in `src/`, so
  zumsgpack looked 3.4× slower than RcppMsgPack on 10^6 doubles. A
  profile showed `zuf_load_be32()` as a function of its own, which an
  `-O2` build inlines. `tools/run-benchmarks` installs with `--preclean`.
- **Two paths for arrays of numbers were kept anyway,** because the
  clean build still showed where the time went: the walk skips a run of
  fixed-size scalars by the head table, counted in blocks of 65,536
  through the one guarded counter (so the limit's offset stays exact and
  interrupts still fire), and the build writes an all-number array
  straight into its vector without staging buffers, which cut decoding's
  allocation for 10^6 doubles from 24 MB to 7.7 MB. A property test over
  random arrays of every numeric head holds it to the lattice.
- **The targets are met** (§16): within 1.09× of zucbor everywhere, and
  0.69× of RcppMsgPack's time on 10^6 doubles. The two rows that are not
  wins, a 1 KiB message (R-level argument checks) and large strings
  (parity), carry their reasons in §16.
- `tools/run-lint` is clean with clang locally and runs with gcc and
  clang in CI; it was seen to fail on its planted warning. 
  `tools/check-no-network` was seen to catch a planted `url()`.

---

## Stage 8 — Documentation and release preparation · S

**Issue.** [#27](https://github.com/pedrobtz/zumsgpack/issues/27), sub-issue of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**Status:** complete up to submission. Re-planned 2026-12-26: the
providers are on CRAN (zubin 0.1.0 since 2026-11-11, zufast 0.1.1), so
removing `Remotes:` moved to Stage 9, and criteria 1 and 10 to Stage 12.
The human steps below are no longer a stage: submission is deferred, and
`pkg-submit` does them when it is decided (heading renamed from
"Documentation and release 0.1.0" the same day).

**Do**

- roxygen for every export, with runnable examples; the §6.1, §7.1 and
  §7.2 tables in the help pages; §8's rules stated as zumsgpack's own,
  not the format's.
- A vignette shipped in the tarball: *Decoding untrusted MessagePack*
  (limits, duplicate keys, validation, streams with `each =`). A
  pkgdown-only examples article: the nanosecond timestamp handler (§18
  Q1), a user `ext` type with an `as_msgpack()` method, a Fluentd forward
  stream, switching between `zucbor` and zumsgpack by prefix.
- README: what zumsgpack is, the one-screen mapping, how it differs from
  `RcppMsgPack`, and plainly what it is not (no diagnostic notation, no
  schema, no compatibility `raw` mode).
- `_pkgdown.yml` reference index grouped as §5 groups the API.
- `cran-comments.md`; `inst/WORDLIST`;
  `R CMD check --as-cran --run-donttest` on every CI row.
- **Remove `Remotes:`** and install `zufast` and `zubin` from their CRAN
  tarballs before the final check (§14, R10.3, acceptance criterion 10).
  If either is not on CRAN, the release waits here; nothing else does.
- **The acceptance table.** Verify each §20 criterion explicitly, in a
  table in this file naming the test file, tool or CI job behind it.
  Writing it out is the check: `zuxml` and `zucbor` each found criteria
  backed only by gates nothing else mentioned, or by review rather than
  by a tool, and said so instead of claiming them.

**The human steps.** `main` carries `0.0.0.9000`. At submission, set
`Version: 0.1.0` and the `NEWS.md` heading to `# zumsgpack 0.1.0` in one
commit, check once more, tag `v0.1.0` on `main`, submit
(`devtools::submit_cran()`), and respond to the reviewers. After
acceptance, bump `main` to `0.1.0.9000`, so pkgdown builds the dev site
into `/dev/` and the released docs stay at the root.

**Exit**

- Zero NOTEs beyond "New submission".
- Every §20 criterion has a row in the acceptance table.
- Both cross-platform fixtures still match their Stage 3 and 4 bytes.

**Acceptance criteria (design §20), each with what verifies it** (2026-10-09):

| # | Criterion | Verified by |
|---|---|---|
| 1 | Builds everywhere with `zubin` and `zufast` from CRAN and nothing else at run time | The full `R-CMD-check` profile (macOS, Windows release and R-devel, Ubuntu release and oldrel-1, R-devel ubuntu-gcc16, ubuntu-clang and clang23 containers), where every leg installs zubin 0.1.0 and zufast 0.1.1 from CRAN (no `Remotes:`, no `Additional_repositories`). Nothing is needed at run time (`LinkingTo` only, no `Imports`) |
| 2 | No R object is allocated before the check phase has passed | Structural: `src/zmp_walk.c` compiles with no R headers (`tools/build-standalone`, the `gates` workflow's standalone build, the fuzz build), so it cannot allocate one. Behavioural: `test-limits.R`, a 4 GiB `str` head, 2^32 − 1-element array and map heads, and a `max_items` flood, all refused |
| 3 | Every oversized, deep, truncated or malformed input fails through a classed `zumsgpack_error`; the fuzz gate has been seen to fail on its canary | `test-validate.R` (every proper prefix of every suite encoding, every invalid UTF-8 class, every timestamp fault), `test-limits.R`, `test-head.R` (all 256 lone bytes); `tools/run-fuzz`, whose canary must crash first, weekly on a cached corpus, plus a local ASan/UBSan replay of 1,008,513 inputs; `tools/run-standalone`; `tools/run-mutation-check` |
| 4 | Duplicate keys are rejected by value by default | `test-duplicate-keys.R`, every comparison class including a positive value in a signed form and `float 32` against `float 64`; the `duplicate-keys` mutation case |
| 5 | Encoding is deterministic by §8, byte-identical across platforms | `test-encode.R` (1,094 bytes) and `test-handlers.R` (232 bytes): checked-in encodings compared on every CI platform; `test-roundtrip.R`, 300 generated values each encoded twice; the NaN and nanosecond rules written into §8 |
| 6 | Every case of the two interop corpora passes in both directions | `test-decode.R` and `test-timestamp.R` (every suite encoding), `test-roundtrip.R` (every suite case re-encodes to one of its encodings); `test-conformance.R` (all 91 Python objects decode to Python's own reading); the `conformance` job, where Python reads zumsgpack's encoding of every §7.1 row, with one rule-attributed difference (Python refuses the reserved ext types) |
| 7 | Every documented mapping row has a test, and the three copies of each table agree | `test-decode.R` (§6.1), `test-encode.R` and `test-timestamp.R` (§7.1), `test-dataframe.R` (§6.4), `test-roundtrip.R` (§7.2) against `?msgpack_decode`, `?msgpack_encode` and design §6–§7. Agreement of the three copies is checked by review, not by a tool |
| 8 | The round-trip properties hold across the corpus | `test-roundtrip.R`; `test-conformance.R`, where every Python object that is not a fixed point has a stated cause and the test pins exactly that set |
| 9 | `R CMD check --as-cran` clean everywhere; `R_init_zumsgpack` is the only export; no stdio or exit symbols | The CI matrix; `tools/check-symbols` in the `gates` workflow, seen to fail on a planted `fprintf(stderr, …)` and a planted export |
| 10 | The consumer fixture builds against the providers' CRAN tarballs | zumsgpack has no C API and no downstream consumer, so the consumer of the providers' headers is its own build. Checked 2026-12-26: `zubin_0.1.0.tar.gz` and `zufast_0.1.1.tar.gz` downloaded from CRAN, installed from source into an empty library, and `R CMD check --as-cran` run against that library; the CI legs of row 1 build against the same releases |

Writing it out found two criteria (1 and 10) that could not be met until the
providers were released (met in Stage 12), one (7) that nothing checks mechanically, and one
(3) met for fuzzing only as far as the nightly job has run. Each is
stated as such rather than claimed.

**What actually happened**

- One vignette ships, *Decoding untrusted MessagePack* (check before
  build, the limits, duplicate keys, streams, annotation); two articles
  are pkgdown-only: getting started, and examples (a nanosecond `"-1"`
  handler, UUIDs as a type of one's own, a Fluentd forward stream, a table,
  and zucbor beside zumsgpack when it is installed).
- `?msgpack_encode` gained the timestamp, `Date` and data-frame rows and
  the full list of documented losses, which Stages 4 and 6 had left in
  the design only.
- `R CMD check --as-cran --run-donttest` is 0/0/0 locally at
  `0.0.0.9000`. `inst/WORDLIST` holds 26 words the spell check flags, all
  names of formats, packages and tools.
- `cran-comments.md` is written for the day the providers are on CRAN; its
  dependency paragraph says this package was checked against their CRAN
  releases, which must be true before it is sent.

**Before submission, in order:** release `zufast`, then `zubin`; remove
`Remotes:` and restore `LinkingTo: zubin (>= 0.1.0)`; drop rchk's
`github-packages`; rebuild against both CRAN tarballs (criteria 1 and 10)
and update their rows; then the human steps above.

---

## Stage 9 — CI on r-actions · M

**Issue.** [#28](https://github.com/pedrobtz/zumsgpack/issues/28), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**CI.** `quick`. The stage changes CI configuration and where the two
providers are installed from; nothing it adds is code a later stage
builds on, and Stage 11 runs the full set on the result.

**Goal.** Every check runs through the portfolio's r-actions callers, the
providers come from CRAN, and the checks r-actions has no workflow for
still run, in one gated workflow of the package's own.

**Work.**

- **Drop `Remotes:`** and restore `LinkingTo: zubin (>= 0.1.0)`: zubin
  0.1.0 reached CRAN on 2026-11-11 and zufast 0.1.1 is there too, so no
  `Additional_repositories` is needed. rchk loses its `github-packages`
  input. This is the Stage 8 blocker, done here rather than in Stage 12
  because the new callers install the providers from CRAN.
- Callers copied from r-actions' `examples/`, pinned to `@v1` (coverage,
  which holds a write token, to the v1.57.0 commit): `R-CMD-check`
  (with the Windows R-devel row), `native-checks` (sanitizers with
  `tools/sanitizer-exercise.R` in the ASan containers, valgrind, LTO,
  rchk blocking, analyzers, cran-special), `coverage` (`native: true`),
  `pkgdown`, `gctorture` (step 100 daily while the roadmap is open,
  `ZUMSGPACK_SKIP_HEAVY` kept, the quick step left at r-actions'
  default), `fuzz` (r-actions' `fuzz.yml` over `fuzz/fuzz_check.c`, its
  invariants the oracle), `alloc-failure` (a `tools/alloc-exercise.R`
  driver over decode, validate and encode) and `mutation` (Mull over the
  R-free check phase, killed by a C driver that runs the seeds).
- `hardening.yaml` and the old `gates.yaml` are replaced by one
  `gates.yaml` of the package's own, gated through r-actions'
  `changes.yml` (shared `ci.md`): the symbol check, the standalone
  sanitized build, the Python conformance run, the gcc and clang lint,
  the guard mutation check, the no-network check and the fuzz canary.
  Each is a check r-actions has no workflow for.
- Weekly schedules in zumsgpack's slot, Saturday 07:00 to 08:00 UTC,
  free in the portfolio on 2026-12-26.
- The `full-ci`, `ci:minimal` and `ci:docs` labels; `CLAUDE.md` from
  `templates/package-CLAUDE.md`, with the shared-rules marker.

**Tests.**

- Providers from CRAN: the R CMD check legs install zubin and zufast
  with no `Remotes:`, in `R-CMD-check.yaml`.
- Fuzz harness: `fuzz/fuzz_check.c`'s invariants (relaxing an option
  never rejects more, prefix and sequence agreement, every proper prefix
  is truncation), and the canary `fuzz/fuzz_canary.c` crashing first, in
  `gates.yaml`.
- alloc-failure: a failed allocation ends in R's or zumsgpack's
  allocation error, never a crash; `min-target-hits` set once the count
  is seen, in `alloc-failure.yaml`.
- Mutation: Mull's mutants of `zmp_walk.c`, `zmp_head.c` and
  `zmp_status.c`, killed when a seed's status or an invariant changes,
  in `mutation.yaml`.

**Exit criteria.**

- Every check on the pull request passes on the quick profile, each in
  under five minutes.
- No workflow outside r-actions' callers does what an r-actions workflow
  does, and every job of `gates.yaml` that runs on pull requests is gated.
- `DESCRIPTION` has no `Remotes:`.

**Design.** [§14](design-msgpack.md) (dependencies, symbols) and §15 (testing),
which this stage runs on new callers without changing.

**What actually happened** (2026-12-26)

- **The seeds have a Python twin.** r-actions' fuzz and mutation runners
  have no R (the Ubuntu 24.04 image lists none, and `fuzz.yml` installs it
  only for `embed-r`). `embed-r` would have linked libR into the target
  and turned LeakSanitizer off for R's heap, so `tools/fuzz-seeds.py`
  (standard library only) writes the seeds instead, through `fuzz.yml`'s
  `pre-build`, and is now the generator for `tools/run-fuzz`,
  `tools/run-standalone` and the mutation driver too. `tools/fuzz-seeds.R`
  stays, because `tools/sanitizer-exercise.R` runs in the ASan containers
  with base R and no Python. So that the two cannot drift,
  `tools/check-seeds` (in `gates.yaml`) requires them to write the same
  2,013 files, byte for byte, and was seen to fail on a planted
  difference.
- **The mutation driver is `fuzz/mutation_check.c`**, built by
  `tools/ci/mutation-build.sh` with zufast's headers from its 0.1.1
  release commit, since the runner has no R. It asserts answers, not
  survival: every suite encoding in every mode and twice back to back,
  every proper prefix truncated at an offset inside it, Python's objects,
  38 hostile, guard and boundary cases with their exact status and
  offset, the generated hostile inputs, and the status list. Five planted
  mutants (a depth and an item limit moved by one, a status dropped, a
  head-table row swapped, a timestamp's nanoseconds off by one) each
  failed it. It sits in `fuzz/` so `tools/run-lint` covers it.
- **`gates.yaml` has two jobs**, one with the installed package (symbols,
  conformance, no network, seed agreement) and one over the R-free C
  (standalone, lint with gcc and clang, guards, the canary through
  `tools/run-fuzz --canary-only`). The canary stays here because
  `fuzz.yml` has no input for a target that must crash.
- **Measured once on the pull request** (#34), with alloc-failure and
  mutation run on it for that push only: alloc-failure swept all 568
  positions above the floor, every failure handled, 16 reaching
  zumsgpack's or R's block allocation, so `min-target-hits` is 12; it
  also found that `rawConnection()` fails with "allocation of raw
  connection failed", which `expect-pattern` now accepts. Mull killed 123
  of 183 mutants (67%); the 60 survivors, all in `zmp_walk.c`, are for
  Stage 10 to read. The quick fuzz run reached 99.2% of `zmp_walk.c`'s
  lines and 95.6% of its branch outcomes; `zmp_status.c` is not called
  by the harness. `reach-floor` stays 0 for Stage 10 to set.

---

## Stage 10 — Assurance · S

**Issue.** [#29](https://github.com/pedrobtz/zumsgpack/issues/29), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**CI.** `quick`, unless a gap's fix adds a check that needs the full set.

**Goal.** `.agents/assurance.md` (written by `pkg-assurance` after Stage 9)
meets the shared `assurance.md` rules for the package's kinds, and every
gap it names is closed or deferred with a reason.

**Work.**

- The `gap #<issue>` rows of `.agents/assurance.md`, each closed with its
  oracle, or moved under "Deferred past 0.1.0" with a reason.
- Read the first mutation survivors, the fuzz-reach table and the native
  coverage gap lists; file the ones that are missing oracles.
- Set fuzz's `reach-floor` a little under the reach seen.

**Tests.** One row per gap closed, with the oracle the gap's issue names.

**Exit criteria.**

- `assurance.yml` green.
- Every remaining `gap #<issue>` closed or deferred with a reason.

**Design.** §15.

**What actually happened** (2026-12-26)

- **#35 was a bug, fixed in the check.** `msgpack_read_seq(each =)` held
  only the pending tail of a read to `max_size`, so an object that
  arrived whole in one read reached `each` at any size. The stream mode
  now walks at most `max_size` bytes of each object
  (`zmp_check_opts.max_size`, guard `size-per-object`), so an object
  longer than that is `ZMP_ERR_SIZE_LIMIT` at its offset however the
  stream was cut, and the R tail check, unreachable now, is gone
  (design §12). zucbor's `zu_read_each()` caps its buffer the same way.
  The tests were red on main first, and red again with the guard
  disabled. `probe --size` and `tools/run-mutation-check` carry the new
  guard.
- **#46 was found on the way and is not fixed here.** Objects before a
  malformed one in the same read never reach `each`; those of earlier
  reads do. What a stream delivers before an error is a decision (zucbor
  delivers them, its #102), so it waits for its own change.
- **#47 was fixed here.** `devtools::test(shuffle = TRUE)` failed on main:
  five test files defined helpers at their top level, which the shuffle
  reorders. They moved to `tests/testthat/helper-local.R`; three shuffled
  runs passed.
- **Mutation (#37): 60 survivors to 29, every one equivalent.** Mull,
  dispatched on this branch before and after, killed 123 of 183 mutants
  (67%, run 51987355947) and then 160 of 189 (84%, run 51991040637).
  `fuzz/mutation_check.c` gained the answers that kill 32 of the 60:
  duplicate keys of every kind and out of order, around the 16-key sort
  threshold and across merge passes, truncation inside each head, item
  limits inside scalar runs and their blocks, the stream's per-object
  resets and size cap, and the plan's counts. Each survivor was first
  applied by hand to the driver, which predicted the run exactly. The
  six new mutants come from the #35 guard; five die, and the sixth is
  the last row below.
- **Reach (#36).** `reach-sources` counts the check phase (`zmp_walk.c`,
  `zmp_head.c`, `zmp_status.c`), not the harness's arena. The quick run
  reaches 99.2% of its 378 lines; the rest are line 109, the standalone
  build's no-op interrupt check, and lines 276-277, a `default:` no head
  kind reaches. `reach-floor: 97` sits under that and under the 98.7% to
  99.2% of three fresh 30-second runs. A floor of 99.9 was seen to fail
  (run 51991050559, on a branch since deleted). `fuzz/fuzz_check.c` also
  requires every fault's status to be a listed one, and checks the
  per-object cap against the uncapped stream.
- **The straddles (#40, #41, #42)** went into `test-limits.R` and
  `test-timestamp.R`, each seen to fail on a planted break:
  `ZMP_MAX_DEPTH_CAP` at 1000, `budget = max_items + items`, and the
  encoder's bound at the largest double below 2^63.
- **#38, #39, #43 and #44 are deferred**, in the table at the end.

The 29 surviving mutants, all in `zmp_walk.c`: 28 that change nothing
the driver can see, and why, and one, after the table, that is not
equivalent:

<!-- markdownlint-disable MD013 -->
| Line:column | Mutant | Why it is equivalent |
| --- | --- | --- |
| 108:16, 108:38, 108:50 | `/` to `*`, `!=` to `==` | When the interrupt check runs. It is a no-op in the standalone build Mull runs; `test-interrupt.R` shows an interrupt still unwinds in R |
| 122:19 | `<` to `<=` | The shorter of two equal lengths is either |
| 132:24, 138:32, 145:32 | `<` to `<=` | The kinds, signs or ext types differ on that line, so `<=` is `<` |
| 132:24, 138:32, 145:32 | `<` to `>=` | Reverses one tier of the key order, which is still a total order: equal keys still sort side by side |
| 158:11 | `<=` to `<`, `<=` to `>` | Which of two correct sorts takes a map; only the cost changes |
| 170:11 | `>` to `>=` | The sort buffer is regrown at equal capacity; cost only |
| 171:25 | `<` to `<=` | At `n == 2 * sort_cap` both arms are equal |
| 175:34, 176:32, 177:37, 178:40 | `<` to `<=` | The extra pass or block copies nothing, or both arms are equal |
| 205:40 | `>` to `>=` | Two keys never share an offset |
| 205:78 | `-` to `+` | The other arm is unreachable: keys are pushed in input order and both sorts are stable, so `k[i]` is always the later |
| 255:51 | `==` to `!=` | Flips true and false together, so which booleans are equal is unchanged |
| 352:38 | `<` to `<=` | At `remaining == 65,536` both arms are equal |
| 357:18 | `<` to `>=` | Turns the scalar fast path off; the general loop makes the same checks |
| 357:32 | `<` to `>=` | The same |
| 359:26 | `>` to `>=` | `float 64` leaves the fast path for the general loop |
| 359:51 | `<` to `<=` | A scalar that ends the input leaves the fast path for the general loop |
| 369:15 | `<` to `<=` | One block per call to the fast path; the general loop goes on from there |
| 503:40 | `>` to `>=` | At `len - start == max_size` the cap is the input's end either way |
<!-- markdownlint-enable MD013 -->

357:32, `<` to `<=`, left the table on 2026-12-27 (#78). It reads one
byte past the input, which the replays hid in their buffers' slack: the
standalone probe and the replay driver now hand each input over in a
`malloc()` of exactly its size, and the seeds `93 cc 01 02` and
`92 cd 00 01 02` end a scalar run at the input's last byte. With the
mutant, `tools/run-standalone` and `tools/run-fuzz --replay` both fail
on an ASan heap-buffer-overflow in `scalar_run()`. Mull still reports it
surviving: `fuzz/mutation_check.c` pads its copies with `0xc1`, and runs
no sanitizer.

---

## Stage 11 — Full CI · S

**Issue.** [#30](https://github.com/pedrobtz/zumsgpack/issues/30), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**CI.** `full`, always (CI policy).

**Goal.** The full r-actions profile and gctorture at step 100 are green
on the code as Stages 9 and 10 left it.

**Work.**

- Dispatch the full set on `main`: valgrind, ASan, every platform leg,
  Windows R-devel, `nosuggests`, `nold`, cran-special; and gctorture at
  step 100. Fix what they find, with any open `gctorture` issue.

**Tests.** A failing test first for every defect the full set finds.

**Exit criteria.**

- A full-profile run green on the pull request, a dispatched one green on
  the merge commit, and a dispatched step-100 gctorture run green on the
  pull request's last commit.

**What actually happened**

- The full set, dispatched on `main` at 893b66d (Stage 10's merge) on
  2026-12-26, found nothing (run ids below). No `gctorture` or `fuzz`
  issue was open, and #30 had no comments, so the stage's pull request
  carries only this update; its code is 893b66d's.

  | Workflow | Run |
  | --- | --- |
  | R-CMD-check, full profile with Windows R-devel | [51993955364][r51993955364] |
  | native-checks: ASan, valgrind, cran-special | [51993959662][r51993959662] |
  | gctorture at step 100 | [51993963811][r51993963811] |
  | fuzz, the 30-minute campaign | [51993967984][r51993967984] |
  | alloc-failure | [51993971705][r51993971705] |
  | gates | [51993976505][r51993976505] |

[r51993955364]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993955364
[r51993959662]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993959662
[r51993963811]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993963811
[r51993967984]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993967984
[r51993971705]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993971705
[r51993976505]: https://github.com/pedrobtz/zumsgpack/actions/runs/51993976505

**Design.** —

---

## Stage 12 — v0.1.0 readiness · S

**Issue.** [#31](https://github.com/pedrobtz/zumsgpack/issues/31), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**CI.** `full`, always (CI policy).

**Goal.** The package is 0.1.0 and could be submitted.

**Work.**

- `Version: 0.1.0` and the `# zumsgpack 0.1.0` heading in `NEWS.md`.
- `cran-comments.md` listing the r-actions CI legs as test environments,
  and its dependency paragraph true: the providers checked from CRAN.
- Acceptance criteria 1 and 10 (Stage 8's table) verified against the
  providers' CRAN tarballs and their rows updated.
- `urlchecker::url_check()` and `spelling::spell_check_package()` clean.

**Tests.** Acceptance criteria 1 and 10: R CMD check with zubin and zufast
from CRAN on every leg, which is the oracle the table names.

**Exit criteria.**

- A full-profile run green on the merge commit, and a dispatched step-100
  gctorture run green on the pull request's last commit.
- Zero NOTEs beyond "New submission".

**Design.** §20 (acceptance criteria).

---

## Stage 13 — Review · M

**Issue.** [#32](https://github.com/pedrobtz/zumsgpack/issues/32), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zumsgpack/issues/11).

**CI.** `full`, always (CI policy).

**Goal.** The release candidate reviewed twice: `pkg-critical-review`,
then `pkg-cran-review`, and `pkg-docs`' fresh-reader check of the
README.

**Work.**

- `pkg-critical-review`: its blocking and required findings become
  sub-issues of the Review issue, fixed together in one pull request.
- `pkg-docs`: the README read by a fresh reader, fixed where it fails.
- `pkg-cran-review`, after those fixes, every FAIL and WARN resolved.

**Tests.** One row per finding fixed, the failing test first.

**Exit criteria.**

- Every blocking and required review issue closed, the `pkg-cran-review`
  table clean, `NEWS.md` reflecting any user-visible fix, and a
  full-profile run green on `main`, whose head becomes the release commit.
  The review skills close the Review issue; no pull request does.

**Design.** —

**What actually happened**

- **The critical review** of 33552ec ran its four passes; the behaviour
  pass was three `pkg-bug-hunt` hunters on Fable, one after another,
  stopped when the third added no new root cause. Its report is
  `.agents/reviews/2026-12-27-bug-hunt.md` (#98). Every trigger was re-run
  on a fresh install before filing: 47 issues, #51 to #97, 9 blocking,
  22 required, 14 suggestions and 2 questions. The blocking and required
  ones, with #46, became the 32 sub-issues of #32.
- **The encoder was the soft side.** Data frame columns, factor NA
  levels, untranslatable strings, fractional Dates and `msgpack_bigint`
  lost through `as.list()` all wrote wrong bytes with no error; five
  findings were family 3 (a guard at one site, missing at its siblings).
- **#46 took zucbor #102's approach**: the stream build runs under
  `R_tryCatchError()`, so the objects before a fault reach `each` and the
  fault carries its stream offset (#51).
- **The fixes went in one pull request (#100)**, built by four units in
  parallel (decode and readers; encoder; R layer and classes; tests and
  CI), each test seen red first. The decisions, each dated in
  `design.md`: wait on a non-blocking connection rather than refuse it
  (#63); a misspelt reader option is `zumsgpack_invalid_argument` (#70);
  latin1 through the package's own CP1252 table (#55); exact
  `msgpack_bigint` comparison (#67); fault wording by direction (#71).
- **Two suspected defects were not**: a factor with double storage cannot
  be built at R level (`structure()` coerces it to integer, `class<-`
  refuses it), and `msgpack_ext()` takes an `integer64` type through
  `as.integer()`, which bit64 dispatches to its value.
- **Found while fixing**: a blocking socket's own timeout reads as the end
  of the input (#99, base R's; documented and deferred), and one
  `msgpack_ext` given as `msgpack_map()`'s keys was taken apart into two
  keys (#95, fixed).
- **`pkg-docs`** (#101): `README.Rmd` with the r-universe install line,
  Get started moved to the shipped, evaluated `vignettes/zumsgpack.Rmd`,
  the usage article reshaped into "How MessagePack maps to R", and the
  scope moved to `?zumsgpack`. Both fresh readers answered from the pages
  alone after the fixes their answers asked for.
- **`pkg-cran-review`** found the Title and Description quoting a format
  (`'MessagePack'`) and an R class (`'POSIXct'`), the specification linked
  without its author and year, `cran-comments.md` missing the noSuggests
  and noLD legs, and an example writing to the global environment with
  `<<-`. All fixed in the last pull request.
- **Deviation**: the last pull request closes #32, as the coordinator
  asked, rather than the review skills after the merge. `pkg-cran-review`
  was clean on that pull request's head, and the full set was dispatched
  on its merge commit.
- The findings left past 0.1.0 are in the table below, each with its
  issue.

---

## Deferred past 0.1.0, with the reason

<!-- markdownlint-disable MD013 -->
| Item | Why not now | What would bring it in |
|---|---|---|
| `msgpack_diagnose()` | MessagePack has no standard notation; one would be zumsgpack's invention (§2, D10) | A user who needs to read messages as text, and an agreed notation |
| The pre-2013 `raw` compatibility reading | The current spec requires UTF-8 in `str` (D9) | A protocol that still speaks the old spec |
| A `timestamp = "fields"` argument | The `"-1"` handler covers it (§18 Q1) | Repeated handler recipes in the wild |
| A shared C core with `zucbor` | One format per package; a shared core is a provider with two consumers (§21) | Both packages released and the walks visibly drifting |
| Python `msgpack` deciding which inputs are accepted (#38) | The proper-prefix rule, design §15's hostile list and the fuzz invariants already pin every refusal; a second decoder over the corpus needs its own harness and a rule list for each known difference | A wrongly accepted or refused form found anywhere, or a change to the walk's grammar |
| A coverage-guided fuzz target for the build phase (#39) | The build sees only input the check accepted, and `embed-r` would link R into the target and turn LeakSanitizer off for R's heap | A build-phase defect on accepted input, or an r-actions fuzz runner with R that keeps LeakSanitizer |
| The `INT_MAX`-byte `str` straddle on decode (#43) | About 4 GiB at peak, so it needs a scheduled heavy job; the default `max_size` of 64 MiB keeps every call far from it | A heavy-test job in CI |
| The 2^32 - 1 length and count straddles on encode (#44) | Each case is gigabytes of R vector except perhaps an ALTREP sequence, so it also needs the heavy job | The same heavy-test job |
| Timestamp map keys compared by instant (#93) | Stage 1 compares ext keys by type and payload, the one rule every ext type can use; comparing type -1 by instant ties the check phase to the timestamp decoding, and `zucbor`'s tag 1 rule would have to move with it | A protocol that writes one instant in two widths as keys, or `zucbor` changing its rule |
| A linear `data_frame = TRUE` shape scan (#68) | Each level re-reads the arrays inside it; remembering each array's shape costs about 16 bytes a container, and the scan now checks for interrupts and stays within `max_size` and `max_depth` (design §12) | A user decoding deeply nested frames near the size limit |
| Offsets in the size-limit message and in `zumsgpack_handler_error` (#95) | Each names the limit or the handler, which is what a caller acts on; an offset means carrying the stream position down two more paths | A caller who resynchronises a stream after either |
| The duplicate-key offset of the first repeat (#95) | The offset reported is a repeated key of the right map, found in sorted order, not always the first in the input | A caller who edits the input at that offset |
| `msgpack_annotate()`'s memory, about 285 bytes a line (#95) | It is a debugging aid for messages people read, bounded by `max_size` | Annotating inputs of many megabytes |
| Freeing a failed encode's buffers at once (#95) | They are finalized external pointers, freed at the next collection, which is what makes an unwind leak nothing (design §13) | Memory pressure from repeated failing encodes |
| `length()` of a `msgpack_map` as base R's functions expect (#95) | It counts entries, as `print()` does; `rev()`, `lengths()` and `for` over a map, and the flattened printing of map and ext cells in a data frame, are not documented uses | A method set for maps, with the first consumer |
| C clean-ups with no behaviour change (#95) | `zmp_build_ext()`'s unused `at`, the compact row-names branch, duplicate-key details no message shows, implementation-defined narrowing in `zmp_head.h` (two's complement on every supported compiler) and no `R_CheckStack()` (recursion is capped at 1,023 levels): each edit touches PROTECT-sensitive code for nothing a user sees | The next change to those functions |
| Telling a blocking socket's timeout from the end of the input (#99) | R reports both as a read of no bytes with `isIncomplete()` `FALSE`; the readers say so, and a non-blocking connection, `socketConnection()`'s default, is read correctly since #63 | A way in base R to tell the two apart |
| One reader for `msgpack_read()` and `msgpack_read_seq()` (#97) | The `zu_open_input()` call and its two closures are kept twice, each copy tested (the options are checked once, by `zmp_read_options()`); an interrupt between `open()` and `on.exit()` can leak a connection | The next change to either reader |
| `tools/check-no-network` reading URLs, not call names (#96) | A URL in a reader's argument passes it; telling one apart needs a parser, not a grep | A test that reaches the network |
| Four wall-clock assertions (#96) | Each has ten times its CI duration as headroom | One of them failing on a slow runner |
| Floors on gctorture's test count and mutation's mutant count (#89, #96) | r-actions' `gctorture.yml` and `mutation.yml` have no such input; a run with no tests or no mutants only warns | Those inputs in r-actions |
<!-- markdownlint-enable MD013 -->

## Not planned

Value sharing, string tables and compression (not in the format); a
schema language; a canonical form beyond §8 (§2 *Never*).

---

## Risk register

| Risk | Stage | Mitigation |
|---|---|---|
| `zubin` or `zufast` not on CRAN when the package is ready | 0, 8 | `Remotes:` during development; release blocked only at Stage 8 |
| A provider's header changes under the package | all | `LinkingTo` lower bounds; `zumsgpack_info()` reports the versions built against; Stage 8 rebuilds against CRAN tarballs |
| A length header drives an allocation | 1–2 | Check before build; allocation from the plan only; the 4 GiB and 2^32−1-count regressions; mutation check |
| Duplicate keys let two parsers disagree | 1 | Rejected by value; every comparison class, including positive values in signed forms |
| Encoder output the decoder refuses | 3 | Depth charged identically; property test at `d` and `d + 1` |
| Non-determinism across platforms | 3–4 | `memcmp` key order; floats and timestamps written byte by byte; the (seconds, nanoseconds) rule written down; two cross-platform fixtures |
| `float 32` widening in other decoders changes values | 3 | `float 64` by default (D4); `"shortest"` opt-in and documented |
| A handler's or method's error leaks a buffer | 3–4 | Buffers owned by finalized external pointers (§13); ASan over error paths |
| Truncation mistaken for malformation in stream mode | 5 | Every prefix of every fixture, fed in blocks of 1, 2, 3 and 7 bytes; fuzz invariant |
| Data-frame decoding blows up quadratically | 6 | `max_cells` before allocation |
| zumsgpack and `zucbor` drift apart | all | §6.5 as the one list of differences; principle 8; Stages 5 and 6 land ahead of `zucbor` and set its pattern |
| A gate passes vacuously | 0, 6, 7 | Every gate seen to fail on a canary before it is trusted |

---

## After v1

1. The first real consumer (Stage 0's inventory) and whatever it shows
   the API gets wrong. 1.0.0 follows that.
2. The deferred items above, each when its trigger arrives.
