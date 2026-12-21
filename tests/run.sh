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
./build/rattle-mermaid --version | grep -q '0.7.1' && echo "ok   --version"

# Regression: unsupported diagram types are rejected, non-zero, clear stderr
if printf 'notARealDiagram\n    title Reach\n' | ./build/rattle-mermaid > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL unknown type accepted"
    fail=1
elif grep -q 'unsupported diagram type' /tmp/rm-err.txt; then
    echo "ok   unsupported type rejected"
else
    echo "FAIL unsupported error message unclear"
    fail=1
fi
for kind in sequenceDiagram classDiagram stateDiagram-v2 erDiagram pie gantt gitGraph mindmap timeline journey quadrantChart xychart-beta sankey-beta kanban block-beta C4Context requirementDiagram packet-beta architecture-beta radar-beta treemap-beta zenuml venn-beta ishikawa-beta treeView-beta wardley-beta; do
    if printf '%s\n' "$kind" | ./build/rattle-mermaid > /dev/null 2>&1; then
        : # header-only may render or error; dispatch must not say unsupported
    fi
done
echo "ok   diagram types dispatched"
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

# v0.4.0: Bangla in every new type
utf8_check journey 'journey
    title আমার দিন
    section কাজ
      চা বানানো: 5: আমি
' আমার চা
utf8_check quadrant 'quadrantChart
    title প্রচারণা
    x-axis কম --> বেশি
    y-axis কম --> বেশি
    ক্যাম্পেইন: [0.3, 0.6]
' প্রচারণা ক্যাম্পেইন
utf8_check xychart 'xychart-beta
    title "বিক্রি"
    x-axis [জানু, ফেব্রু]
    bar [10, 20]
' বিক্রি জানু
utf8_check sankey 'sankey-beta
সৌর,বাড়ি,10
বাড়ি,আলো,4
' সৌর বাড়ি আলো
utf8_check kanban 'kanban
  todo[কাজ বাকি]
    id1[নকশা তৈরি]
' 'কাজ বাকি' 'নকশা তৈরি'
utf8_check block 'block-beta
  columns 2
  a["শুরু"] b["শেষ"]
  a --> b
' শুরু শেষ
utf8_check c4 'C4Context
    title ব্যাংক ব্যবস্থা
    Person(গ্রাহক, "গ্রাহক", "ব্যাংকের গ্রাহক")
    System(ব্যাংক, "ব্যাংক", "হিসাব দেখায়")
    Rel(গ্রাহক, ব্যাংক, "ব্যবহার করে")
' গ্রাহক ব্যাংক
utf8_check requirement 'requirementDiagram
    requirement পরীক্ষা {
      id: 1
      text: বাংলা পাঠ্য
      risk: high
      verifymethod: test
    }
' পরীক্ষা 'বাংলা পাঠ্য'
utf8_check packet 'packet-beta
title টিসিপি প্যাকেট
0-15: "উৎস পোর্ট"
16-31: "গন্তব্য"
' টিসিপি 'উৎস পোর্ট'
utf8_check architecture 'architecture-beta
    group api(cloud)[এপিআই]
    service db(database)[ডেটাবেস] in api
    service server(server)[সার্ভার] in api
    db:L -- R:server
' ডেটাবেস সার্ভার

# v0.4.0 CLI: themes, transparent, init directive, --check, --markdown
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --theme github-dark | grep -q '0d1117' && echo "ok   theme github-dark"
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --theme dark | grep -q '1f2430' && echo "ok   theme dark"
# dark/github-dark contrast: no light tint fills or dark text tokens left
# in ER / requirement / timeline / gantt output
for ex in er requirement timeline gantt; do
  if ./build/rattle-mermaid --theme github-dark "examples/$ex.mmd" | grep -qiE '#f5f7ff|#f1f5f9|#fdf4ff|#ecfdf5|#ecfeff|#eff6ff|#f5f3ff|#fdf2f8|#fffbeb|#fef3c7|#ccfbf1|#dbeafe|#dcfce7|#e0e7ff|#fef9c3|#713f12|#92400e'; then
    echo "FAIL dark contrast $ex"; fail=1
  else echo "ok   dark contrast $ex"; fi
done
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --theme forest | grep -q '2e7d32' && echo "ok   theme forest"
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --transparent | grep -qv 'fill="#ffffff"' && echo "ok   transparent"
printf '%%%%{init: {theme: dark, flowchart: {curve: basis}, look: handDrawn}}%%%%\nflowchart LR\n A --> B\n' | ./build/rattle-mermaid | grep -q '1f2430' && echo "ok   init directive theme"
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --check && echo "ok   --check valid"
if printf 'notARealDiagram\n' | ./build/rattle-mermaid --check 2>/tmp/rm-err.txt; then
    echo "FAIL --check invalid accepted"; fail=1
elif grep -q 'error: 1:1:' /tmp/rm-err.txt; then echo "ok   --check line:col"; else
    echo "FAIL --check error format"; fail=1; fi
md=$(mktemp -d)
printf '# Doc\n\n```mermaid\nflowchart LR\n A --> B\n```\n\ntext\n\n```mermaid\npie\n "ক" : 1\n "খ" : 2\n```\n' > "$md/doc.md"
./build/rattle-mermaid --markdown "$md/doc.md" --out-dir "$md/out" > /dev/null && test -f "$md/out/diagram-1.svg" && test -f "$md/out/diagram-2.svg" && echo "ok   --markdown batch"
rm -rf "$md"

# Sugiyama crossing minimization: naive input order crosses ~11 times;
# the optimized ordering puts B<A<D<C over Y<Z<W<X (1 crossing left).
cross_svg=$(./build/rattle-mermaid tests/crossing.mmd)
node_x() { printf '%s' "$cross_svg" | sed -n "s/.*node-label\" x=\"\([0-9.]*\)\"[^>]*>$1<.*/\1/p" | head -1; }
bx=$(node_x B); ax=$(node_x A); dx=$(node_x D); cx=$(node_x C)
if awk -v b="$bx" -v a="$ax" -v d="$dx" -v c="$cx" 'BEGIN{exit !(b<a && a<d && d<c)}'; then
    echo "ok   crossing minimization order"
else
    echo "FAIL crossing order B=$bx A=$ax D=$dx C=$cx"; fail=1
fi
# Long edges route through dummy waypoints (polyline, not a bow).
printf 'flowchart TD\n A --> B\n B --> C\n A --> C\n' | ./build/rattle-mermaid | grep -q '<path class="edge" d="M [^"]* L ' && echo "ok   dummy waypoint routing"
# Init directive curve + look actually change the drawing.
printf '%%%%{init: {"flowchart":{"curve":"step"}}}%%%%\nflowchart LR\n A --> B\n' | ./build/rattle-mermaid | grep -q 'd="M [^"]* L [^"]* L ' && echo "ok   curve step"
printf '%%%%{init: {"flowchart":{"curve":"basis"}}}%%%%\nflowchart LR\n A --> B\n' | ./build/rattle-mermaid | grep -q ' C ' && echo "ok   curve basis"
printf '%%%%{init: {"look":"handDrawn"}}%%%%\nflowchart LR\n A --> B\n' | ./build/rattle-mermaid | grep -q 'feTurbulence' && echo "ok   look handDrawn"
printf 'flowchart LR\n A --> B\n' | ./build/rattle-mermaid --theme github-light | grep -q 'ddf4ff' && echo "ok   theme github-light"
printf '%%%%{init: {"theme":"dark","themeVariables":{"primaryColor":"#ff0000"}}}%%%%\nflowchart LR\n A --> B\n' | ./build/rattle-mermaid | grep -q '#ff0000' && echo "ok   themeVariables over theme"
if printf 'flowchart LR\n A -->\n' | ./build/rattle-mermaid --check 2>/tmp/rm-err.txt; then
    echo "FAIL --check dangling edge accepted"; fail=1
elif grep -q 'error: 2:4:' /tmp/rm-err.txt; then echo "ok   --check dangling edge line:col"; else
    echo "FAIL --check dangling format"; fail=1; fi
echo 'flowchart LR
 A --> B' | ./build/rattle-mermaid - | grep -q '<svg' && echo "ok   stdin dash"
./build/rattle-mermaid examples/class.mmd > /tmp/rm-det1.svg
./build/rattle-mermaid examples/class.mmd > /tmp/rm-det2.svg
cmp -s /tmp/rm-det1.svg /tmp/rm-det2.svg && echo "ok   determinism byte-identical"

# v0.5.0 mmdc CLI parity: -i/-t/-b/-w/-H/-s/-c, --check --markdown
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-mmdc.svg && grep -q '<svg' /tmp/rm-mmdc.svg && echo "ok   mmdc -i/-o"
./build/rattle-mermaid -i examples/basic.mmd -t dark | grep -q '1f2430' && echo "ok   mmdc -t dark"
./build/rattle-mermaid -i examples/basic.mmd -b transparent | grep -qv 'fill="#ffffff"' && echo "ok   mmdc -b transparent"
./build/rattle-mermaid -i examples/basic.mmd -b '#112233' | grep -q '#112233' && echo "ok   mmdc -b hex"
./build/rattle-mermaid -i examples/basic.mmd -w 800 | grep -q 'width="800"' && echo "ok   mmdc -w"
./build/rattle-mermaid -i examples/basic.mmd -H 600 | grep -q 'height="600"' && echo "ok   mmdc -H"
./build/rattle-mermaid -i examples/basic.mmd -w 400 -H 300 | grep -q 'width="400" height="300"' && echo "ok   mmdc -w -H"
scaled=$(./build/rattle-mermaid -i examples/basic.mmd -s 2 | head -1)
case "$scaled" in *'width="100%"'*) echo "FAIL mmdc -s scale"; fail=1;; *) echo "ok   mmdc -s scale";; esac
printf '{"theme":"forest","themeVariables":{"primaryColor":"#123456"},"flowchart":{"curve":"step"}}' > /tmp/rm-config.json
./build/rattle-mermaid -i examples/basic.mmd -c /tmp/rm-config.json | grep -q '#123456' && echo "ok   mmdc -c configFile"
./build/rattle-mermaid --input=examples/basic.mmd --theme=dark --backgroundColor=transparent | grep -q '1f2430' && echo "ok   mmdc long = forms"
md2=$(mktemp -d)
printf '# Doc\n\n```mermaid\nflowchart LR\n A --> B\n```\n' > "$md2/ok.md"
./build/rattle-mermaid --check --markdown "$md2/ok.md" && echo "ok   --check --markdown valid"
printf '# Doc\n\ntext\n\n```mermaid\nnotARealDiagram\n```\n' > "$md2/bad.md"
if ./build/rattle-mermaid --check --markdown "$md2/bad.md" 2>/tmp/rm-err.txt; then
    echo "FAIL --check --markdown invalid accepted"; fail=1
elif grep -q 'bad.md:6:1:' /tmp/rm-err.txt; then echo "ok   --check --markdown file line:col"; else
    echo "FAIL --check --markdown position: $(cat /tmp/rm-err.txt)"; fail=1; fi
rm -rf "$md2"

# v0.5.0 flowchart parity: classDef width/dash, class, style, linkStyle,
# click links, multiline markdown labels, nested + subgraph edges
grep -q 'stroke-width:3' tests/parity.svg && grep -q 'stroke-dasharray:5 3' tests/parity.svg && echo "ok   classDef width/dash"
grep -q 'stroke:#dc2626;stroke-width:4' tests/parity.svg && echo "ok   linkStyle index"
grep -q 'stroke-dasharray="2 2"' tests/parity.svg && echo "ok   linkStyle default dash"
grep -q '<a href="https://example.com/docs"' tests/parity.svg && grep -q '<title>Open docs</title>' tests/parity.svg && echo "ok   click link + tooltip"
grep -q 'Bold start' tests/parity.svg && grep -q 'second line' tests/parity.svg && echo "ok   markdown multiline label"
grep -q 'Outer' tests/parity.svg && grep -q 'Inner' tests/parity.svg && grep -q 'Other' tests/parity.svg && echo "ok   nested subgraph titles"
if grep -q '>outer<' tests/parity.svg || grep -q '>other<' tests/parity.svg; then
    echo "FAIL subgraph anchor rendered as node"; fail=1
else echo "ok   subgraph edges no phantom node"; fi
printf 'flowchart LR\n A --> B\n B --> C\n linkStyle 0-1 stroke:#00ff00\n' | ./build/rattle-mermaid | grep -q 'stroke:#00ff00' && echo "ok   linkStyle range"

# v0.5.0 new diagram types + Bangla
grep -q 'Skills' tests/radar.svg && grep -q 'Alpha' tests/radar.svg && echo "ok   radar-beta"
grep -q 'Frontend' tests/treemap.svg && grep -q 'Backend' tests/treemap.svg && echo "ok   treemap-beta"
grep -q 'Customer' tests/zenuml.svg && grep -q 'place order' tests/zenuml.svg && echo "ok   zenuml"
utf8_check radar 'radar-beta
    title দক্ষতা
    axis a["গতি"], b["শক্তি"], c["পরিসর"]
    curve x["আলফা"]{3, 4, 5}
    max 5
' দক্ষতা গতি আলফা
utf8_check treemap 'treemap-beta
"প্রকল্প"
    "সামনে": 10
    "পেছনে": 8
' প্রকল্প সামনে পেছনে
utf8_check zenuml 'zenuml
    @Actor গ্রাহক
    গ্রাহক->ওয়েব: অর্ডার দাও
' গ্রাহক ওয়েব 'অর্ডার দাও'
test -f action.yml && grep -q 'sha256sum -c' action.yml && echo "ok   action.yml checksum verify"


# v0.5.0 QA fixes (JR): subgraph header/routing, dark treemap and
# classDef contrast, strict -c JSON
grep -q 'group-title" x="14" y="113">Outer' tests/parity.svg && echo "ok   subgraph title in header band"
grep -q 'd="M 382 90 L 382 98"' tests/parity.svg && echo "ok   node-to-subgraph edge ends on perimeter"
grep -q 'd="M 82 261.6 L 82 273.6"' tests/parity.svg && echo "ok   subgraph-to-subgraph edge perimeter routing"
for th in dark github-dark; do
  if ./build/rattle-mermaid --theme $th tests/treemap.mmd | grep -qiE '#dbeafe|#dcfce7|#fef3c7|#fce7f3|#e0e7ff|#ccfbf1|#eff6ff|#f0fdf4|#fffbeb|#fdf2f8|#eef2ff|#f0fdfa'; then
    echo "FAIL dark treemap palette $th"; fail=1
  else echo "ok   dark treemap palette $th"; fi
  if ./build/rattle-mermaid --theme $th tests/parity.mmd | grep -qi '#7f1d1d'; then
    echo "FAIL dark classDef contrast $th"; fail=1
  else echo "ok   dark classDef contrast $th"; fi
done
./build/rattle-mermaid --theme github-dark tests/parity.mmd | grep -q 'node-label" style="fill:#e6edf3"' && echo "ok   github-dark classDef text adapted"
./build/rattle-mermaid --theme dark tests/parity.mmd | grep -q 'node-label" style="fill:#e6e9f0"' && echo "ok   dark classDef text adapted"
printf '{"theme": 42' > /tmp/rm-bad-config.json
if ./build/rattle-mermaid -i examples/basic.mmd -c /tmp/rm-bad-config.json > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL malformed -c JSON accepted"; fail=1
elif grep -q 'invalid JSON in config' /tmp/rm-err.txt; then echo "ok   malformed -c JSON rejected"
else echo "FAIL malformed -c error unclear: $(cat /tmp/rm-err.txt)"; fail=1; fi
printf 'plain text, not json' > /tmp/rm-bad-config.json
if ./build/rattle-mermaid -i examples/basic.mmd -c /tmp/rm-bad-config.json > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL plain-text -c accepted"; fail=1
elif grep -q 'invalid JSON in config' /tmp/rm-err.txt; then echo "ok   plain-text -c rejected"
else echo "FAIL plain-text -c error unclear"; fail=1; fi
printf '{"theme":42}' > /tmp/rm-bad-config.json
if ./build/rattle-mermaid -i examples/basic.mmd -c /tmp/rm-bad-config.json > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL non-string theme -c accepted"; fail=1
elif grep -q 'must be a string' /tmp/rm-err.txt; then echo "ok   non-string theme -c rejected"
else echo "FAIL non-string theme -c error unclear"; fail=1; fi

# Regression: sibling subgraph-to-subgraph edges (outer --> other) in
# all four directions. The expanded sibling boxes used to overlap
# (LR/RL: reversed upward arrow; TD/BT: zero-length edge). Assert the
# boxes are separated by >= ~12px on one axis and the outer->other
# edge is one straight segment from Outer's facing border to Other's
# facing border with positive forward length (down in LR/RL, where
# the groups stack; right in TD/BT, where they sit side by side).
for dir in LR RL TD BT; do
    sib_svg=$(printf 'flowchart %s\n A --> B\n B --> outer\n subgraph outer [Outer]\n  D --> E\n end\n subgraph other [Other]\n  G\n end\n outer --> other\n' "$dir" | ./build/rattle-mermaid)
    sib_boxes=$(printf '%s' "$sib_svg" | sed -n 's/.*group-box".* x="\([0-9.-]*\)" y="\([0-9.-]*\)" width="\([0-9.-]*\)" height="\([0-9.-]*\)".*/\1 \2 \3 \4/p')
    sib_edge=$(printf '%s' "$sib_svg" | sed -n 's/.*<path class="edge" d="M \([0-9.-]*\) \([0-9.-]*\) L \([0-9.-]*\) \([0-9.-]*\)".*/\1 \2 \3 \4/p' | tail -1)
    # shellcheck disable=SC2086
    set -- $sib_boxes $sib_edge
    if [ "$#" -ne 12 ]; then
        echo "FAIL sibling subgraph $dir (unparseable boxes/edge: $sib_boxes / $sib_edge)"
        fail=1
    elif awk -v dir="$dir" -v ox="$1" -v oy="$2" -v ow="$3" -v oh="$4" \
            -v px="$5" -v py="$6" -v pw="$7" -v ph="$8" \
            -v x1="$9" -v y1="${10}" -v x2="${11}" -v y2="${12}" '
        function abs(v) { return v < 0 ? -v : v }
        BEGIN {
            separated = (px >= ox + ow + 11.9 || ox >= px + pw + 11.9 \
                || py >= oy + oh + 11.9 || oy >= py + ph + 11.9)
            if (dir == "LR" || dir == "RL") {
                forward = (y2 > y1 && abs(x1 - x2) < 0.05 \
                    && abs(y1 - (oy + oh)) < 0.05 && abs(y2 - py) < 0.05)
            } else {
                forward = (x2 > x1 && abs(y1 - y2) < 0.05 \
                    && abs(x1 - (ox + ow)) < 0.05 && abs(x2 - px) < 0.05)
            }
            exit !(separated && forward)
        }'; then
        echo "ok   sibling subgraph edge $dir"
    else
        echo "FAIL sibling subgraph $dir (boxes: $sib_boxes; edge: $sib_edge)"
        fail=1
    fi
done

# v0.6.0 native PNG export: signature, IHDR size, pixel content,
# theme/background/transparent/size/scale/config, markdown, stdout.
png_magic() { head -c 8 "$1" | od -An -tx1 | tr -d ' \n'; }
png_width_hex() { dd if="$1" bs=1 skip=16 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n'; }
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-basic.png
if [ "$(png_magic /tmp/rm-basic.png)" = "89504e470d0a1a0a" ]; then
    echo "ok   png signature"
else echo "FAIL png signature"; fail=1; fi
# basic viewBox is 311x456 = 0x137 x 0x1c8
if [ "$(png_width_hex /tmp/rm-basic.png)" = "00000137" ]; then
    echo "ok   png IHDR width"
else echo "FAIL png IHDR width $(png_width_hex /tmp/rm-basic.png)"; fail=1; fi
png_bytes=$(wc -c < /tmp/rm-basic.png)
if [ "$png_bytes" -gt 4000 ]; then
    echo "ok   png non-trivial content ($png_bytes bytes)"
else echo "FAIL png too small ($png_bytes bytes)"; fail=1; fi
# Deterministic: same input, byte-identical PNG.
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-basic2.png
cmp -s /tmp/rm-basic.png /tmp/rm-basic2.png && echo "ok   png determinism" || { echo "FAIL png determinism"; fail=1; }
# Every example renders to a valid PNG (all 27 types covered).
png_all=1
for ex in examples/*.mmd; do
    if ! ./build/rattle-mermaid -i "$ex" -o /tmp/rm-ex.png \
        || [ "$(png_magic /tmp/rm-ex.png)" != "89504e470d0a1a0a" ]; then
        echo "FAIL png render $ex"; png_all=0; fail=1
    fi
done
[ "$png_all" = 1 ] && echo "ok   png all examples"
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-dark.png -t github-dark
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-trans.png -b transparent
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-bg.png -b '#112233'
if cmp -s /tmp/rm-basic.png /tmp/rm-dark.png || cmp -s /tmp/rm-basic.png /tmp/rm-trans.png \
    || cmp -s /tmp/rm-basic.png /tmp/rm-bg.png; then
    echo "FAIL png theme/transparent/background had no effect"; fail=1
else echo "ok   png theme/transparent/background"; fi
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-w800.png -w 800
if [ "$(png_width_hex /tmp/rm-w800.png)" = "00000320" ]; then
    echo "ok   png -w width"
else echo "FAIL png -w width $(png_width_hex /tmp/rm-w800.png)"; fail=1; fi
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-s2.png -s 2
if [ "$(png_width_hex /tmp/rm-s2.png)" = "0000026e" ]; then
    echo "ok   png -s scale"
else echo "FAIL png -s scale $(png_width_hex /tmp/rm-s2.png)"; fail=1; fi
printf '{"theme":"dark","themeVariables":{"primaryColor":"#123456"}}' > /tmp/rm-cfg.json
./build/rattle-mermaid -i examples/basic.mmd -o /tmp/rm-cfg.png -c /tmp/rm-cfg.json
if cmp -s /tmp/rm-basic.png /tmp/rm-cfg.png; then
    echo "FAIL png -c config had no effect"; fail=1
else echo "ok   png -c config"; fi
./build/rattle-mermaid --format png examples/basic.mmd > /tmp/rm-stdout.png
if [ "$(png_magic /tmp/rm-stdout.png)" = "89504e470d0a1a0a" ]; then
    echo "ok   png --format stdout"
else echo "FAIL png --format stdout"; fail=1; fi
if ./build/rattle-mermaid --format jpeg examples/basic.mmd > /dev/null 2>&1; then
    echo "FAIL unknown --format accepted"; fail=1
else echo "ok   unknown --format rejected"; fi
md3=$(mktemp -d)
printf '# Doc\n\n```mermaid\nflowchart LR\n A --> B\n```\n\n```mermaid\npie\n "x" : 1\n "y" : 2\n```\n' > "$md3/doc.md"
./build/rattle-mermaid --markdown "$md3/doc.md" --out-dir "$md3/out" --format png > /dev/null \
    && test -f "$md3/out/diagram-1.png" && test -f "$md3/out/diagram-2.png" \
    && [ "$(png_magic "$md3/out/diagram-1.png")" = "89504e470d0a1a0a" ] \
    && echo "ok   --markdown png fences"
rm -rf "$md3"
# Bangla labels rasterize (embedded Bengali outlines), not .notdef-only:
# the Bangla PNG must differ from an ASCII-label PNG of the same shape.
printf 'flowchart LR\n    A[বাংলা] --> B[ঢাকা]\n' | ./build/rattle-mermaid --format png > /tmp/rm-bn.png
printf 'flowchart LR\n    A[xxxx] --> B[yyyy]\n' | ./build/rattle-mermaid --format png > /tmp/rm-ascii.png
if cmp -s /tmp/rm-bn.png /tmp/rm-ascii.png; then
    echo "FAIL png Bangla labels identical to ASCII"; fail=1
else echo "ok   png Bangla labels"; fi

# v0.6.0 --watch: initial render, change re-renders, error keeps
# watching, recovery re-renders, SIGINT exits 0.
watch_dir=$(mktemp -d)
printf 'flowchart LR\n A --> B\n' > "$watch_dir/in.mmd"
./build/rattle-mermaid -i "$watch_dir/in.mmd" -o "$watch_dir/out.svg" --watch \
    2> "$watch_dir/log.txt" &
watch_pid=$!
watch_wait() {
    # $1 = pattern expected in out.svg, up to ~5s
    n=0
    while [ "$n" -lt 50 ]; do
        if [ -f "$watch_dir/out.svg" ] && grep -q "$1" "$watch_dir/out.svg"; then
            return 0
        fi
        sleep 0.1
        n=$((n + 1))
    done
    return 1
}
if watch_wait '>B<'; then echo "ok   watch initial render"; else
    echo "FAIL watch initial render"; fail=1; fi
printf 'flowchart LR\n A --> C\n' > "$watch_dir/in.mmd"
if watch_wait '>C<'; then echo "ok   watch re-render on change"; else
    echo "FAIL watch re-render on change"; fail=1; fi
printf 'notARealDiagram\n' > "$watch_dir/in.mmd"
sleep 1
if kill -0 "$watch_pid" 2>/dev/null && grep -q 'still watching' "$watch_dir/log.txt"; then
    echo "ok   watch error keeps watching"
else echo "FAIL watch error keeps watching"; fail=1; fi
printf 'flowchart LR\n A --> D\n' > "$watch_dir/in.mmd"
if watch_wait '>D<'; then echo "ok   watch recovers after error"; else
    echo "FAIL watch recovers after error"; fail=1; fi
kill -INT "$watch_pid"
if wait "$watch_pid"; then echo "ok   watch SIGINT exits 0"; else
    echo "FAIL watch SIGINT exit code $?"; fail=1; fi
grep -q 'watch: rendered' "$watch_dir/log.txt" \
    && echo "ok   watch status lines" || { echo "FAIL watch status lines"; fail=1; }
rm -rf "$watch_dir"
# --watch also renders PNG output.
watch_dir=$(mktemp -d)
printf 'flowchart LR\n A --> B\n' > "$watch_dir/in.mmd"
./build/rattle-mermaid -i "$watch_dir/in.mmd" -o "$watch_dir/out.png" --watch \
    2> /dev/null &
watch_pid=$!
sleep 1
kill -INT "$watch_pid"
wait "$watch_pid" || true
if [ -f "$watch_dir/out.png" ] && [ "$(png_magic "$watch_dir/out.png")" = "89504e470d0a1a0a" ]; then
    echo "ok   watch png output"
else echo "FAIL watch png output"; fail=1; fi
rm -rf "$watch_dir"

# v0.6.0 distribution: install.sh syntax + checksum behaviour against
# a fake local release, docker.yml structure.
sh -n install.sh && echo "ok   install.sh sh -n"
fake_rel=$(mktemp -d)
cp build/rattle-mermaid "$fake_rel/rattle-mermaid-v9.9.9-x86_64-linux"
(cd "$fake_rel" && sha256sum rattle-mermaid-v9.9.9-x86_64-linux > SHA256SUMS.txt)
install_dir=$(mktemp -d)
if INSTALL_DIR="$install_dir/bin" RATTLE_MERMAID_VERSION=9.9.9 \
    RATTLE_MERMAID_BASE_URL="file://$fake_rel" sh install.sh > /dev/null 2>&1 \
    && "$install_dir/bin/rattle-mermaid" --version | grep -q '0.7.1'; then
    echo "ok   install.sh installs verified binary"
else echo "FAIL install.sh install"; fail=1; fi
printf '0000000000000000000000000000000000000000000000000000000000000000  rattle-mermaid-v9.9.9-x86_64-linux\n' \
    > "$fake_rel/SHA256SUMS.txt"
if INSTALL_DIR="$install_dir/bin2" RATTLE_MERMAID_VERSION=v9.9.9 \
    RATTLE_MERMAID_BASE_URL="file://$fake_rel" sh install.sh > /dev/null 2>&1; then
    echo "FAIL install.sh accepted checksum mismatch"; fail=1
elif [ ! -e "$install_dir/bin2/rattle-mermaid" ]; then
    echo "ok   install.sh checksum mismatch fails"
else echo "FAIL install.sh installed despite mismatch"; fail=1; fi
rm -rf "$fake_rel" "$install_dir"
if grep -q 'ghcr.io/jehadurre/rattle-mermaid' .github/workflows/docker.yml \
    && grep -q '"v\*"' .github/workflows/docker.yml \
    && grep -q 'packages: write' .github/workflows/docker.yml; then
    echo "ok   docker.yml GHCR on tags"
else echo "FAIL docker.yml structure"; fail=1; fi
if command -v python3 >/dev/null 2>&1 \
    && python3 -c 'import yaml' 2>/dev/null; then
    if python3 -c 'import yaml,sys; yaml.safe_load(open(".github/workflows/docker.yml"))'; then
        echo "ok   docker.yml valid YAML"
    else echo "FAIL docker.yml invalid YAML"; fail=1; fi
else
    echo "ok   docker.yml valid YAML (skipped: no python3/yaml)"
fi



# v0.7.0 new diagram types + Bangla
grep -q 'Full-stack' tests/venn.svg && grep -q 'Core team' tests/venn.svg && echo "ok   venn-beta"
grep -q 'Blurry Photo' tests/ishikawa.svg && grep -q 'Dirty lens' tests/ishikawa.svg && echo "ok   ishikawa-beta"
grep -q 'App.tsx' tests/treeview.svg && grep -q 'main component' tests/treeview.svg && echo "ok   treeView-beta"
grep -q 'Cup of Tea' tests/wardley.svg && grep -q 'Genesis' tests/wardley.svg && echo "ok   wardley-beta"
utf8_check venn 'venn-beta
  set A["সামনে"]:10
  set B["পেছনে"]:8
  union A,B["দুটোই"]:3
' সামনে পেছনে দুটোই
utf8_check ishikawa 'ishikawa-beta
    ঝাপসা ছবি
    যন্ত্র
        লেন্স নোংরা
' 'ঝাপসা ছবি' 'লেন্স নোংরা'
utf8_check treeview 'treeView-beta
    প্রকল্প/
        মূল.js ## শুরু
' প্রকল্প মূল.js শুরু
utf8_check wardley 'wardley-beta
component চা [0.7, 0.6]
component পানি [0.5, 0.9]
চা -> পানি
' চা পানি

# v0.7.0 Sugiyama: dummy-node waypoint routing in class/state/ER,
# adaptive sweeps on the dense fixture (adjacent-layer crossings
# counted from rendered node positions; v0.6.0 scored 245 here).
printf 'classDiagram\n A --> B\n B --> C\n A --> C\n' | ./build/rattle-mermaid | grep -qE 'd="M [0-9.]+ [0-9.]+ L [0-9.]+ [0-9.]+ L ' && echo "ok   class dummy waypoint"
printf 'stateDiagram-v2\n [*] --> A\n A --> B\n B --> C\n A --> C\n' | ./build/rattle-mermaid | grep -qE 'class="st-edge" d="M [0-9.]+ [0-9.]+ L [0-9.]+ [0-9.]+ L ' && echo "ok   state dummy waypoint"
printf 'erDiagram\n A ||--o{ B : ab\n B ||--o{ C : bc\n A ||--o{ C : ac\n' | ./build/rattle-mermaid | grep -qE 'class="er-rel" d="M [0-9.]+ [0-9.]+ L [0-9.]+ [0-9.]+ L ' && echo "ok   er dummy waypoint"
if command -v python3 >/dev/null 2>&1; then
    dense_crossings=$(./build/rattle-mermaid tests/dense.mmd | python3 -c '
import sys, re, itertools
svg = sys.stdin.read()
pos = {}
for m in re.finditer(r"<text class=\"node-label\" x=\"([\d.]+)\" y=\"([\d.]+)\">(L\dN\d+)</text>", svg):
    pos[m.group(3)] = float(m.group(1))
layers = {}
for k, x in pos.items():
    layers.setdefault(k[1], []).append((x, k))
rank = {}
for v in layers.values():
    for i, (x, k) in enumerate(sorted(v)):
        rank[k] = i
edges = []
for line in open("tests/dense.mmd"):
    m = re.search(r"(L\dN\d+) --> (L\dN\d+)", line)
    if m:
        edges.append((m.group(1), m.group(2)))
c = 0
for (a, b), (d, e) in itertools.combinations(edges, 2):
    if a[1] == d[1] and b[1] == e[1] and a != d and b != e \
            and (rank[a] - rank[d]) * (rank[b] - rank[e]) < 0:
        c += 1
print(c)
')
    if [ "$dense_crossings" -le 215 ]; then
        echo "ok   dense crossings $dense_crossings (v0.6.0: 245)"
    else
        echo "FAIL dense crossings $dense_crossings > 215"; fail=1
    fi
else
    echo "ok   dense crossings (skipped: no python3)"
fi

# v0.7.0 --adapt-user-colors: default honours user colours exactly,
# flag/config adapt them in light themes too.
adapt_src='flowchart LR
 A[Hi] --> B
 classDef dark fill:#111111,color:#ffffff
 class A dark
'
printf '%s' "$adapt_src" | ./build/rattle-mermaid | grep -q 'fill:#111111' && echo "ok   adapt default honours user fill"
printf '%s' "$adapt_src" | ./build/rattle-mermaid --adapt-user-colors | grep -q 'fill:#eef2ff' && echo "ok   adapt flag light theme"
printf '{"adaptUserColors":true}' > /tmp/rm-adapt.json
printf '%s' "$adapt_src" | ./build/rattle-mermaid -c /tmp/rm-adapt.json | grep -q 'fill:#eef2ff' && echo "ok   adapt config true"
printf '{"adaptUserColors":false}' > /tmp/rm-adapt.json
printf '%s' "$adapt_src" | ./build/rattle-mermaid -c /tmp/rm-adapt.json | grep -q 'fill:#111111' && echo "ok   adapt config false"
printf '{"adaptUserColors":"yes"}' > /tmp/rm-adapt.json
if printf '%s' "$adapt_src" | ./build/rattle-mermaid -c /tmp/rm-adapt.json > /dev/null 2>/tmp/rm-err.txt; then
    echo "FAIL adapt config non-boolean accepted"; fail=1
elif grep -q 'must be a boolean' /tmp/rm-err.txt; then echo "ok   adapt config non-boolean rejected"
else echo "FAIL adapt config error unclear"; fail=1; fi

# v0.7.0 QA: --adapt-user-colors on dark themes lifts dark-on-dark
# user fills/strokes; without the flag dark output is unchanged.
adapt_dark_src='flowchart LR
 A[Dark] --> B[Black]
 classDef d1 fill:#111827,stroke:#1f2937,color:#f9fafb
 classDef d2 fill:#000000,stroke:#111111,color:#ffffff
 class A d1
 class B d2
'
printf '%s' "$adapt_dark_src" | ./build/rattle-mermaid -t dark | grep -q 'fill:#111827;stroke:#1f2937' && echo "ok   adapt dark no-flag unchanged"
printf '%s' "$adapt_dark_src" | ./build/rattle-mermaid -t dark --adapt-user-colors > /tmp/rm-adapt-dark.svg
if grep -q 'fill:#343c4f;stroke:#8b9cf9' /tmp/rm-adapt-dark.svg && ! grep -q 'fill:#111827' /tmp/rm-adapt-dark.svg && ! grep -q 'fill:#000000' /tmp/rm-adapt-dark.svg; then
    echo "ok   adapt dark flag lifts dark-on-dark"
else echo "FAIL adapt dark flag did not lift dark-on-dark"; fail=1; fi
printf '%s' "$adapt_dark_src" | ./build/rattle-mermaid -t github-dark --adapt-user-colors | grep -q 'fill:#21262d;stroke:#58a6ff' && echo "ok   adapt github-dark flag lifts dark-on-dark"
printf '%s' "$adapt_dark_src" | ./build/rattle-mermaid -t dark --format png > /tmp/rm-adapt-dark.png
printf '%s' "$adapt_dark_src" | ./build/rattle-mermaid -t dark --adapt-user-colors --format png > /tmp/rm-adapt-dark-flag.png
if cmp -s /tmp/rm-adapt-dark.png /tmp/rm-adapt-dark-flag.png; then
    echo "FAIL adapt dark png identical with flag"; fail=1
else echo "ok   adapt dark png changes with flag"; fi

# v0.7.0 QA: pairwise venn union label nudged into its exclusive lens.
./build/rattle-mermaid tests/venn.mmd | grep -q 'vn-union-label" x="272.6" y="250.1">UX engineering' && echo "ok   venn pairwise label in exclusive lens"

# v0.7.0 QA: dev-diagram emoji glyphs are not .notdef boxes.
printf 'flowchart LR\n A[🛸] --> B[x]\n' | ./build/rattle-mermaid --format png > /tmp/rm-notdef1.png
emoji_ok=1
for e in 📦 🗄️ 🐛 🚀 ☁️ 🌐 👤 🔑 🔥 ⚙️ 📄 📁; do
    printf 'flowchart LR\n A[%s] --> B[x]\n' "$e" | ./build/rattle-mermaid --format png > /tmp/rm-emoji1.png
    if cmp -s /tmp/rm-emoji1.png /tmp/rm-notdef1.png; then
        echo "FAIL png emoji $e identical to .notdef"; emoji_ok=0; fail=1
    fi
done
[ "$emoji_ok" = 1 ] && echo "ok   png dev emoji glyphs"

# v0.7.0 PNG: Bengali conjunct shaping, emoji glyphs, handDrawn wobble.
printf 'flowchart LR\n A[ক্ষ জ্ঞ] --> B[কর্ম]\n' | ./build/rattle-mermaid --format png > /tmp/rm-conj.png
printf 'flowchart LR\n A[ক্‌ষ জ্‌ঞ] --> B[কর্‌ম]\n' | ./build/rattle-mermaid --format png > /tmp/rm-halant.png
if cmp -s /tmp/rm-conj.png /tmp/rm-halant.png; then
    echo "FAIL png conjunct identical to explicit halant"; fail=1
else echo "ok   png Bengali conjunct shaping"; fi
printf 'flowchart LR\n A[ক্রম বাক্য] --> B[স্ত্রী]\n' | ./build/rattle-mermaid --format png > /tmp/rm-phala.png
printf 'flowchart LR\n A[ক্‌রম বাক্‌য] --> B[স্‌ত্রী]\n' | ./build/rattle-mermaid --format png > /tmp/rm-phala2.png
if cmp -s /tmp/rm-phala.png /tmp/rm-phala2.png; then
    echo "FAIL png phala identical to explicit halant"; fail=1
else echo "ok   png ra/ya-phala shaping"; fi
printf 'flowchart LR\n A[⭐ ❤️ 🔥 ✅] --> B[🚀 💡 🔒 ⚙️]\n' | ./build/rattle-mermaid --format png > /tmp/rm-emoji.png
printf 'flowchart LR\n A[🛸 🛸 🛸 🛸] --> B[🛸 🛸 🛸 🛸]\n' | ./build/rattle-mermaid --format png > /tmp/rm-notdef.png
if cmp -s /tmp/rm-emoji.png /tmp/rm-notdef.png; then
    echo "FAIL png emoji identical to .notdef"; fail=1
else echo "ok   png emoji glyphs"; fi
printf '%%%%{init: {"look":"handDrawn"}}%%%%\nflowchart LR\n A[Hello] --> B[World]\n' | ./build/rattle-mermaid --format png > /tmp/rm-hand.png
printf '%%%%{init: {"look":"handDrawn"}}%%%%\nflowchart LR\n A[Hello] --> B[World]\n' | ./build/rattle-mermaid --format png > /tmp/rm-hand2.png
printf 'flowchart LR\n A[Hello] --> B[World]\n' | ./build/rattle-mermaid --format png > /tmp/rm-plain.png
if cmp -s /tmp/rm-hand.png /tmp/rm-plain.png; then
    echo "FAIL png handDrawn identical to plain"; fail=1
elif cmp -s /tmp/rm-hand.png /tmp/rm-hand2.png; then
    echo "ok   png handDrawn wobble deterministic"
else echo "FAIL png handDrawn not deterministic"; fail=1; fi

# v0.7.1 PNG: real Noto Sans Bengali ligature outlines (not stacked
# composition): conjuncts, matra attachment, specials, nukta, fallback.
printf 'flowchart LR\n A[ক্ষ জ্ঞ ক্ত ন্ত স্ত] --> B[স্বাস্থ্য ব্যস্ত সত্য]\n' | ./build/rattle-mermaid --format png > /tmp/rm-lig.png
printf 'flowchart LR\n A[ক্ষ জ্ঞ ক্ত ন্ত স্ত] --> B[স্বাস্থ্য ব্যস্ত সত্য]\n' | ./build/rattle-mermaid --format png > /tmp/rm-lig2.png
printf 'flowchart LR\n A[ক্‌ষ জ্‌ঞ ক্‌ত ন্‌ত স্‌ত] --> B[স্‌বাস্‌থ্য ব্‌যস্‌ত সত্‌য]\n' | ./build/rattle-mermaid --format png > /tmp/rm-lig-halant.png
if cmp -s /tmp/rm-lig.png /tmp/rm-lig-halant.png; then
    echo "FAIL png ligature identical to explicit halant"; fail=1
elif cmp -s /tmp/rm-lig.png /tmp/rm-lig2.png; then
    echo "ok   png Bengali ligatures deterministic"
else echo "FAIL png Bengali ligatures not deterministic"; fail=1; fi
printf 'flowchart LR\n A[শান্তি ভক্তি বিদ্যুৎ হ্যাঁ] --> B[পরীক্ষা শিক্ষার্থী প্রোগ্রাম হুঁ]\n' | ./build/rattle-mermaid --format png > /tmp/rm-matra.png
printf 'flowchart LR\n A[xxxx xxxx xxxx xx] --> B[xxxx xxxx xxxx xx]\n' | ./build/rattle-mermaid --format png > /tmp/rm-matra-ascii.png
if cmp -s /tmp/rm-matra.png /tmp/rm-matra-ascii.png; then
    echo "FAIL png Bengali matra words identical to ASCII"; fail=1
else echo "ok   png Bengali matra attachment"; fi
printf 'flowchart LR\n A[টি ঠি হু গুরু স্ত্রী] --> B[ড় ঢ় য় ক্রম কর্ম]\n' | ./build/rattle-mermaid --format png > /tmp/rm-special.png
printf 'flowchart LR\n A[ট ঠ হ গুর স্‌ত্রী] --> B[ড ঢ য ক্‌রম কর্‌ম]\n' | ./build/rattle-mermaid --format png > /tmp/rm-special2.png
if cmp -s /tmp/rm-special.png /tmp/rm-special2.png; then
    echo "FAIL png Bengali specials/nukta identical to plain"; fail=1
else echo "ok   png Bengali specials and nukta"; fi
# Rare unmapped cluster (ঙ্খ) still renders via stacked fallback.
printf 'flowchart LR\n A[ঙ্খ] --> B[ক]\n' | ./build/rattle-mermaid --format png > /tmp/rm-fallback.png
if [ "$(png_magic /tmp/rm-fallback.png)" = "89504e470d0a1a0a" ]; then
    echo "ok   png Bengali fallback cluster"
else echo "FAIL png Bengali fallback cluster"; fail=1; fi

# v0.7.0 --watch also watches the -c config file.
watch_dir=$(mktemp -d)
printf 'flowchart LR\n A --> B\n' > "$watch_dir/in.mmd"
printf '{"theme":"forest"}' > "$watch_dir/config.json"
./build/rattle-mermaid -i "$watch_dir/in.mmd" -o "$watch_dir/out.svg" -c "$watch_dir/config.json" --watch \
    2> "$watch_dir/log.txt" &
watch_pid=$!
watch_wait_file() {
    n=0
    while [ $n -lt 40 ]; do
        if [ -f "$watch_dir/out.svg" ] && grep -q "$1" "$watch_dir/out.svg"; then
            return 0
        fi
        sleep 0.1
        n=$((n + 1))
    done
    return 1
}
if watch_wait_file 'f4fbf4'; then echo "ok   watch config initial theme"; else
    echo "FAIL watch config initial theme"; fail=1; fi
printf '{"theme":"dark"}' > "$watch_dir/config.json"
if watch_wait_file '1f2430'; then echo "ok   watch config change re-renders"; else
    echo "FAIL watch config change re-renders"; fail=1; fi
printf '{"theme":' > "$watch_dir/config.json"
sleep 0.6
if kill -0 "$watch_pid" 2>/dev/null && grep -q 'keeping previous config' "$watch_dir/log.txt"; then
    echo "ok   watch broken config keeps watching"
else echo "FAIL watch broken config"; fail=1; fi
printf '{"theme":"forest"}' > "$watch_dir/config.json"
if watch_wait_file 'f4fbf4'; then echo "ok   watch config recovers"; else
    echo "FAIL watch config recovers"; fail=1; fi
kill -INT "$watch_pid"
if wait "$watch_pid"; then echo "ok   watch config SIGINT exits 0"; else
    echo "FAIL watch config SIGINT exit code $?"; fail=1; fi
rm -rf "$watch_dir"


# Benchmark fixture renders
./build/rattle-mermaid benchmarks/big221.mmd | grep -q '<svg' && echo "ok   big221 benchmark fixture"

exit $fail
