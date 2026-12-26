#!/usr/bin/env python3
"""Writes input events into the pretend device: press.py FILE type code value ..."""
import struct, sys
f = open(sys.argv[1], "ab", buffering=0)
a = [int(x) for x in sys.argv[2:]]
for i in range(0, len(a), 3):
    f.write(struct.pack("qqHHi", 0, 0, a[i], a[i + 1], a[i + 2]))
