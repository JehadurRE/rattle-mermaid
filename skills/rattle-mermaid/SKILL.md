---
name: rattle-mermaid
description: Render Mermaid diagrams (.mmd) — 27 types incl. flowchart, sequence, class, state, ER, pie, gantt, gitGraph, mindmap, timeline, journey, quadrant, xychart, sankey, kanban, block, C4, requirement, packet, architecture, radar, treemap, zenuml, venn, ishikawa, treeView, wardley — to self-contained SVG or native PNG with the rattle-mermaid binary (100% Rattle, zero dependencies, no browser/Node). Use when a diagram needs to become an SVG/PNG file for docs, READMEs, CI, or embedding, or to lint Mermaid in CI.
---

# rattle-mermaid

Convert Mermaid diagram source to a clean, responsive, self-contained SVG
(or PNG, via the built-in pure-Rattle rasterizer — no Chromium) using a
single small native binary (rattle-mermaid 0.7.1, in development; latest release v0.7.0). No Node, ~1 ms per
SVG render. Non-ASCII labels (e.g. Bangla, accented Latin) are supported
in SVG and PNG (embedded glyph outlines; see README honest limits).

## Install / build (once)

```bash
curl -fsSL https://raw.githubusercontent.com/JehadurRE/rattle-mermaid/main/install.sh | sh
# or Docker:
docker run --rm -i ghcr.io/jehadurre/rattle-mermaid < diagram.mmd > diagram.svg
```

From source, needs the Rattle compiler. Community rattleup prebuilt
(unofficial — verify SHA256
`fd8940895869c128ae6f43b01366ef292168f139a247633582601b729179fcca`
for `rattle-x86_64-linux.tar.gz`, release rattle-3237c1496; upstream is
anthropics/rattle):

```bash
tar xzf rattle-x86_64-linux.tar.gz
rattle-x86_64-linux/bin/rattle-run --release --build-only -o build/rattle-mermaid src/main.rt
```

## Use

```bash
rattle-mermaid diagram.mmd > diagram.svg
rattle-mermaid -i diagram.mmd -o diagram.png -s 2     # native PNG
rattle-mermaid -i diagram.mmd -o diagram.svg -t github-dark -b transparent
rattle-mermaid --check diagram.mmd                    # CI lint, line:col errors
rattle-mermaid --markdown README.md --out-dir diagrams/ --format png
rattle-mermaid -i diagram.mmd -o diagram.svg --watch  # live reload
rattle-mermaid --help
```

mmdc-compatible flags: `-i/-o/-t/-b/-w/-H/-s/-c`. Exit code is non-zero
with a message on stderr for unreadable input, empty input, or an
unsupported diagram type.

## Supported

Twenty-seven diagram types (see README compatibility matrix). Output is
deterministic (byte-identical SVG and PNG for identical input). Themes:
default/dark/forest/neutral/github-light/github-dark, plus `%%{init}%%`
themeVariables/curve/look and `-c` config files.

## Limits

Not all of Mermaid: layouts are Sugiyama heuristics, not dagre-exact;
PNG text uses embedded Latin/Bengali glyph outlines with real
Noto Sans Bengali conjunct ligature shaping and a monochrome emoji/symbol set. See README "Honest limits".
