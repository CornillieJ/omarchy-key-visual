const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const M = require("../Model.js")

const fixture = (name) => fs.readFileSync(path.join(__dirname, "fixtures", name), "utf8")
const black = M.parseKeymap(fixture("black.keymap"))
const blue = M.parseKeymap(fixture("blue.keymap"))
const binds = M.parseHyprBinds(fixture("binds.json"))
const layerIndex = (keymap, name) => keymap.layers.findIndex((l) => l.name.toLowerCase() === name.toLowerCase())

test("splits bindings, keeping nested modifier functions whole", () => {
  assert.deepEqual(M.splitBindings("&kp A  &lt 3 BACKSPACE\n &kp LS(LA(SLASH)) &kp LC( LS(ESCAPE) )"),
    ["&kp A", "&lt 3 BACKSPACE", "&kp LS(LA(SLASH))", "&kp LC( LS(ESCAPE) )"])
})

test("parses both real keymaps into 42-key layers", () => {
  assert.equal(black.error, undefined)
  assert.deepEqual(black.layers.map((l) => l.name),
    ["default_layer", "Glaze", "Numbers_Media", "Nav_Symbols", "function_layer", "gaming", "gaming_menu", "dangerous"])
  assert.deepEqual(blue.layers.map((l) => l.name),
    ["default_layer", "glaze", "Numbers_Media", "Nav_Symbols", "function_layer", "gaming", "gaming_menu", "dangerous"])
  for (const keymap of [black, blue]) for (const layer of keymap.layers) assert.equal(layer.bindings.length, 42, layer.name)
})

test("ignores commented-out bindings and reports missing keymaps", () => {
  const parsed = M.parseKeymap('/ { keymap { compatible = "zmk,keymap"; base { bindings = <&kp A /* &kp B */ &kp C // &kp D\n>; }; }; };')
  assert.deepEqual(parsed.layers[0].bindings, ["&kp A", "&kp C"])
  assert.match(M.parseKeymap("/ { };").error, /No ZMK keymap/)
  assert.match(M.parseKeymap('keymap { compatible = "zmk,keymap"; };').error, /no layers/)
})

test("classifies ZMK bindings", () => {
  const layers = black.layers
  assert.deepEqual(pick(M.classifyBinding("&kp T", layers)), { kind: "key", key: "t", mods: 0, label: "T" })
  assert.deepEqual(pick(M.classifyBinding("&kp NUMBER_7", layers)), { kind: "key", key: "7", mods: 0, label: "7" })
  assert.deepEqual(pick(M.classifyBinding("&kp PLUS", layers)), { kind: "key", key: "equal", mods: M.MOD_SHIFT, label: "+" })
  assert.deepEqual(pick(M.classifyBinding("&kp LS(INSERT)", layers)), { kind: "key", key: "insert", mods: M.MOD_SHIFT, label: "Shift+Ins" })
  assert.deepEqual(pick(M.classifyBinding("&kp C_VOLUME_UP", layers)), { kind: "key", key: "xf86audioraisevolume", mods: 0, label: "Vol+" })
  assert.equal(M.classifyBinding("&kp LEFT_META", layers).kind, "mod")
  assert.equal(M.classifyBinding("&kp LEFT_GUI", layers).mods, M.MOD_SUPER)
  const lt = M.classifyBinding("&lt 3 BACKSPACE", layers)
  assert.equal(lt.key, "backspace"); assert.equal(lt.hold, "Nav_Symbols")
  const mo = M.classifyBinding("&mo 2", layers)
  assert.equal(mo.kind, "layer"); assert.equal(mo.label, "Numbers_Media")
  assert.equal(M.classifyBinding("&trans", layers).kind, "trans")
  assert.equal(M.classifyBinding("&none", layers).kind, "none")
  assert.equal(M.classifyBinding("&bt BT_CLR", layers).kind, "fn")
  assert.equal(M.classifyBinding("&email", layers).kind, "fn")
  assert.equal(M.classifyBinding("&kp SOMETHING_UNKNOWN", layers).kind, "fn")
})

test("normalises Hyprland key names and XKB keycodes", () => {
  assert.equal(M.canonicalFromHypr("COMMA"), "comma")
  assert.equal(M.canonicalFromHypr("comma"), "comma")
  assert.equal(M.canonicalFromHypr("RETURN"), "return")
  assert.equal(M.canonicalFromHypr("Page_Up"), "prior")
  assert.equal(M.canonicalFromHypr("", 10), "1")
  assert.equal(M.canonicalFromHypr("code:19"), "0")
  assert.equal(M.canonicalFromHypr("XF86AudioRaiseVolume"), "xf86audioraisevolume")
  assert.equal(M.canonicalFromKeycode(28), "t")
})

test("reads Hyprland binds, global submap only, with modmask cut to 4 modifiers", () => {
  const raw = [
    { modmask: 64, key: "T", keycode: 0, description: "Terminal", has_description: true, submap: "" },
    { modmask: 64 | 16, key: "", keycode: 10, description: "Workspace 1", has_description: true, submap: "" },
    { modmask: 0, key: "ESCAPE", keycode: 0, description: "Close", has_description: true, submap: "key-visual" },
    { modmask: 0, key: "X", keycode: 0, description: "", has_description: false, submap: "", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "42" }
  ]
  const parsed = M.parseHyprBinds(JSON.stringify(raw))
  assert.deepEqual(parsed.map((b) => [b.key, b.mods, b.description]),
    [["t", 64, "Terminal"], ["1", 64, "Workspace 1"], ["x", 0, "exec_cmd"]])
  assert.deepEqual(M.parseHyprBinds("not json"), [])
})

test("real binds land on the real keys", () => {
  const index = M.indexBinds(binds)
  const base = layerIndex(black, "default_layer")
  const layer = M.buildLayer(black, base, base, index)
  const tKey = layer.find((k) => k.key === "t")
  assert.ok(tKey.combos.includes(M.MOD_SUPER))
  assert.equal(tKey.free, false)
  const numbers = M.buildLayer(black, layerIndex(black, "Numbers_Media"), base, index)
  assert.ok(numbers.find((k) => k.key === "7").binds.some((b) => /workspace 7/i.test(b.description)))
})

test("transparent keys show the base layer key dimmed, never the Glaze layer", () => {
  const index = M.indexBinds(binds)
  const base = layerIndex(black, "default_layer")
  const numbers = M.buildLayer(black, layerIndex(black, "Numbers_Media"), base, index)
  const trans = numbers.filter((k) => k.dimmed)
  assert.ok(trans.length > 0)
  for (const k of trans) assert.equal(k.label, M.classifyBinding(black.layers[base].bindings[k.position], black.layers).label)
  assert.ok(trans.every((k) => k.free === false))
})

test("a shifted key only reaches binds that include SHIFT", () => {
  const index = M.indexBinds([
    { key: "equal", mods: M.MOD_SUPER, description: "Grow" },
    { key: "equal", mods: M.MOD_SUPER | M.MOD_SHIFT, description: "Grow more" }
  ])
  assert.deepEqual(M.bindsForKey(index, "equal", M.MOD_SHIFT).map((b) => b.description), ["Grow more"])
  assert.equal(M.bindsForKey(index, "equal", 0).length, 2)
})

test("free keys are plain keys without binds", () => {
  const base = layerIndex(black, "default_layer")
  const layer = M.buildLayer(black, base, base, M.indexBinds([]))
  assert.ok(layer.filter((k) => k.kind === "key").every((k) => k.free))
  assert.ok(layer.filter((k) => k.kind !== "key").every((k) => !k.free))
})

test("hidden layers match case-insensitively; base layer by name", () => {
  const visibleBlack = M.visibleLayerIndexes(black.layers, ["glaze", "gaming", "gaming_menu"])
  const visibleBlue = M.visibleLayerIndexes(blue.layers, ["glaze", "gaming", "gaming_menu"])
  assert.deepEqual(visibleBlack.map((i) => black.layers[i].name), ["default_layer", "Numbers_Media", "Nav_Symbols", "function_layer", "dangerous"])
  assert.deepEqual(visibleBlue.map((i) => blue.layers[i].name), ["default_layer", "Numbers_Media", "Nav_Symbols", "function_layer", "dangerous"])
  assert.equal(M.baseLayerIndex(black.layers, "default_layer", visibleBlack), 0)
  assert.equal(M.baseLayerIndex(black.layers, "missing", [3, 4]), 3)
  assert.deepEqual(M.visibleLayerIndexes(black.layers, black.layers.map((l) => l.name)).length, black.layers.length)
})

test("binds no shown key can send are listed as unreachable", () => {
  const visible = M.visibleLayerIndexes(black.layers, ["glaze", "gaming", "gaming_menu"])
  const unreachable = M.unreachableBinds(black, visible, binds)
  const keys = new Set(unreachable.map((b) => b.key))
  assert.ok(keys.has("mouse:272"))
  assert.ok(keys.has("xf86monbrightnessup"))
  assert.ok(!keys.has("t"))
  assert.ok(!keys.has("1"))
})

test("locating a pressed key prefers the current layer, then keymap order", () => {
  const visible = M.visibleLayerIndexes(black.layers, ["glaze", "gaming", "gaming_menu"])
  const numbers = layerIndex(black, "Numbers_Media")
  assert.equal(M.locateKey(black, visible, 0, "t").layer, 0)
  assert.equal(M.locateKey(black, visible, 0, "7").layer, numbers)
  assert.equal(M.locateKey(black, visible, layerIndex(black, "Nav_Symbols"), "left").layer, layerIndex(black, "Nav_Symbols"))
  assert.equal(M.locateKey(black, visible, 0, "kp_5"), null)
})

test("combos sort SUPER first and labels read naturally", () => {
  const S = M.MOD_SUPER, SH = M.MOD_SHIFT, C = M.MOD_CTRL, A = M.MOD_ALT
  assert.deepEqual(M.sortCombos([SH, S | SH, 0, S, C | A, S | C]), [S, S | SH, S | C, 0, SH, C | A])
  assert.equal(M.modsLabel(S | SH | C), "SUPER + CTRL + SHIFT")
  assert.equal(M.comboLabel(S, "return"), "SUPER + Enter")
  assert.equal(M.maskFromQt(0x02000000 | 0x10000000), S | SH)
})

test("combo colours are distinct even when the theme repeats colours", () => {
  const theme = { background: "#000000", accent: "#edfb29", yellow: "#edfb29", green: "#edfb29", magenta: "#e532bb", cyan: "#1de9cc" }
  const combos = [0, 1, 4, 5, 8, 64, 65, 68, 72, 73, 76, 77]
  const colors = M.assignComboColors(combos, theme)
  assert.equal(colors[64], "#edfb29")
  const values = Object.values(colors)
  assert.equal(new Set(values).size, combos.length)
  assert.equal(values.length, combos.length)
})

test("theme colours parse from colors.toml", () => {
  const parsed = M.parseThemeColors('accent = "#edfb29"\nbackground = "#000000"\nhyprland_active_border = "rgba(edfb29ee)"\n')
  assert.deepEqual(parsed, { accent: "#edfb29", background: "#000000" })
})

function pick(info) {
  return { kind: info.kind, key: info.key, mods: info.mods, label: info.label }
}

test("layout bounds include rotated thumb keys", () => {
  const layout = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "layouts", "corne-6col.json"), "utf8"))
  const b = M.layoutBounds(layout.keys)
  assert.equal(b.x, 0)
  assert.ok(Math.abs(b.width - 14) < 0.01)
  assert.ok(b.height > 4 && b.height < 4.8, String(b.height))
  assert.deepEqual(M.layoutBounds([]), { x: 0, y: 0, width: 0, height: 0 })
})

test("Qt keys fold shifted symbols back to their US key", () => {
  assert.equal(M.canonicalFromQt(0x54, 0), "t")
  assert.equal(M.canonicalFromQt(0x21, 10), "1")
  assert.equal(M.canonicalFromQt(0x2b, 0), "equal")
  assert.equal(M.canonicalFromQt(0x01000012, 0), "left")
  assert.equal(M.canonicalFromQt(0x01000030 + 13, 0), "f14")
  assert.equal(M.canonicalFromQt(0x01000002, 0), "tab")
  assert.equal(M.canonicalFromQt(0x0, 28), "t")
  assert.equal(M.canonicalFromQt(0x0, 0), "")
})

test("silent watchers and hardware switches are not binds", () => {
  const raw = [
    { modmask: 1, key: "Left", keycode: 0, description: "", has_description: false, non_consuming: true, submap: "", dispatcher: "HL.Dispatcher(global)" },
    { modmask: 0, key: "F9", keycode: 0, description: "Stop dictation", has_description: true, non_consuming: true, submap: "" },
    { modmask: 0, key: "switch:on:Lid Switch", keycode: 0, description: "", has_description: false, submap: "" }
  ]
  assert.deepEqual(M.parseHyprBinds(JSON.stringify(raw)).map((b) => b.description), ["Stop dictation"])
  assert.ok(!binds.some((b) => b.description === "global"))
})
