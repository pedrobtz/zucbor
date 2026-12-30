#!/usr/bin/env python3
# Writes the check phase's seed inputs into a directory: every encoding in
# the test suite and each of its proper prefixes, every object Python's
# msgpack wrote, and the hostile inputs of design section 15. Python 3's
# standard library only, so it runs where R does not: r-actions' fuzz and
# mutation runners have no R (roadmap Stage 9). It is the generator for
# tools/msgpack/run-fuzz, tools/msgpack/run-standalone, fuzz.yaml and the mutation driver.
#
# tools/msgpack/fuzz-seeds.R is its twin for tools/msgpack/sanitizer-exercise.R, which runs
# in the ASan containers with base R and nothing else; tools/msgpack/check-seeds
# (hardening.yaml) requires the two to write the same files, byte for byte.
#
#   python3 -I tools/msgpack/fuzz-seeds.py <dir>
import csv
import os
import re
import sys

FIXTURES = os.path.join("tests", "testthat", "fixtures", "msgpack")


def seed_hex(h):
    h = re.sub(r"[^0-9a-fA-F]", "", h)
    return bytes.fromhex(h)


def hostile():
    n = 20000
    keys = b"".join(bytes([0xcd, i // 256, i % 256, 0xc0]) for i in range(n))
    out = [seed_hex(h) for h in [
        "dd ff ff ff ff", "df ff ff ff ff", "db ff ff ff ff 61 62", "c6 ff ff ff ff",
        "c9 ff ff ff ff 01", "c1", "91 c1", "c7 05 ff 01 02 03 04 05",
        "d7 ff ee 6b 28 00 00 00 00 00", "c7 0c ff 3b 9a ca 00 00 00 00 00 00 00 00 00",
        "83 01 c0 cc 01 c0 cd 00 01 c0", "82 ca 3f 80 00 00 c0 cb 3f f0 00 00 00 00 00 00 c0",
        "a2 c0 80", "a3 ed a0 80", "a4 f4 90 80 80", "c0 c0", "81 82 01 c0 01 c0 c0",
        # A run of scalars that ends at the input's last byte, inside its
        # array and at its end (#78).
        "93 cc 01 02", "92 cd 00 01 02",
    ]]
    out.append(b"\x91" * 1000000 + b"\xc0")
    out.append(b"\x81" * 2000 + b"\xc0" * 2001)
    out.append(bytes([0xde, n // 256, n % 256]) + keys)
    return out


def rows(path):
    # As read.delim(quote = ""): tab-separated, a header, no quoting, blank
    # lines skipped.
    with open(path, encoding="utf-8", newline="") as fh:
        r = csv.reader(fh, delimiter="\t", quoting=csv.QUOTE_NONE)
        header = next(r)
        col = header.index("hex")
        return [row[col] for row in r if row]


def suite_seeds(path):
    out = []
    for h in rows(path):
        b = seed_hex(h)
        out.extend(b[:n] for n in range(len(b) + 1))
    return out


def python_seeds(path):
    return [seed_hex(h) for h in rows(path)]


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: python3 -I tools/msgpack/fuzz-seeds.py <dir>")
    d = sys.argv[1]
    os.makedirs(d, exist_ok=True)
    seeds = (suite_seeds(os.path.join(FIXTURES, "msgpack-test-suite.tsv"))
             + python_seeds(os.path.join(FIXTURES, "python-msgpack.tsv"))
             + hostile())
    for i, s in enumerate(seeds, 1):
        with open(os.path.join(d, "seed-%05d" % i), "wb") as fh:
            fh.write(s)
    print("==> %d seeds in %s" % (len(seeds), d))


if __name__ == "__main__":
    main()
