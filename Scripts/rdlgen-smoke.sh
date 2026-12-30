#!/bin/bash
# Smoke-tests rdlgen on a sample, each step under a timeout since headless PDF
# printing on GNUstep has hung before. XVFB, when set, supplies a display.
#   Scripts/rdlgen-smoke.sh <rdlgen>
set -euo pipefail
tool=$1
sample=Examples/majorsilence/ReportTests/Reports/MatrixExample.rdl
out=$(mktemp -d)
run() {
  local limit=""
  command -v timeout > /dev/null && limit="timeout 120"
  $limit ${XVFB:-} "$@" || {
    status=$?
    [ "$status" != 124 ] || echo "rdlgen-smoke: timed out after 120s: $*"
    exit "$status"
  }
}
run "$tool" "$sample" --check
run "$tool" "$sample" --contract > /dev/null
run "$tool" "$sample" -f html -o "$out/out.html"
test -s "$out/out.html"
run "$tool" "$sample" -o "$out/out.pdf"
head -c 4 "$out/out.pdf" | grep -q '%PDF' || { echo "rdlgen-smoke: rdlgen wrote something that is not a PDF"; exit 1; }
run "$tool" "$sample" -o "$out/out.zpl"
head -c 3 "$out/out.zpl" | grep -q '\^XA' || { echo "rdlgen-smoke: rdlgen wrote something that is not ZPL"; exit 1; }
echo "rdlgen-smoke: --check, --contract, HTML, PDF and ZPL"
