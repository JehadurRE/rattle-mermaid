#!/usr/bin/env python3
"""Generate the deterministic 221-node benchmark flowchart.

Structure: a spine of 111 nodes, each of the first 110 also feeding a
side leaf (110 leaves) = 221 nodes, 220 edges. Regenerate with:
    python3 benchmarks/generate_big221.py > benchmarks/big221.mmd
"""
print("flowchart TD")
for i in range(111):
    print(f"    N{i}[Step {i}]")
for i in range(110):
    print(f"    N{i} --> N{i+1}")
    print(f"    N{i} --> L{i}[Leaf {i}]")
