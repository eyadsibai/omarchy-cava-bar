#!/usr/bin/env bash
# Link a local checkout into Omarchy's plugin folder, for working on the
# plugin. To just use it, prefer:
#   omarchy plugin add https://github.com/eyadsibai/omarchy-cava-bar --enable
set -euo pipefail

src=$(cd "$(dirname "$0")" && pwd)
dst="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/eyad.cava"
files=(manifest.json Service.qml Engine.qml Visualizer.qml CavaModel.js cava.conf i18n)

# A plugin folder another tool owns (home-manager links it from /nix/store)
# would be fought over: leave it to that tool.
for f in "${files[@]}"; do
  if [[ -L $dst/$f && $(readlink "$dst/$f") == /nix/store/* ]]; then
    echo "$dst is managed by Nix/home-manager; update it there instead." >&2
    exit 1
  fi
done

mkdir -p "$dst"
for f in "${files[@]}"; do
  ln -sfn "$src/$f" "$dst/$f"
done

echo "Linked eyad.cava -> $dst"
if command -v omarchy-restart-shell >/dev/null 2>&1; then
  omarchy-restart-shell
fi
