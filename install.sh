#!/usr/bin/env bash
set -euo pipefail

src=$(cd "$(dirname "$0")" && pwd)
dst="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/eyad.cava"

mkdir -p "$dst"
for f in manifest.json Visualizer.qml cava.conf; do
  ln -sfn "$src/$f" "$dst/$f"
done

echo "Linked eyad.cava -> $dst"
if command -v omarchy-restart-shell >/dev/null 2>&1; then
  omarchy-restart-shell
fi
