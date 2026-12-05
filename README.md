# Omarchy Cava Bar (`eyad.cava`)

A minimal audio spectrum visualizer for the [Omarchy](https://omarchy.org) bar (Omarchy 4.6+).

- **Shows only while this computer makes sound:** any app's audio on the default output (players, browsers, games). A player that reports "playing" but plays on another device, such as a TV, doesn't count. It hides when the output is muted, and stays up a few seconds after audio stops so track skips don't flicker.
- **Zero CPU when idle:** nothing runs while nothing plays. `cava` runs only while the widget shows, and stops while a fullscreen window covers the bar or the screen is locked.
- **One `cava` for all monitors:** a shared service runs a single `cava`, and every monitor's bar draws from it.
- **Works without `cava`:** if `cava` is missing or fails, the bars follow PipeWire's level meter instead (loudness per channel, not a spectrum).
- **Theme-aware:** bars in your Omarchy theme's accent color, on horizontal and vertical bars.
- **Mouse:** click opens full-size `cava` (`omarchy-launch-or-focus-tui cava`), middle-click plays/pauses, scroll changes volume (with Omarchy's OSD). The tooltip shows the playing track.
- Follows Omarchy's language setting and `omarchy toggle animations`.

## Requirements

- Omarchy 4.6 or newer
- `cava` (`sudo pacman -S cava`), recommended; without it the bars fall back to the level meter

## Install

```sh
omarchy plugin add https://github.com/eyadsibai/omarchy-cava-bar --enable
```

Update later with `omarchy plugin update eyad.cava`. Or enable **Visualizer** in Omarchy's Bar Settings, or put it on the bar with `omarchy bar put eyad.cava --section center`.

To work on the plugin, run `./install.sh` from a checkout: it symlinks the files into `~/.config/omarchy/plugins/eyad.cava`, and saving a file reloads the plugin. It refuses to touch a plugin folder that Nix/home-manager manages; if you install it that way, point your flake input at this repo and update the input instead.

## Settings

Add them to the widget's entry in `~/.config/omarchy/shell.json`:

```json
{ "id": "eyad.cava", "bars": 16, "barWidth": 2, "gap": 2 }
```

| Setting      | Default | Meaning |
|--------------|---------|---------|
| `bars`       | `10`    | Number of bars, 2–32. Any count other than 10 runs a generated copy of `cava.conf` (`$XDG_RUNTIME_DIR/eyad.cava.conf`) with only `bars` changed. |
| `barWidth`   | `3`     | Thickness of each bar, in pixels. |
| `gap`        | `2`     | Space between bars, in pixels. |
| `configPath` | —       | Your own cava config, used as is. It must output raw ascii (`method = raw`, `data_format = ascii`, `ascii_max_range = 100`, `bar_delimiter = 59`, `frame_delimiter = 10`); the widget draws however many bars it outputs. |

## Development

```sh
node --test tests/                                  # model and cava.conf tests
omarchy plugin validate "$PWD"                      # manifest schema
omarchy agent look plugin "$PWD" --set shown=true \
  --set 'levels=[0.2,0.5,0.9,0.7,0.4,0.6,0.3,0.8,0.5,0.2]'   # render it playing
```

`Engine.qml` holds all the logic (what's playing, `cava`, the fallback meter); `Service.qml` runs one engine for the whole shell, and `Visualizer.qml` only draws. Pure helpers live in `CavaModel.js`, which the tests load in Node.
