## Submission

This is the first submission of zumsgpack to CRAN.

## R CMD check results

0 errors | 0 warnings | 1 note

* New submission.

## Test environments

GitHub Actions, `R CMD check --as-cran`:

* macOS, R release
* Windows, R release and R-devel
* Ubuntu, R release and oldrel-1
* R-devel containers: ubuntu-gcc16, ubuntu-clang and clang23
* noSuggests (Suggests not installed) and noLD (no long doubles)

Native-code checks, also on GitHub Actions:

* ASan and UBSan, gcc and clang
* valgrind, rchk, LTO, gcc's `-fanalyzer`
* rcnst, rlibro and vnu
* gctorture at step 100
* libFuzzer over the parser, and allocation-failure injection

## Dependencies

The package uses the header-only C libraries of two packages by the same
maintainer through `LinkingTo` alone: zufast and zubin. Both are on CRAN,
and this package was checked against their CRAN releases (zufast 0.1.1,
zubin 0.1.0).

## Compiled code

No code is vendored. The shared object exports `R_init_zumsgpack` only and
references no console-output or process-exit symbols.

## Method references

The package implements the MessagePack specification, cited in the
Description by its author and year with its URL; it has no DOI.
