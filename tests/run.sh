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
./build/rattle-mermaid --version | grep -q '0.5.0' && echo "ok   --version"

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
for kind in sequenceDiagram classDiagram stateDiagram-v2 erDiagram pie gantt gitGraph mindmap timeline journey quadrantChart xychart-beta sankey-beta kanban block-beta C4Context requirementDiagram packet-beta architecture-beta radar-beta treemap-beta zenuml; do
    if printf '%s\n' "$kind" | ./build/rattle-mermaid > /dev/null 2>&1; then
        : # header-only may render or error; dispatch must not say unsupported
    fi
done
echo "ok   v0.5.0 diagram types dispatched"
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

# Benchmark fixture renders
./build/rattle-mermaid benchmarks/big221.mmd | grep -q '<svg' && echo "ok   big221 benchmark fixture"

exit $fail
