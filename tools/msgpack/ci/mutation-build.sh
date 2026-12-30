#!/bin/sh
# Builds fuzz/msgpack/mutation_check.c, the test mutation.yaml's mull-runner runs,
# against the R-free check phase: each source compiled in a command of its
# own with $MULL_CC (Mull re-parses every file from its recorded command
# line), then linked, into fuzz/msgpack/build/. Only zmp_walk.c, zmp_head.c and
# zmp_status.c are mutated (mutation.yaml's include).
#
# The runner has no R, so zufast's headers come from its 0.1.1 release
# commit, the version on CRAN, unless ZUFAST_INCLUDE names a directory.
# Locally, `MULL_CC=cc sh tools/msgpack/ci/mutation-build.sh` builds the same
# program without Mull.
set -eu
out=fuzz/msgpack/build
mkdir -p "$out"
cc=${MULL_CC:?MULL_CC is set by the r-actions mutation workflow}
ZUFAST_REF=aebd0d1cdfa64ce92b2c9164d8f8f8dea77c28c0  # zufast 0.1.1
if [ -z "${ZUFAST_INCLUDE:-}" ]; then
  if [ ! -d "$out/zufast/inst/include" ]; then
    rm -rf "$out/zufast"
    git init --quiet "$out/zufast"
    git -C "$out/zufast" fetch --quiet --depth 1 https://github.com/pedrobtz/zufast.git "$ZUFAST_REF"
    git -C "$out/zufast" checkout --quiet FETCH_HEAD
  fi
  ZUFAST_INCLUDE=$out/zufast/inst/include
fi
flags="-std=gnu17 -DZMP_STANDALONE -Isrc -I$ZUFAST_INCLUDE"
objs=""
for f in src/zmp_walk.c src/zmp_head.c src/zmp_status.c fuzz/msgpack/arena.c fuzz/msgpack/mutation_check.c; do
  o="$out/$(basename "$f" .c).o"
  # shellcheck disable=SC2086
  $cc $flags -c "$f" -o "$o"
  objs="$objs $o"
done
# shellcheck disable=SC2086
$cc $objs -o "$out/mutation_check" -lm
echo "==> built $out/mutation_check"
