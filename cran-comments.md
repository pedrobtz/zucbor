## R CMD check results

0 errors | 0 warnings | 0 notes

## Submission

This is an update to 0.1.0, published on 2026-10-21. It is a patch release
that fixes decoder correctness bugs found in review: maps whose keys collide
once converted to R values, NaN payloads decoding as `NA_real_`, and error
offsets and delivery when a sequence is read item by item. The full list is
in NEWS.md.

## Test environments

CI runs through the reusable workflows of pedrobtz/r-actions on GitHub
Actions:

* macOS (R release), Windows (R release and R-devel), Ubuntu (R release
  and oldrel-1).
* CRAN-like r-devel containers (r-hub/containers images) matching CRAN's
  r-devel-linux-x86_64-debian-gcc (GCC 16) and -debian-clang (clang 23,
  `-std=gnu23`) flavours.
* Native-code checks on every change: ASan and UBSan (gcc and clang),
  valgrind, gctorture, rchk and LTO; libFuzzer on the input checker.

## Tests

The tests take about 15 seconds under `R CMD check`. One, which reads a
million items from a file to show that memory stays bounded, is skipped on
CRAN.

## Bundled code

The package bundles a subset of TinyCBOR 7.0 (MIT licence, Intel
Corporation) in `src/vendor/tinycbor/`, unmodified and verifiable against the
upstream release; provenance is in `src/vendor/PROVENANCE`, and copyright
holders are listed in `Authors@R` and `inst/COPYRIGHTS`. TinyCBOR's principal
author, Thiago Macieira, is listed in `Authors@R` as an author.

Building from source needs a C compiler; with GCC, version 11 or newer, since
TinyCBOR 7.0 uses a construct older GCC rejects. Every CRAN check flavour
uses a newer compiler.
