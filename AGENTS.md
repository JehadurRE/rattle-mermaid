# AGENTS.md

rattle-mermaid: Mermaid flowchart -> SVG renderer, 100% Rattle, zero deps.

## Rules
- The renderer stays 100% Rattle in `src/main.rt` (Rust dialect,
  `#![dialect(Rust)]`). Shell is allowed only for tests/build glue.
- Deterministic output is a feature: same input must produce byte-identical
  SVG. No HashMap iteration order, no timestamps, no randomness in output.
- After changing rendering, regenerate goldens deliberately:
  for f in tests/*.mmd examples/*.mmd; do ./build/rattle-mermaid "$f" -o "${f%.mmd}.svg"; done
  then review the diff before committing.
- Never claim proved/verified builds unless a proved build actually ran.
  Current builds are unproved (`rattle-run` says so).
- Benchmarks in README must be measured, never estimated. Say "not measured"
  when something was not measured.

## Build & test
- Toolchain: community rattleup prebuilt (unofficial), release
  rattle-3237c1496, tar.gz SHA256
  fd8940895869c128ae6f43b01366ef292168f139a247633582601b729179fcca.
  Upstream: https://github.com/anthropics/rattle
- Build: `bin/rattle-run --build-only -o build/rattle-mermaid src/main.rt`
  (`--release` for optimized). `RATTLE_RUN` env overrides the path in tests.
- Test: `./tests/run.sh` (builds, diffs goldens, stdin/help smoke checks).

## Layout of the code (src/main.rt)
- CLI parsing in `main`, then `parse` (statements -> Diagram),
  `parse_node` / `parse_edge` / `parse_chain2`, `layout`
  (longest-path layers), `render` (SVG string), `edge_points`.
- Unsupported Mermaid features should be accepted-and-ignored where safe
  (directives) or documented in README "Honest limits".
