# Key Visual

An [Omarchy](https://omarchy.org) shell plugin that draws your ZMK keyboard and colours every key by the Hyprland binds on it.

- Every modifier combo gets its own colour. SUPER binds come first, in your theme's accent.
- Free keys have a dashed outline, so you can spot an open slot right away.
- Each ZMK layer is its own view. Press **Tab** to step through them.
- Press any combo to look it up. The key lights up, the rest fades, and the list jumps to what it does. If the key lives on another layer, the view switches there.
- Hold modifiers to preview them. Holding SUPER+SHIFT shows only the keys with a SUPER+SHIFT bind.
- The **Not on your keyboard** section lists binds no key on your board can send, such as mouse binds and media keys you never mapped.

Both sources are read live each time the window opens: `hyprctl binds -j` for the binds, and your ZMK keymap from git or from a file.

## Keys

| Key | Does |
|-----|------|
| Tab / Shift+Tab | Next / previous layer |
| Ctrl+Tab | Next board |
| Any combo | Look it up |
| Esc or SUPER+Q | Close |

While the window is open, Hyprland is switched into a `key-visual` mode where only Esc and SUPER+Q do anything, so a combo you press to look up never runs its bind. Esc and SUPER+Q reset that mode in Hyprland itself, so a crashed shell can't leave you without binds.

## Install

```sh
git clone https://github.com/CornillieJ/omarchy-key-visual ~/.config/omarchy/plugins/jeffrey.key-visual
omarchy plugin enable jeffrey.key-visual
```

Open it with:

```sh
~/.config/omarchy/plugins/jeffrey.key-visual/bin/key-visual open
```

To put it in the Omarchy menu, add this to `~/.config/omarchy/extensions/omarchy-menu.jsonc`:

```jsonc
"trigger.keybinds-visual": {
  "icon": "󰌌",
  "label": "Keybinds Visual",
  "description": "See your keybinds on your keyboard",
  "action": "$HOME/.config/omarchy/plugins/jeffrey.key-visual/bin/key-visual open"
}
```

## Keymaps

### From a file

Pick **File…** in the window, choose your keyboard type, then choose a `.keymap` file. The file is copied into `~/.local/state/key-visual/`, and that copy is what gets shown. After you change the original, press the reload button next to the board name.

### From git

For keymaps that live in a ZMK config repo, list your boards in `~/.config/omarchy/key-visual.json`:

```json
{
  "repo": "~/src/zmk-config",
  "remote": "origin",
  "keymapPath": "config/corne.keymap",
  "baseLayer": "default_layer",
  "hiddenLayers": ["gaming"],
  "boards": [
    { "name": "home", "branch": "main", "layout": "corne-6col", "hosts": ["my-desktop"] },
    { "name": "work", "branch": "work", "layout": "corne-6col", "hosts": ["my-laptop"] }
  ]
}
```

- Each board reads `<remote>/<branch>:<keymapPath>`, so it doesn't matter which branch your checkout is on. The remote is fetched in the background when the window opens.
- `hosts` picks the default board per machine.
- `hiddenLayers` are skipped when you press Tab. Matching ignores case.
- `baseLayer` is the layer the window opens on. Transparent keys on other layers show this layer's key, dimmed.

## Keyboards

ZMK keymaps don't store where the keys sit, so each keyboard type is a layout file in `layouts/`. The Corne (5 and 6 columns) ships with the plugin. To add another keyboard, convert its ZMK physical layout:

```sh
tools/zmk-layout-to-json path/to/zmk/app/dts/layouts/<vendor>/<board>/layout.dtsi my-board --name "My Board" > layouts/my-board.json
```

If the `.dtsi` has several layouts, pick one with `--node <label>`.

The OS keyboard layout is assumed to be US, as it is for most ZMK users who change layouts in firmware.

## Development

```sh
node --test tests/
```

`Model.js` holds all the logic (keymap parsing, key names, bind matching, colours) and has no Qt dependencies, so it runs under node.
