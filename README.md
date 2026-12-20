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

> Note: these are unproved builds (`rattle-run` prints "this build checks no
> proof, so no theorem covers it"). The code is written so a proved build is
> a future goal, not a current claim.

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
| Arrows | `-->`, `---`, `-.->`, `-.-`, `==>`, `===`, `--x`, `--o`, `<-->` |
| Edge labels | `-->|label|`, `-- label -->`, `-. label .->`, `== label ==>` |
| Chains | `A --> B --> C`, `A & B --> C` |
| Subgraphs | `subgraph id [Title]` … `end` (dashed group box) |
| Comments | `%% comment`, `%%{init: ...}%%` directives ignored |
| Separators | newlines and `;` |
| Multi-line labels | `<br>` or `\n` inside a label |

Layout is deterministic: longest-path layers from the sources, nodes ordered
within a layer by first appearance, node size from label length. Same input,
byte-identical output — which is what makes the golden tests possible.

## Honest limits

- Flowcharts only. Sequence/class/state/ER/gantt/pie diagrams are not parsed.
- No `classDef`/`style`/`click` styling (accepted and ignored), no themes.
- Nested subgraphs: only the innermost group a node is declared in is drawn.
- Edge routing is straight lines between node sides; no orthogonal routing
  or crossing minimization beyond layer ordering.
- HTML in labels is stripped (except `<br>`); text is XML-escaped.
- Unproved build for now — see the note above.

## Benchmarks (measured, 20 Dec 2026)

Measured on the build VM (4 cores, 7.8 GiB RAM, x86_64, AVX2):

| Metric | Result |
|---|---|
| Binary size (default build) | 367,416 bytes |
| Binary size (`--release`) | 344,440 bytes |
| Compile time (`rattle-run --build-only`) | ~0.8 s |
| Render `examples/basic.mmd` | ~0.9 ms per run (100 runs in 90 ms, incl. process start) |
| Render 221-node generated chart | ~2 ms, 53 KB SVG |
| vs `mermaid-cli` | **not measured** (not installed; it requires Node + headless Chromium) |

Reproduce:

```bash
time (for i in $(seq 1 100); do ./build/rattle-mermaid examples/basic.mmd > /dev/null; done)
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
tests/run.sh                 build + golden diff + stdin/help smoke checks
skills/rattle-mermaid/       Agent Skill describing usage
AGENTS.md                    notes for coding agents
```

## License

MIT — see [LICENSE](LICENSE).
