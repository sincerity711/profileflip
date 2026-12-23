#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/build.sh fixture
cd .build/preview
run_check() {
  rm -f result.txt
  open -W "$1"
  if [[ "$(cat result.txt)" != PASS ]]; then cat result.txt; exit 1; fi
}
rm -f cold
run_check "My Profiles.app"
touch cold
rm -f result.txt
open "sandbox/Applications/MP · Sandbox.app"
for i in {1..180}; do
  [[ -e result.txt && "$(cat result.txt)" != starting ]] && break
  sleep .25
done
[[ "$(cat result.txt)" == PASS ]]
echo "PASS · live language switching, menu bar, window shortcuts, live count, switching and hot/cold launch"
