# Key Visual

An [Omarchy](https://omarchy.org) shell plugin that draws your keyboard and colours every key by the Hyprland binds on it. It works with ZMK split boards and with ordinary keyboards in any OS keyboard layout.

- Every modifier combo gets its own colour. SUPER binds come first, in your theme's accent.
- Free keys have a dashed outline, so you can spot an open slot right away.
- Each ZMK layer is its own view. Press **Tab** to step through them.
- Press any combo to look it up. The key lights up, the rest fades, and the list jumps to what it does. If the key lives on another layer, the view switches there.
- The modifier keys of a looked-up combo light up too, each modifier in its own colour.
- Press **/** twice quickly to search bind descriptions. Arrows move through the matches and show each one on the board.
- **Trainer** (tap **t** twice): the window shows what a bind does and you press its combo. Enter with no modifiers shows the answer. The board drops its colours while you train.
- **Not mapped** (tap **u** twice): Omarchy's default binds that none of your binds carry, each with its stock combo and what holds that combo now. Handy after remapping, to see what you lost or could still add.
- Hold modifiers to preview them. Holding SUPER+SHIFT shows only the keys with a SUPER+SHIFT bind.
- The **Not on your keyboard** section lists binds no key on your board can send, such as mouse binds and media keys you never mapped.

Both sources are read live each time the window opens: `hyprctl binds -j` for the binds, and your ZMK keymap from git or from a file.

## Keys

| Key | Does |
|-----|------|
| Tab / Shift+Tab | Next / previous layer |
| SUPER alone | Clear the selection |
| Ctrl+Tab | Next board |
| Any combo | Look it up |
| / / | Search descriptions (↑ ↓ move, Enter keeps, Esc ends) |
| t t | Trainer (Enter shows the answer, then the next one) |
| a a | Try binds: hands the keyboard back so binds really run, and the window waits in a corner. SUPER+H brings it back |
| u u | Not mapped Omarchy defaults |
| Esc or SUPER+Q | Close (while searching or picking a keyboard, Esc steps back instead) |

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

Pick **Keyboard…** in the window, choose your keyboard type, then choose a `.keymap` file. The file is copied into `~/.local/state/key-visual/`, and that copy is what gets shown. After you change the original, press the reload button next to the board name.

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

### Standard keyboards

Pick **Keyboard…**, choose a standard keyboard (full size, tenkeyless or 60%, in ANSI or ISO), then your OS keyboard layout. The list comes from `xkbcli list` and starts on the layout this PC uses. Key labels come from that layout, so a Belgian AZERTY board shows `&`, `é` and `"` on the number row. Binds made with `code:` match the physical key, the rest match the symbol.

With no keymap set up at all, the window shows a full size keyboard in this PC's layout.

### Keys that send a modifier

A ZMK key like `(` is `&kp LPAR`, which the board sends as SHIFT+9. Hyprland can't tell that apart from holding SHIFT and pressing 9, so SUPER+( runs your SUPER+SHIFT+9 bind. The list names such binds after the key you press, with the plain combo under it.

When you press one, the window tells the two apart by timing. A modifier that arrives together with the key came from the key itself. A modifier you held came in earlier. The **Key decision** button in the header switches from **timing** to **both**, which lights up every key that sends the combo.

### Split and custom boards

ZMK keymaps don't store where the keys sit, so each keyboard type is a layout file in `layouts/`. The Corne (5 and 6 columns), Lily58, Sofle, Kyria (5 and 6 columns) and Ferris/Sweep ship with the plugin. To add another keyboard, convert its ZMK physical layout:

```sh
tools/zmk-layout-to-json path/to/zmk/app/dts/layouts/<vendor>/<board>/layout.dtsi my-board --name "My Board" > layouts/my-board.json
```

If the `.dtsi` has several layouts, pick one with `--node <label>`. Standard layouts are generated by `tools/gen-standard-layouts`.

`#define` macros in the keymap are expanded. Macros and behaviours defined in `#include` files can't be, so keymaps built from `ZMK_LAYER` helper macros won't load.

The OS keyboard layout is assumed to be US, as it is for most ZMK users who change layouts in firmware.

## Development

```sh
node --test tests/
```

`Model.js` holds all the logic (keymap parsing, key names, bind matching, colours) and has no Qt dependencies, so it runs under node.

## Credits

- The look of the keyboard (rounded keys, labels, angled thumb clusters) is inspired by Nick Coutsos' [keymap-editor](https://github.com/nickcoutsos/keymap-editor). No code or assets are taken from it.
- The split keyboard layouts in `layouts/` (Corne, Lily58, Sofle, Kyria, Ferris) are converted from the physical layout definitions in [ZMK](https://github.com/zmkfirmware/zmk), © The ZMK Contributors, MIT licensed. See [`layouts/LICENSE-ZMK`](layouts/LICENSE-ZMK). The standard ANSI and ISO layouts are generated by `tools/gen-standard-layouts`.
