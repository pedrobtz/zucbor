# Reference: nearest double of each int64/uint64, per Python's correctly rounded int -> float.
import struct, sys, random
random.seed(1)
vals = [-(2**53+2), -(2**53+4), -(2**53+6), -(2**53+10), -(2**53+1), -(2**53+3), -(2**62+2**10), -(2**63), -(2**63-1),
        2**53+1, 2**53+2, 2**53+3, 2**64-1, 2**63, 2**63+1, 2**64-1025, 2**64-1024, 2**64-2048]
for _ in range(20000):
    e = random.randint(53, 63)
    v = -random.randint(2**53+1, 2**e) if e > 53 else -random.randint(2**53+1, 2**54)
    v = max(v, -(2**63))
    vals.append(v)
for _ in range(20000):
    vals.append(random.randint(2**53+1, 2**64-1))
for v in vals:
    b = (b'\xd3' + struct.pack('>q', v)) if v < 0 else (b'\xcf' + struct.pack('>Q', v))
    print(b.hex(), struct.pack('>d', float(v)).hex(), v)
