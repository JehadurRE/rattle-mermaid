---
name: rattle-mermaid
description: Render Mermaid diagrams (.mmd) — flowchart, sequence, class, state, ER, pie, gantt, gitGraph, mindmap, timeline — to self-contained SVG with the rattle-mermaid binary (100% Rattle, zero dependencies, no browser/Node). Use when a diagram needs to become an SVG file for docs, READMEs, CI, or embedding.
---

# rattle-mermaid

Convert Mermaid diagram source to a clean, responsive, self-contained SVG
using a single small native binary (rattle-mermaid 0.4.0). No Chromium, no
Node, ~1 ms per render. Non-ASCII labels (e.g. Bangla, accented Latin) are
supported.

## Build (once)

Needs the Rattle compiler. Community rattleup prebuilt (unofficial — verify
SHA256 `fd8940895869c128ae6f43b01366ef292168f139a247633582601b729179fcca`
for `rattle-x86_64-linux.tar.gz`, release rattle-3237c1496; upstream is
anthropics/rattle):

```bash
tar xzf rattle-x86_64-linux.tar.gz
rattle-x86_64-linux/bin/rattle-run --release --build-only -o build/rattle-mermaid src/main.rt
```

## Use

```bash
./build/rattle-mermaid diagram.mmd > diagram.svg
cat diagram.mmd | ./build/rattle-mermaid -o diagram.svg
./build/rattle-mermaid --help
```

Exit code is non-zero with a message on stderr for unreadable input, empty
input, or an unsupported diagram type (e.g. `quadrantChart`).

## Supported

Ten diagram types: `flowchart`/`graph` (TD/TB/BT/LR/RL, shapes, labeled
edges, nested subgraphs, `classDef`/`style`/`:::class`), `sequenceDiagram`
(actors, notes, alt/opt/loop/par, activations, autonumber), `classDiagram`,
`stateDiagram`/`stateDiagram-v2`, `erDiagram`, `pie`, `gantt`, `gitGraph`,
`mindmap`, `timeline`. Output is deterministic (byte-identical for
identical input). See README compatibility matrix for details.

## Limits

Not all of Mermaid: journey/quadrant/requirement/C4/sankey/XY/block and
newer types are rejected with a clear error. No themes. See README
"Honest limits" and the compatibility matrix.
