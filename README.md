# rattle-mermaid

Render [Mermaid](https://mermaid.js.org/) flowcharts to clean, self-contained
SVG — in **100% [Rattle](https://github.com/anthropics/rattle)**, zero
dependencies, no browser, no Node, no JavaScript runtime.

One small native binary reads a `.mmd` file (or stdin) and writes SVG to
stdout (or a file). The whole renderer — parser, layered layout engine, and
SVG emitter — is a single Rattle source file: [`src/main.rt`](src/main.rt).

![Basic flowchart rendered by rattle-mermaid](examples/basic.svg)

## Why

Mermaid's official renderer needs a browser engine (`mermaid-cli` drives
headless Chromium), which is heavy in CI, containers, and scripts.
rattle-mermaid covers the common flowchart subset with a deterministic
layered layout and produces responsive SVG (`viewBox`, `width/height: 100%`,
embedded styles, no external references) in about a millisecond.

It is also a real-world Rattle program: written in Rattle's Rust dialect
(`#![dialect(Rust)]`), compiled with the community `rattleup` prebuilt
toolchain, and dogfooded on its own examples and golden tests.

## Examples

Pipeline with dashed and thick edges:

![Pipeline example](examples/pipeline.svg)

Subgraphs render as labelled dashed group boxes:

![Subgraph example](examples/subgraph.svg)

All supported node shapes:

![Shapes example](examples/shapes.svg)

Edge labels in pipe and inline forms:

![Labels example](examples/labels.svg)

## Install / build

You need the Rattle compiler. Upstream is
[anthropics/rattle](https://github.com/anthropics/rattle); building it from
source takes hours and a large machine, so this project was built with the
community **rattleup** prebuilt release. It is unofficial — verify the
checksum before running it:

```bash
# rattleup release rattle-3237c1496 (x86_64 Linux)
sha256sum rattle-x86_64-linux.tar.gz
# fd8940895869c128ae6f43b01366ef292168f139a247633582601b729179fcca
tar xzf rattle-x86_64-linux.tar.gz
```

Then build:

```bash
rattle-x86_64-linux/bin/rattle-run --build-only -o build/rattle-mermaid src/main.rt
# optimized:
rattle-x86_64-linux/bin/rattle-run --release --build-only -o build/rattle-mermaid src/main.rt
```

> Note: default/release builds are unproved (`rattle-run` prints "this build
> checks no proof, so no theorem covers it"). A `--proved` build was verified
> on JR's box (see Benchmarks): exit 0, zero proof errors, memory safety
> verified by the Rattle checker.

## Usage

```bash
rattle-mermaid diagram.mmd > diagram.svg
cat diagram.mmd | rattle-mermaid -o diagram.svg
rattle-mermaid --help
```

Input:

```mermaid
flowchart TD
    A[Start] --> B{Is it working?}
    B -->|Yes| C[Ship it]
    B -->|No| D[Debug]
    D --> B
    C --> E([Done])
```

Output: the SVG at the top of this README (`examples/basic.svg`), generated
by `./build/rattle-mermaid examples/basic.mmd -o examples/basic.svg`.

## Supported syntax

| Feature | Syntax |
|---|---|
| Header | `flowchart TD/TB/BT/LR/RL`, also `graph TD` etc. |
| Rectangle | `A[Label]` |
| Rounded | `A(Label)`, cylinder `A[(Label)]` (rendered rounded) |
| Stadium | `A([Label])` |
| Diamond | `A{Label}` |
| Circle | `A((Label))` |
| Flag | `A>Label]` |
| Hexagon | `A{{Label}}` |
| Subroutine | `A[[Label]]` (rendered as rectangle) |
| Arrows | `-->`, `---`, `-.->`, `-.-`, `==>`, `===`, `--x` (cross marker), `--o` (circle marker), `<-->` |
| Edge labels | `-->|label|`, `-- label -->`, `-. label .->`, `== label ==>` |
| Chains | `A --> B --> C`, `A & B --> C` |
| Subgraphs | `subgraph id [Title]` … `end` (dashed group box) |
| Comments | `%% comment`, `%%{init: ...}%%` directives ignored |
| Separators | newlines and `;` |
| Multi-line labels | `<br>` or `\n` inside a label |

Layout is deterministic: longest-path layers over directed edges with
back-edges (found by DFS) ignored for layering and routed around the side,
barycenter ordering within layers so connected nodes sit near each other,
undirected `---` partners placed adjacent, opposite/parallel edges bowed
apart with separated labels, and subgraph boxes enclosing only nodes
declared inside the block. Same input, byte-identical output — which is
what makes the golden tests possible.

Quoted labels (`A["Quoted [brackets]"]`) and HTML entities in labels
(`B[Amp &lt;b&gt; &amp; stuff]`) are handled; `&` only joins nodes outside
label delimiters. Non-flowchart diagrams (`sequenceDiagram`, `classDiagram`,
`pie`, …) are rejected with a clear error and non-zero exit.

## Honest limits

- Flowcharts only. Sequence/class/state/ER/gantt/pie diagrams are rejected
  with an error, not parsed.
- No `classDef`/`style`/`click` styling (accepted and ignored), no themes.
- Nested subgraphs: only the innermost group a node is declared in is drawn.
- Edge routing is straight lines, bowed curves for parallel/long edges, and
  a side channel for back-edges; no orthogonal routing or full crossing
  minimization.
- HTML in labels is stripped (except `<br>`); text is XML-escaped.
- Default/release builds are unproved; the proved build is verified (below)
  but takes ~7.4 s and ~1.4 GiB peak RAM to compile.

## Benchmarks (measured, 20 Dec 2026)

Build measurements on JR's box (x86_64 AVX2, 15 GiB RAM), rattleup
prebuilt toolchain, v0.1 source (v0.2 is the same single-file program with
layout/parser fixes):

| Build | Binary | Compile time | Peak RAM |
|---|---|---|---|
| Default | 367,416 bytes | 0.105 s | 56,680 KB |
| `--release` | 344,440 bytes | 0.46 s | 188,684 KB |
| `--proved` | 352,120 bytes | 7.395 s | 1,425,556 KB |

The proved build exited 0 with zero proof errors — Rattle verified memory
safety of the whole renderer.

### vs mermaid-cli 12.2.0 (measured on JR's box)

| Metric | rattle-mermaid | mermaid-cli 12.2.0 |
|---|---|---|
| Cold start, basic chart (median) | 0.3 ms | 1,237 ms (~4,100× slower) |
| 221-node chart | 1.0 ms | 2,263 ms (~2,260× slower) |
| Disk footprint | 344 KB static binary | ~987 MB (387 MB node_modules + 127 MB Node + 473 MB Chrome) |
| Peak RSS rendering | 12 MB | — |

The 221-node fixture is committed at `benchmarks/big221.mmd` (generator:
`benchmarks/generate_big221.py`). Reproduce the render timing:

```bash
time (for i in $(seq 1 100); do ./build/rattle-mermaid examples/basic.mmd > /dev/null; done)
time ./build/rattle-mermaid benchmarks/big221.mmd > /dev/null
```

## Tests

Golden-file tests: every `tests/*.mmd` fixture must render byte-identically
to its committed `tests/*.svg`.

```bash
./tests/run.sh
```

## Project layout

```
src/main.rt                  the whole renderer, 100% Rattle
examples/*.mmd, *.svg        example inputs and their rendered output
tests/*.mmd, *.svg           golden fixtures
tests/run.sh                 build + golden diff + regression checks
benchmarks/                  221-node fixture + generator
skills/rattle-mermaid/       Agent Skill describing usage
AGENTS.md                    notes for coding agents
```

## License

MIT — see [LICENSE](LICENSE).
