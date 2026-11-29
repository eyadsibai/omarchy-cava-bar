# Omarchy Cava Bar (`eyad.cava`)

A minimal, MPRIS-gated audio spectrum visualizer for the [Omarchy](https://omarchy.org) Quickshell bar.

- **Zero CPU when idle:** `cava` only spawns while an MPRIS media player (Spotify, mpv, browser, etc.) is actively playing, and stops 2.5s after playback pauses so track skips never flicker.
- **Theme-aware:** Draws 10 smooth bars in your active Omarchy theme's accent color.
- **Self-contained:** Ships its own raw ASCII `cava.conf` inside the plugin directory (override with `"configPath"` in `~/.config/omarchy/shell.json` if desired).
- **Click** opens full-size `cava` in a terminal (`omarchy-launch-or-focus-tui cava`).

## Requirements

- Omarchy (Quickshell bar)
- `cava` on `PATH` (`sudo pacman -S cava`)

## Install

```sh
git clone https://github.com/eyadsibai/omarchy-cava-bar.git ~/.config/omarchy/plugins/eyad.cava
omarchy-restart-shell
```

Or run `./install.sh` from a local checkout, then enable **Visualizer** in Omarchy's Bar Settings or add `{"id": "eyad.cava"}` to `~/.config/omarchy/shell.json`.
