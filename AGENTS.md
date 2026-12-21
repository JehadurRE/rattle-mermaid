# AGENTS.md

rattle-mermaid: Mermaid diagrams -> SVG/PNG renderer (27 types: flowchart, sequence, class, state, ER, pie, gantt, gitGraph, mindmap, timeline, journey, quadrantChart, xychart-beta, sankey-beta, kanban, block-beta, C4, requirementDiagram, packet-beta, architecture-beta, radar-beta, treemap-beta, zenuml, venn-beta, ishikawa-beta, treeView-beta, wardley-beta), 100% Rattle, zero deps. mmdc-compatible CLI (-i/-t/-b/-w/-H/-s/-c) plus --format png (native
rasterizer) and --watch, root action.yml composite GitHub Action,
install.sh one-line installer, .github/workflows/docker.yml GHCR publish
on release tags (never tag/release without JR: he runs the --proved
build, visual PNG QA and benchmarks first).

## Rules
- The renderer stays 100% Rattle in `src/main.rt` (Rust dialect,
  `#![dialect(Rust)]`). Shell is allowed only for tests/build glue.
- Deterministic output is a feature: same input must produce byte-identical
  SVG. No HashMap iteration order, no timestamps, no randomness in output.
- After changing rendering, regenerate goldens deliberately:
  for f in tests/*.mmd examples/*.mmd; do ./build/rattle-mermaid "$f" -o "${f%.mmd}.svg"; done
  then review the diff before committing.
- Never claim proved/verified builds unless a proved build actually ran.
  Default/release builds are unproved. Current version: 0.7.1 (in development; latest published release v0.7.0: --proved verified by JR 22 Dec 2026, 25,376 lines, 2.18 MiB binary, 204/204 tests, big221 1.52-1.64 ms median; v0.6.0 --proved verified by JR 21 Dec 2026, 23,098 lines, 2,068,120-byte binary, 167/167 tests, big221 1.77 ms median). A --proved
  build of v0.3.0 was run by JR 20 Dec 2026 (exit 0, zero proof errors,
  19.63 s, 2.56 GiB peak RSS, 994,224-byte binary, main.verdict
  generated, on the 9,097-line 10-diagram codebase). A --proved build
  of v0.4.0 was verified by JR 21 Dec 2026 on commit 4613cf2 (exit 0,
  zero proof errors, 36.0 s, 3.48 GiB peak RSS, 1,642,040-byte binary,
  18,276-line 20-diagram codebase; 95 tests ok). A --proved build of v0.5.0 was verified by JR 21 Dec 2026 on commit a14f5ed (exit 0, zero proof errors, 36.4 s, 3.67 GiB peak RSS, 1,825,624-byte binary, 20,176 lines; 142 tests ok).
- Benchmarks in README must be measured, never estimated. Say "not measured"
  when something was not measured.

## Build & test
- Toolchain: community rattleup prebuilt (unofficial), release
  rattle-3237c1496, tar.gz SHA256
  fd8940895869c128ae6f43b01366ef292168f139a247633582601b729179fcca.
  Upstream: https://github.com/anthropics/rattle
- Build: `bin/rattle-run --build-only -o build/rattle-mermaid src/main.rt`
  (`--release` for optimized). `RATTLE_RUN` env overrides the path in tests.
- Test: `./tests/run.sh` (builds, diffs goldens, regression checks).
  Toolchain discovery: $RATTLE_RUN, PATH, /workspace/rattle-toolchain/...,
  $HOME/workspace/rattle-toolchain/....

## Layout of the code (src/main.rt)
- CLI parsing in `main`, then `parse` (statements -> Diagram),
  `parse_node` / `parse_edge` / `parse_chain2`, `layout`
  (Sugiyama: cycle reversal + longest-path layers in `assign_layers`,
  dummy-node expansion `sg_expand`, barycenter/median + adjacent-swap
  crossing minimization `sg_minimize`, median-alignment coordinates;
  dummy centres become `Edge.waypoints`), `render` (SVG string,
  `svg_to_png` rasterizes our own SVG: scanline fill/stroke/markers/
  dash/opacity/transforms, embedded Latin+Bengali glyph outlines
  (PNG_FONT, base-90 packed; Bengali conjunct ligatures at 0xF0000+
  via png_bn_ligature table, stacked composition only as fallback), fixed-Huffman DEFLATE PNG encoder;
  `run_watch` polls input contents every 250ms, std::signal SIGINT
  exits 0),
  `curve` from init directive), `edge_points`, `edge_path`.
  `sg_order_real` shares the ordering stage with class (`cls_grid`
  order param), state and ER. `validate_source` backs `--check`
  structural errors (line:col). `apply_theme` recolors palettes,
  themeVariables (over theme too) and the handDrawn look.
- Unsupported Mermaid features should be accepted-and-ignored where safe
  (directives) or documented in README "Honest limits" / compatibility
  matrix. Unsupported diagram types are rejected with a clear error.
- dispatch_diagram routes on the first keyword to render_sequence /
  render_class / render_state / render_er / render_pie / render_gantt /
  render_gitgraph / render_mindmap / render_timeline; flowchart is the
  fallback parse+render path. Helper prefixes: seq_/cls_/st_/er_/pie_/
  gt_/gg_/mm_/tl_. Shared helpers: esc, fmt, clean_label.
