#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/build.sh
mkdir -p "$HOME/Applications"
dest="$HOME/Applications/My Profiles.app"
if [[ -e "$dest" || -L "$dest" ]]; then
  echo "Existing app preserved. New build in $PWD/.build/My Profiles.app" >&2
  echo "已有 My Profiles.app，已保留。新版本在 $PWD/.build/My Profiles.app。" >&2
  exit 1
fi
ditto ".build/My Profiles.app" "$dest"
codesign --verify --strict --deep "$dest"
open "$dest"
