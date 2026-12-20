#!/bin/sh
# Build rattle-mermaid and diff every fixture against its golden SVG.
set -eu
cd "$(dirname "$0")/.."
RATTLE_RUN="${RATTLE_RUN:-$HOME/workspace/rattle-toolchain/rattle-x86_64-linux/bin/rattle-run}"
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
exit $fail
