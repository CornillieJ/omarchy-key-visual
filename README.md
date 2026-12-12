# Key Visual

See every Hyprland keybind on a picture of your own keyboard. Each modifier combo gets its own colour, free keys stand out, and pressing any combo shows what it does without running it.

An [Omarchy](https://omarchy.org) shell plugin. It works with ZMK split keyboards (Corne, Lily58, Sofle, Kyria, Ferris, or your own) and with ordinary full size, tenkeyless and 60% keyboards in any OS keyboard layout.

![Key Visual showing a Corne keyboard with its keybinds](preview.png)

## What it does

**See your binds**
- Every modifier combo has its own colour, taken from your Omarchy theme. Free keys get a dashed outline.
- ZMK layers are separate views. Tab steps through them.
- Hold modifiers to preview them: holding SUPER+SHIFT shows only the keys with a SUPER+SHIFT bind.
- **Not on your keyboard** lists binds no key on your board can send, such as mouse binds or media keys you never mapped.

**Look things up**
- Press any combo. Its key and modifier keys light up, the rest fades, and the list shows what it does. It doesn't run the bind.
- Click a key to see every combo on it.
- Tap **/** twice to search the bind descriptions.

**Learn and explore**
- **Trainer** (tap **t** twice): it shows what a bind does, you press the combo.
- **Not mapped** (tap **u** twice): Omarchy's default binds you lost by reusing their combo, and what holds that combo now.
- **Try binds** (tap **a** twice): the window steps aside into a corner and your binds run for real, so you can see what one does. Your Key Visual key brings it back.

## Install

```sh
omarchy plugin add https://github.com/CornillieJ/omarchy-key-visual --enable
```

Then open it from a terminal:

```sh
~/.config/omarchy/plugins/jeffrey.key-visual/bin/key-visual open
```

The first time, a setup card walks you through it: choose your keyboard type, then your OS keyboard layout (standard keyboards) or your ZMK `.keymap` file (split keyboards). You can change it later with **Keyboard…** in the header.

### Open it with a key

Add a bind to `~/.config/hypr/bindings.lua`, on any free combo (SUPER+H is used here):

```lua
o.bind("SUPER + H", "Keybinds visual", os.getenv("HOME") .. "/.config/omarchy/plugins/jeffrey.key-visual/bin/key-visual open")
```

Pressing the same key again closes the window, or brings it back from the corner after Try binds. Keep "Key Visual" or "Keybinds visual" in the description: the corner hint uses it to name your key.

### Add it to the Omarchy menu

Add this to `~/.config/omarchy/extensions/omarchy-menu.jsonc`:

```jsonc
"trigger.keybinds-visual": {
  "icon": "󰌌",
  "label": "Keybinds Visual",
  "description": "See your keybinds on your keyboard",
  "action": "$HOME/.config/omarchy/plugins/jeffrey.key-visual/bin/key-visual open"
}
```

The plugin never edits your bindings or menu files itself.

## Remove

```sh
omarchy plugin remove jeffrey.key-visual
rm -r ~/.local/state/key-visual
```

The second line removes the saved state (chosen keyboard, copied keymap). Also remove the bind and menu entry if you added them.

## Requirements

Nothing beyond a standard Omarchy install with the Lua Hyprland config. It uses:

- `hyprctl` (Hyprland) to read your binds and switch modes
- `xkbcli` (libxkbcommon, a Hyprland dependency) for OS keyboard layouts
- `jq` and `git`, both part of Omarchy. git is only used if you point it at a ZMK config repo.

The **Not mapped** list reads Omarchy's default binding files in `/usr/share/omarchy/default/hypr/bindings/`. On older Omarchy versions without them, that list is empty.

## What it touches

- **Reads** your live binds (`hyprctl binds -j`), your theme colours, and the keymap you pick. It never reads keyboard input outside its own window.
- **Writes** only its own state in `~/.local/state/key-visual/`, plus a marker file in `$XDG_RUNTIME_DIR` while the window waits in the corner.
- **Network:** none, except a `git fetch` of your own ZMK config repo if you set one up.
- While the window is open, Hyprland is switched into a `key-visual` mode where only Esc and SUPER+Q act, so combos you press to look up don't run. Esc and SUPER+Q leave that mode in Hyprland itself, so a crashed shell can't leave you without binds.

## Keys

| Key | Does |
|-----|------|
| Tab / Shift+Tab | Next / previous layer |
| SUPER alone | Clear the selection |
| Ctrl+Tab | Next board |
| Any combo | Look it up |
| / / | Search descriptions (↑ ↓ move, Enter keeps, Esc ends) |
| t t | Trainer (Enter shows the answer, then the next one) |
| a a | Try binds: hands the keyboard back so binds really run, and the window waits in a corner. Your Key Visual key brings it back |
| u u | Not mapped Omarchy defaults |
| Esc or SUPER+Q | Close (while searching or picking a keyboard, Esc steps back instead) |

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

Run the tests with:

```sh
node --test tests/
tests/helper.test.sh
```

`Model.js` holds all the logic (keymap parsing, key names, bind matching, colours) and has no Qt dependencies, so it runs under node.

## Credits

- The look of the keyboard (rounded keys, labels, angled thumb clusters) is inspired by Nick Coutsos' [keymap-editor](https://github.com/nickcoutsos/keymap-editor). No code or assets are taken from it.
- The split keyboard layouts in `layouts/` (Corne, Lily58, Sofle, Kyria, Ferris) are converted from the physical layout definitions in [ZMK](https://github.com/zmkfirmware/zmk), © The ZMK Contributors, MIT licensed. See [`layouts/LICENSE-ZMK`](layouts/LICENSE-ZMK). The standard ANSI and ISO layouts are generated by `tools/gen-standard-layouts`.

## License

MIT, see [LICENSE](LICENSE).
