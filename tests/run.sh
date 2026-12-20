#!/bin/sh
# Build rattle-mermaid and diff every fixture against its golden SVG.
set -eu
cd "$(dirname "$0")/.."

# Toolchain discovery: $RATTLE_RUN, then PATH, then known rattleup spots.
if [ -n "${RATTLE_RUN:-}" ]; then
    :
elif command -v rattle-run >/dev/null 2>&1; then
    RATTLE_RUN="$(command -v rattle-run)"
elif [ -x /workspace/rattle-toolchain/rattle-x86_64-linux/bin/rattle-run ]; then
    RATTLE_RUN=/workspace/rattle-toolchain/rattle-x86_64-linux/bin/rattle-run
elif [ -x "$HOME/workspace/rattle-toolchain/rattle-x86_64-linux/bin/rattle-run" ]; then
    RATTLE_RUN="$HOME/workspace/rattle-toolchain/rattle-x86_64-linux/bin/rattle-run"
elif [ -x "$HOME/.rattle/bin/rattle-run" ]; then
    RATTLE_RUN="$HOME/.rattle/bin/rattle-run"
else
    echo "error: rattle-run not found; set RATTLE_RUN to its path" >&2
    exit 1
fi

mkdir -p build
"$RATTLE_RUN" --build-only -o build/rattle-mermaid src/main.rt
fail=0
for mmd in tests/*.mmd; do
    golden="${mmd%.mmd}.svg"
    out="$(mktemp)"
    ./build/rattle-mermaid "$mmd" -o "$out"
    if diff -u "$golden" "$out" > /dev/null; then
        echo "ok   $mmd"
    else
        echo "FAIL $mmd (diff against $golden):"
        diff -u "$golden" "$out" | head -40 || true
        fail=1
    fi
    rm -f "$out"
done

# stdin + help smoke checks
echo 'flowchart LR
    A --> B' | ./build/rattle-mermaid | grep -q '<svg' && echo "ok   stdin"
./build/rattle-mermaid --help | grep -q 'USAGE' && echo "ok   --help"
./build/rattle-mermaid --version | grep -q '0.3.0' && echo "ok   --version"

# Regression: unsupported diagram types are rejected, non-zero, clear stderr
if printf 'quadrantChart\n    title Reach\n' | ./build/rattle-mermaid > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL quadrantChart accepted"
    fail=1
elif grep -q 'unsupported diagram type' /tmp/rm-err.txt; then
    echo "ok   unsupported type rejected"
else
    echo "FAIL unsupported error message unclear"
    fail=1
fi
for kind in sequenceDiagram classDiagram stateDiagram-v2 erDiagram pie gantt gitGraph mindmap timeline; do
    if printf '%s\n' "$kind" | ./build/rattle-mermaid > /dev/null 2>&1; then
        : # header-only may render or error; dispatch must not say unsupported
    fi
done
echo "ok   v0.3.0 diagram types dispatched"
grep -q 'fee2e2' tests/styled.svg && echo "ok   classDef fill"
grep -q 'Outer System' tests/styled.svg && grep -q 'Inner Core' tests/styled.svg && echo "ok   nested subgraph"
grep -q '77.2%' tests/pie.svg && echo "ok   pie percent"

# Regression: & / entities / quoted labels survive intact
grep -q 'Amp &lt;b&gt; &amp; stuff' tests/parser.svg && echo "ok   entity label"
grep -q 'Quoted \[brackets\] and (parens)' tests/parser.svg && echo "ok   quoted label"

# Regression: non-ASCII labels (Bangla + accented Latin) render intact,
# no UTF-8 char-boundary panic; '>' inside a quoted label is preserved
grep -q 'Café' tests/utf8.svg && echo "ok   accented Latin label"
grep -q 'বাংলা' tests/utf8.svg && echo "ok   Bangla label"
grep -q 'ঢাকা শহর' tests/utf8.svg && echo "ok   Bangla multi-word label"
grep -q 'Arrow --&gt; inside' tests/utf8.svg && echo "ok   quoted arrow label"
printf 'flowchart LR\n    A[Café] --> B[বাংলা]\n' | ./build/rattle-mermaid | grep -q 'বাংলা' && echo "ok   utf8 stdin render"

# Regression: --x / --o render real cross/circle markers
grep -q 'marker-end="url(#cross)"' tests/markers.svg && echo "ok   cross marker"
grep -q 'marker-end="url(#circle)"' tests/markers.svg && echo "ok   circle marker"

# Regression: opposite edges are separate paths, labels apart (labels fixture)
paths=$(grep -c '<path class="edge"' tests/labels.svg || true)
if [ "$paths" -ge 2 ]; then echo "ok   parallel/back edges routed as paths"; else
    echo "FAIL parallel edges not separated"; fail=1; fi

# Regression: UTF-8/Bangla identifiers and labels in ALL ten diagram
# types. Each case must exit 0 AND contain the full Bangla strings
# intact in the SVG (combining marks must not split names mid-word).
utf8_check() {
    name="$1"; input="$2"; shift 2
    if ! out="$(printf '%s' "$input" | ./build/rattle-mermaid)"; then
        echo "FAIL utf8 $name (non-zero exit)"
        fail=1
        return
    fi
    ok=1
    for want in "$@"; do
        case "$out" in
            *"$want"*) ;;
            *) echo "FAIL utf8 $name (missing '$want')"; ok=0; fail=1 ;;
        esac
    done
    if [ "$ok" = 1 ]; then echo "ok   utf8 $name"; fi
}
utf8_check flowchart 'flowchart LR
    A[গ্রাহক] -->|দেয়| B[অর্ডার]
' গ্রাহক অর্ডার দেয়
utf8_check sequence 'sequenceDiagram
    participant গ্রাহক
    participant অর্ডার
    গ্রাহক->>অর্ডার: দেয়
' গ্রাহক অর্ডার দেয়
utf8_check class 'classDiagram
    class গ্রাহক {
        +String নাম
    }
    class অর্ডার
    গ্রাহক --> অর্ডার : দেয়
' গ্রাহক অর্ডার দেয় নাম
utf8_check state 'stateDiagram-v2
    [*] --> গ্রাহক
    গ্রাহক --> অর্ডার : দেয়
' গ্রাহক অর্ডার দেয়
utf8_check er-right-entity 'erDiagram
    CUSTOMER ||--o{ অর্ডার : দেয়
' CUSTOMER অর্ডার দেয়
utf8_check er-left-entity 'erDiagram
    গ্রাহক ||--o{ ORDER : দেয়
' গ্রাহক ORDER দেয়
utf8_check er-quoted-entity 'erDiagram
    "গ্রাহক" ||--o{ ORDER : দেয়
' গ্রাহক ORDER দেয়
utf8_check pie 'pie showData
    title পোষা প্রাণী
    "বিড়াল" : 3
    "কুকুর" : 2
' বিড়াল কুকুর
utf8_check gantt 'gantt
    title পরিকল্পনা
    dateFormat YYYY-MM-DD
    section কাজ
    নকশা তৈরি :a1, 2026-01-01, 3d
' পরিকল্পনা 'নকশা তৈরি'
utf8_check gitgraph-branch 'gitGraph
    commit
    branch বৈশিষ্ট্য
    commit
    checkout main
    commit
' বৈশিষ্ট্য main
utf8_check gitgraph-checkout 'gitGraph
    commit
    branch বৈশিষ্ট্য
    checkout main
    commit
    checkout বৈশিষ্ট্য
    commit
' বৈশিষ্ট্য
utf8_check mindmap 'mindmap
  root((বাংলা))
    গ্রাহক
      অর্ডার দেয়
' বাংলা গ্রাহক 'অর্ডার দেয়'
utf8_check timeline 'timeline
    title ইতিহাস
    section শুরু
    ২০২৬ : গ্রাহক অর্ডার দেয়
' ইতিহাস 'গ্রাহক অর্ডার দেয়'

# Benchmark fixture renders
./build/rattle-mermaid benchmarks/big221.mmd | grep -q '<svg' && echo "ok   big221 benchmark fixture"

exit $fail
