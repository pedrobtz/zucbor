# CLAUDE.md

<!-- markdownlint-disable-next-line MD013 -->
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Shared conventions

<!-- r-skills: shared-rules -->

The portfolio's shared rules (`workflow`, `r-package`, `ci`, `correctness`,
`assurance`) come from the [r-skills](https://github.com/pedrobtz/r-skills)
plugin's `rules/`, loaded at session start because of the marker above.
Never copy them here. Where this file and a shared rule disagree, this file
wins for this package. Cloud sessions do not load the plugin and run
without them.

## What this is

zumsgpack encodes R values as MessagePack and decodes MessagePack into
ordinary R vectors and lists, for input from untrusted network peers. It is
`zucbor`'s design with the format changed: decoding checks the whole input
against depth, size and item limits before any R object is built, and
encoding is deterministic. It has no `Imports`: zubin (the output buffer)
and zufast (UTF-8 validation, byte loads) are `LinkingTo` only. It has no
diagnostic notation, no schema and no compatibility `raw` mode.

[`.agents/design.md`](.agents/design.md) is the specification and
[`.agents/roadmap.md`](.agents/roadmap.md) the order it is built in; both
outrank this file.

## Current state

As of 2026-12-26: the v0.1.0 API is complete (Stages 0 to 8, 2026-10-09),
documented, and `R CMD check --as-cran` clean; CRAN submission is deferred.
Stage 9 moved CI onto r-actions callers and the providers onto CRAN
(zubin 0.1.0, zufast 0.1.1). Stage 10 closed the assurance gaps due for
0.1.0 and deferred the rest. The full CI run (Stage 11) and readiness
(Stage 12, version 0.1.0) are done; the review (Stage 13) is still to come.

## Versions and dependents

The current version's parent issue is
[#11](https://github.com/pedrobtz/zumsgpack/issues/11) for `v0.1.0`.
Sibling packages that depend on this one before CRAN does: none known.

## Commands

The everyday loop is the shared `devtools` one. The `tools/` scripts are the
checks CI runs in `gates.yaml`, each run from the package root:

```sh
tools/run-standalone      # R-free check phase, ASan/UBSan, every seed and mode
tools/run-lint            # strict warnings as errors; CC=gcc or CC=clang
tools/run-mutation-check  # every /* GUARD: name */ is load-bearing
tools/run-fuzz --replay 1000   # Apple clang: replay seeds and mutations
FUZZ_CC=/opt/homebrew/opt/llvm/bin/clang tools/run-fuzz 60  # libFuzzer
tools/check-symbols <zumsgpack.so>  # on an R CMD INSTALL build
tools/check-no-network    # no test opens a connection
tools/check-seeds         # fuzz-seeds.py and fuzz-seeds.R agree
PYTHON=<venv>/bin/python tools/run-conformance  # msgpack==1.1.1, network
Rscript tools/sanitizer-exercise.R  # what the ASan containers run
Rscript tools/alloc-exercise.R      # what alloc-failure.yaml sweeps
tools/run-benchmarks      # against RcppMsgPack and zucbor; not in CI
```

`tools/update-fixtures` regenerates `tests/testthat/fixtures/` from their
pinned sources; `MULL_CC=cc sh tools/ci/mutation-build.sh` builds the
mutation driver without Mull.

## Architecture

- **Check phase, R-free**: `src/zmp_walk.c` (one iterative walk with an
  explicit stack), `src/zmp_head.c` (the 256-entry head table) and
  `src/zmp_status.c`, behind `src/zmp_check.h`. With `-DZMP_STANDALONE` it
  builds with no R headers against `fuzz/arena.c`, which is how the probe,
  the fuzzers and the mutation driver build it.
- **Build phase**: `src/zmp_build.c` allocates from the check's plan (every
  container's count in preorder), never from a length header; `zmp_ext.c`
  for timestamps and handlers, `zmp_annotate.c`, `zmp_validate.c`.
- **Encoder**: `src/zmp_encode.c`, one pass into a zubin buffer owned by a
  finalized external pointer; map keys encoded into sub-buffers and sorted
  by their bytes.
- **Conditions**: statuses are names (`ZMP_ERR_*`); `src/zmp_cond.c` hands
  a fault to R, which maps each name to a `zumsgpack_error` subclass.
- `fuzz/` holds the harnesses (`fuzz_check.c`, `fuzz_canary.c`), the probe,
  the replay driver and `mutation_check.c`; `tools/fuzz-seeds.py` and its
  twin `tools/fuzz-seeds.R` write the seeds.

## Invariants that are easy to break

- **Check before build.** Nothing is allocated from input before
  `zmp_check()` has passed the whole input; a build that reads a count from
  a head instead of the plan reopens the 4 GiB-header attack.
- **The check phase stays R-free.** An R header or API call in
  `zmp_walk.c`, `zmp_head.c` or `zmp_status.c` breaks the standalone build,
  the fuzzers and acceptance criterion 2.
- **The container stack is sized from `max_depth`.** The depth guard is
  what keeps it in bounds: removing it crashes the probe.
- **Every `/* GUARD: name */` has a case in `tools/run-mutation-check`**, and
  every case a guard; the script refuses either mismatch.
- **`R_init_zumsgpack` is the only export**, and no stdio or exit symbol is
  referenced (`tools/check-symbols`). Check an `R CMD INSTALL` build:
  `devtools::load_all()` compiles with `-UNDEBUG`, which keeps `assert()`s.
- **Encoding is deterministic by design §8**: smallest integer forms, one
  canonical NaN, map keys sorted bytewise, the timestamp rounding rule.
  `test-encode.R` and `test-handlers.R` compare checked-in bytes on every
  platform.
- **§6.5 lists every difference from zucbor**, and stays in step with it:
  a change to a shared rule is made in both packages or recorded there.
- **The two seed generators write the same files**; change both, or
  `tools/check-seeds` fails.

## Testing

- **Fixtures, never by hand**: `kawanet/msgpack-test-suite` and objects
  written by Python's `msgpack` 1.1.1, at pinned revisions with a manifest
  (`tests/testthat/fixtures/`). Python's msgpack is the oracle in
  `tools/run-conformance`; the suite compares against its recorded
  decodings without running Python.
- `helper-canon.R`: the canonical text form both sides print, shared with
  `tools/conformance.R`. `helper-expect.R`: bytes from hex (`hex_raw()`),
  a fault's class and fields (`fault_class()`, `fault_of()`),
  `expect_msgpack()` against checked-in bytes, the suite's rows (`suite()`),
  and `skip_heavy()`. `helper-local.R`: the helpers only one file uses
  (`stream_of()`, `collect()`, `spec_formats()` and others). They live in
  helpers because `shuffle = TRUE` reorders a test file's top-level
  definitions, so no test file defines anything at its top level.
- Heavy tests call `skip_heavy()` (`ZUMSGPACK_SKIP_HEAVY`), which gctorture
  sets. The suite takes about 11 s locally.

## Continuous integration

Callers of r-actions, scheduled in zumsgpack's slot, Saturday 07:00 to
08:00 UTC:

- `R-CMD-check.yaml` (`3 7 * * 6`): `r-cmd-check.yml`, with the Windows
  R-devel row.
- `coverage.yaml` (`8 7 * * 6`): `coverage.yml`, `native: true`, the badge
  on gh-pages.
- `native-checks.yaml` (`13 7 * * 6`): sanitizers, with
  `tools/sanitizer-exercise.R` in the ASan containers; valgrind, LTO, rchk
  (blocking), analyzers and cran-special.
- `fuzz.yaml` (`18 7 * * 6`): `fuzz.yml` over `fuzz/fuzz_check.c`, with
  seeds from `tools/fuzz-seeds.py`.
- `alloc-failure.yaml` (`23 7 * * 6`): `alloc-failure.yml` over
  `tools/alloc-exercise.R`; on a pull request only under `full-ci`.
- `mutation.yaml` (`28 7 * * 6`): Mull over the check phase, killed by
  `fuzz/mutation_check.c`; reported, never gated.
- `gctorture.yaml` (daily, `43 7 * * *`): the wide step on pull requests,
  step 100 on the schedule.
- `assurance.yaml` (`38 7 * * 6`, and every pull request): `assurance.yml`
  holds `.agents/assurance.md` to the shared standard, with
  `ungated-jobs: fail`. Each `gap #<issue>` row there is an open issue
  labelled `assurance`.
- `pkgdown.yaml`: the site, deployed from main.

`gates.yaml` is the package's own, gated through r-actions' `changes.yml`,
for the checks r-actions has no workflow for: the symbol check, the
standalone sanitized build, the Python conformance run, the gcc and clang
lint, the guard mutation check, the no-network check, the seed generators'
agreement and the fuzz canary (`33 7 * * 6`).

Dispatch gctorture at step 100 on the branch
(`gh workflow run gctorture.yaml --ref <branch>`) and merge only on green
before a release and before merging any change to `PROTECT`s, the zubin
buffer's external pointer or its finalizer. Stages 11 to 13 of the roadmap
are `full`.
