# Key Visual: design

## Intent

Jeffrey uses a Corne (42 keys, ZMK firmware, Colemak-DH) with Omarchy/Hyprland. He has about 300 Hyprland binds and many live on keys that only exist on a ZMK layer (numbers, arrows, F-keys). He wants one window that shows, on a picture of his own Corne:

- which keys are already bound and with which modifiers, as a reminder of what he set
- which keys are free, so he can pick a key for a new bind
- binds he does not know about, including ones that no Corne key can even send

It opens from the Omarchy menu entry "keybinds-visual".

## Goals

- Read both sources live every time the window opens. Nothing about binds or layers is hardcoded.
  - Hyprland: `hyprctl binds -j`.
  - Keyboard: `config/corne.keymap` from the ZMK repo `~/Projects/Keyboard/corne_zmk_keymap`, read from a git branch (see Boards).
- Draw the keyboard (the Corne for Jeffrey) with its real physical layout (column stagger, angled thumb keys), in the style of nickcoutsos' keymap-editor: rounded keys, ZMK key label on each key.
- Colour each key by the modifier combos bound on it. Free keys are clearly empty.
- Right-hand list: every bind on the current layer, with modifier combo, key and description.
- Section at the bottom of the list, "Not on your Corne": binds whose key appears on no shown layer (media keys the board does not send, mouse binds, `code:` binds that do not resolve, keys like Print if not mapped).
- Live lookup: pressing a combo lights that key up, greys out the rest, and scrolls the list to the matching bind with its exact description.

## Non-goals

- Editing binds or the keymap. Read-only.
- Detecting the keyboard from a keymap. The user picks the keyboard type.
- Bundling every ZMK keyboard. Only the Corne layouts ship. Others can be added as layout files (see Keyboard types).
- Reading the keymap off the board over USB/BLE (ZMK Studio protocol).

## Anti-goals

- Accidentally running binds while the window is open (SUPER+T must not open a terminal).
- Getting stuck: if the plugin crashes, Hyprland must not stay in a mode where binds are dead.

## Approaches considered

1. **Omarchy shell plugin (QML, Quickshell).** Picked. Same build as jeffrey.glyphs and jeffrey.earbuds. Theme colours for free, opened with `omarchy-shell shell toggle jeffrey.key-visual`, one line in the menu.
2. Standalone Python + GTK window. Easier to hack on outside Omarchy, but its own look and one more app.
3. HTML in a webview. Easiest to style, slow to open, key capture in a webview is unreliable.

## Behaviour

### Boards

Jeffrey has 2 Corne boards with different firmware, each on its own branch of the same repo:

| Board | Branch | Where |
|-------|--------|-------|
| black | `markstos-based` | home (host `omarchy-home`) |
| blue | `blue` | work |

- The keymap is read with `git show ark/<branch>:config/corne.keymap`, not from the working tree. The checkout is often on some other branch (today a dongle branch), so the working tree is not trustworthy.
- On open, read the local `ark/<branch>` ref right away, then run `git fetch ark` in the background. If the ref moved, re-read and redraw.
- The header shows a board toggle (black / blue). Click it or press **Ctrl+Tab** to switch. Ctrl+Tab is therefore never looked up.
- Default board: picked by hostname through a setting (`omarchy-home` maps to black). Unknown host: the last board used.
- Settings: repo path, remote name, the board list (name, branch, hostnames).
- Each board in the settings stores its keyboard type (both: `corne-6col`).
- **Custom keymap.** The toggle has a 3rd entry, "File…". It asks for the keyboard type (dropdown, see Keyboard types), then opens a file picker for a `.keymap` file. The file is copied into the plugin's data folder and the copy is what gets read. No file watching. A "Reload from source" button (click only) copies the original again. The custom entry (type, original path) is remembered and shows up in the toggle next time.

### Keyboard types

- The drawing code knows nothing about the Corne. It reads key positions (x, y, width, height, rotation, rotation origin) from `layouts/<id>.json`, which also holds a display name and the key count.
- Shipped: `corne-6col` (42 keys) and `corne-5col` (36 keys), converted from ZMK's `foostan/corne` physical layouts.
- `tools/zmk-layout-to-json` converts a ZMK physical layout (`zmk,physical-layout` devicetree with `key_physical_attrs`) into a layout file, so other people can add their board. README explains it.
- The keymap's key count per layer must equal the layout's key count. If not, show a clear message ("this keymap has 58 keys, Corne 6-column has 42") instead of a drawing.
- ZMK Studio is enabled on both boards. Changes made in Studio and saved on the board are not in git, so the visual can't see them. This is accepted (see Non-goals).
- The 2 keymaps differ: for example blue uses `LEFT_GUI` where black uses `LEFT_META`, blue names its Windows layer `glaze` and black names it `Glaze`, and layer numbers differ. The parser treats ZMK aliases as the same key and matches layer names case-insensitively.

### Layers

- Opens on the Linux base layer, the layer named `default_layer`.
- **Tab** goes to the next layer, **Shift+Tab** to the previous one. Layer names come from the keymap node names.
- Hidden by default (setting): `Glaze`/`glaze` (Windows/GlazeWM base), `gaming`, `gaming_menu`. Hidden layers are not cycled.
- `&trans` keys show the key from `default_layer`, dimmed, so the hand position still reads. They never fall back to the Glaze layer.
- Only binds in the global submap are shown. Binds in other submaps are ignored.
- A bind without a description shows its dispatcher and argument instead.
- If a looked-up key exists on several layers, stay on the current layer when it has the key. Otherwise go to the first shown layer that has it, in keymap order.
- The OS layout is plain US (`kb_layout` is not set in `input.lua`), and Colemak-DH exists only in the firmware. So ZMK key names map straight to Hyprland key names.

### Key to bind matching

- Each key's ZMK binding is turned into the key name Hyprland uses, then matched to `hyprctl binds -j` entries by key name. Examples: `&kp T` to `T`, `&kp N7` / `&kp NUMBER_7` to `7`, `&kp LEFT` to `left`, `&kp C_VOLUME_UP` to `XF86AudioRaiseVolume`, `&kp PRINTSCREEN` to `Print`. This mapping is a table in the plugin. Hyprland `code:NN` binds are resolved to key names through the XKB keycode.
- Shifted ZMK keys (`&kp PLUS`, `&kp LS(INSERT)`) count as the base key plus SHIFT.
- Modifier keys, layer keys (`&mo`, `&lt` hold part, `&to`, `&tog`), Bluetooth, power and macro keys get a small "function" label and are never "free".
- Hyprland `modmask` bits: SHIFT 1, CTRL 4, ALT 8, SUPER 64. Other bits are ignored.

### Colours

- One colour per modifier combo seen in the binds (today: none, SHIFT, CTRL, ALT, CTRL+SHIFT, ALT+SHIFT, CTRL+ALT, CTRL+ALT+SHIFT, SUPER, SUPER+SHIFT, SUPER+CTRL, SUPER+ALT, and their SHIFT/CTRL/ALT mixes).
- SUPER-only is the theme accent. SUPER mixes are variations of that colour. Combos without SUPER use other theme colours.
- A key with several combos shows a stripe per combo along its bottom edge. The fill is the colour of the "lowest" combo (SUPER first).
- Free key: outline only, no fill.
- Legend under the keyboard.

### Live lookup

- While the window is open, holding modifiers previews them: holding SUPER+SHIFT dims every key without a SUPER+SHIFT bind.
- Pressing a full combo: that key lights up, all other keys grey out, the list scrolls to and highlights the bind. If the key is on another layer than the shown one, switch to that layer. If there is no bind, show "free" for that combo.
- Next press replaces the selection. Releasing all keys keeps the last selection until the next press.
- **Esc** or **SUPER+Q** closes. These 2, Tab, Shift+Tab and Ctrl+Tab are never looked up.

### Stopping binds from firing

While open, Hyprland enters a submap `key-visual`. That submap has only Esc and SUPER+Q (both close the window and reset the submap). All other keys reach the plugin window. On close, or when the shell reloads or the plugin unloads, the plugin resets the submap. As a last safety net, the menu command resets the submap before toggling.

## Parts

- `manifest.json`: id `jeffrey.key-visual`, kind `overlay`.
- QML: window, keyboard view, list view, legend.
- JS: keymap parser (only the `keymap` node and its layer `bindings`; behaviour definitions above it are skipped), ZMK-to-Hyprland key table, bind grouping.
- `layouts/corne-6col.json` and `layouts/corne-5col.json`.
- `tools/zmk-layout-to-json`: layout converter.
- Plugin settings: repo path, remote, boards (name, branch, keyboard type, hostnames), custom keymap (keyboard type, original path), hidden layers.
- Plugin data folder: the copied custom keymap.
- Omarchy menu entry in `~/.config/omarchy/extensions/omarchy-menu.jsonc`.

## Repo

- Public GitHub repo `CornillieJ/omarchy-key-visual`, matching `omarchy-glyphs`. Plugin id `jeffrey.key-visual`.
- Added to the omarchy dotfiles as a plugin submodule, like the other jeffrey.* plugins.

## Left to the builder

- Exact Quickshell API for full keyboard focus on the overlay.
- How submaps are declared in Hyprland 0.57's Lua config (or via `hyprctl keyword`).
- Exact theme colour picks per combo, as long as the rules above hold.
- List layout details.
