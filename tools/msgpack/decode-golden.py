#!/usr/bin/env python3
# Writes Python's msgpack's decoding of the encoder's golden fixtures,
# tests/testthat/fixtures/msgpack/encode-stage3.hex and encode-stage4.hex (#83).
# Those files are zumsgpack's own output, so on their own they are a
# regression oracle only; this records what another implementation reads
# in them, in the canonical text form of tools/msgpack/canon.py, one row for each
# file's whole object and one for each of its top-level entries. The R
# tests compare against it without running Python. Run by
# tools/msgpack/update-fixtures; usage, from the package root:
#
#   python3 -I tools/msgpack/decode-golden.py <fixtures-dir> <output.tsv>
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import msgpack  # noqa: E402
from canon import MapPairs, canon  # noqa: E402

PINNED = (1, 1, 1)
if msgpack.version != PINNED:
    sys.exit("decode-golden: msgpack %s is pinned, %s is installed"
             % (".".join(map(str, PINNED)), ".".join(map(str, msgpack.version))))

FILES = ["encode-stage3.hex", "encode-stage4.hex"]


def ext(code, data):
    # msgpack.ExtType() refuses the negative types (-128 to -2) that
    # encode-stage3.hex holds, though the format allows them; built as the
    # tuple it is, canon() reads its code and data as for any other.
    return tuple.__new__(msgpack.ExtType, (code, data))


def unpack_one(data):
    """The one object in data, as canon.unpack_all() reads it, any ext type."""
    u = msgpack.Unpacker(None, raw=False, strict_map_key=False,
                         object_pairs_hook=MapPairs, timestamp=0, ext_hook=ext,
                         max_buffer_size=max(len(data), 1024))
    u.feed(data)
    got = list(u)
    assert len(got) == 1
    return got[0]


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: python3 -I tools/msgpack/decode-golden.py <fixtures-dir> <output.tsv>")
    src, out = sys.argv[1], sys.argv[2]
    rows = []
    for f in FILES:
        with open(os.path.join(src, f), encoding="ascii") as fh:
            data = bytes.fromhex("".join(fh.read().split()))
        obj = unpack_one(data)
        assert isinstance(obj, MapPairs), f
        rows.append((f, "", canon(obj)))
        for k, v in obj:
            assert isinstance(k, str) and k.isprintable() and "\t" not in k, (f, k)
            rows.append((f, k, canon(v)))
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("file\tkey\tcanon\n")
        for r in rows:
            fh.write("\t".join(r) + "\n")
    print("==> %d rows in %s" % (len(rows), out))


if __name__ == "__main__":
    main()
