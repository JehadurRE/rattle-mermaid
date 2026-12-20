---
name: rattle-mermaid
description: Render Mermaid flowcharts (.mmd) to self-contained SVG with the rattle-mermaid binary (100% Rattle, zero dependencies, no browser/Node). Use when a diagram needs to become an SVG file for docs, READMEs, CI, or embedding.
---

# rattle-mermaid

Convert Mermaid flowchart source to a clean, responsive, self-contained SVG
using a single small native binary (rattle-mermaid 0.2.1). No Chromium, no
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

Exit code is non-zero with a message on stderr for unreadable input, input
with no flowchart nodes, or a non-flowchart diagram type
(`sequenceDiagram`, `classDiagram`, `pie`, … — only `flowchart`/`graph`
are supported).

## Supported

`flowchart`/`graph` with TD/TB/BT/LR/RL; shapes `[]`, `()`, `([])`, `{}`,
`(())`, `>]`, `{{}}`, `[[]]`, `[()]`; edges `-->`, `---`, `-.->`, `==>`,
`--x` (cross), `--o` (circle), `<-->`; labels `-->|x|` and `-- x -->`; chains `A --> B --> C`;
`A & B --> C`; `subgraph id [Title]` … `end`; `%%` comments; `<br>` in
labels. Output is deterministic (byte-identical for identical input).

## Limits

Flowcharts only (other diagram types are rejected), no classDef/style
theming, nested subgraphs draw only the innermost group. Opposite/parallel
edges bow apart, back-edges route around the side. See README
"Honest limits".
