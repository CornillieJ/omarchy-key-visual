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
  assert.deepEqual(M.bindsForKey(index, { key: "equal" }, M.MOD_SHIFT).map((b) => b.description), ["Grow more"])
  assert.equal(M.bindsForKey(index, { key: "equal" }, 0).length, 2)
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

test("expands #define macros, including function-like ones", () => {
  const km = M.parseKeymap(`#define LOWER 1
#define HRM(a, b) &ht LSHFT a &ht LALT b
/ { keymap { compatible = "zmk,keymap";
  base { bindings = <HRM(A, S) &mo LOWER &kp BKSP>; };
  lower { bindings = <&kp N1 &kp N2 &trans &kp GRAV>; };
}; };`)
  assert.deepEqual(km.layers[0].bindings, ["&ht LSHFT A", "&ht LALT S", "&mo 1", "&kp BKSP"])
  const a = M.classifyBinding(km.layers[0].bindings[0], km.layers)
  assert.deepEqual([a.kind, a.key, a.hold], ["key", "a", "Shift"])
  assert.equal(M.classifyBinding("&mo 1", km.layers).label, "lower")
  assert.equal(M.classifyBinding("&kp BKSP", km.layers).key, "backspace")
  assert.deepEqual(M.layerCountMismatch(km, 4), null)
  assert.deepEqual(M.layerCountMismatch(km, 5), { layer: "base", count: 4 })
})

const layoutFile = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "layouts", id + ".json"), "utf8"))

test("standard keyboards take their labels from the OS layout", () => {
  const be = M.buildStandardKeymap(layoutFile("iso-full"), M.parseXkbKeymap(fixture("xkb-be.txt")), "Belgian")
  const us = M.buildStandardKeymap(layoutFile("ansi-full"), M.parseXkbKeymap(fixture("xkb-us.txt")), "English (US)")
  const at = (km, code) => km.layers[0].infos.find((i) => i.code === code)
  assert.equal(be.layers[0].infos.length, 105)
  assert.deepEqual([at(be, 24).key, at(be, 24).label], ["a", "A"])
  assert.deepEqual([at(be, 10).key, at(be, 10).label, at(be, 10).hold], ["ampersand", "&", "1"])
  assert.equal(at(be, 133).kind, "mod")
  assert.equal(at(be, 108).label, "AltGr")
  assert.deepEqual([at(us, 24).key, at(us, 10).key, at(us, 36).key], ["q", "1", "return"])
  assert.equal(M.layerCountMismatch(be, 105), null)
})

test("keycode binds follow the physical key, keysym binds the symbol", () => {
  const be = M.buildStandardKeymap(layoutFile("iso-full"), M.parseXkbKeymap(fixture("xkb-be.txt")), "Belgian")
  const index = M.indexBinds([
    { key: "1", code: 10, mods: M.MOD_SUPER, description: "Workspace 1" },
    { key: "a", code: 0, mods: M.MOD_SUPER, description: "A bind" }
  ])
  const keys = M.buildLayer(be, 0, 0, index)
  const key = (code) => keys.find((k) => k.code === code)
  assert.deepEqual(key(10).binds.map((b) => b.description), ["Workspace 1"])
  assert.deepEqual(key(24).binds.map((b) => b.description), ["A bind"])
  assert.equal(key(38).free, true)
  const found = M.locateKey(be, [0], 0, "", 24)
  assert.deepEqual([found.positions.length, found.info.key], [1, "a"])
  assert.equal(M.findBinds(M.parseHyprBinds([{ modmask: 64, key: "", keycode: 10, has_description: true, description: "W1", submap: "" }]), found.info, 64).length, 0)
})

test("zmk keys get US keycodes so code binds still land", () => {
  const index = M.indexBinds(binds)
  const numbers = M.buildLayer(black, black.layers.findIndex((l) => l.name === "Numbers_Media"), 0, index)
  const seven = numbers.find((k) => k.key === "7")
  assert.equal(seven.code, 16)
  assert.ok(seven.binds.some((b) => /workspace 7/i.test(b.description)))
})

test("the xkb layout list parses with variants", () => {
  const list = M.parseXkbList(fixture("xkb-list.txt"))
  assert.ok(list.length > 500)
  assert.ok(list.some((l) => l.layout === "be" && l.variant === "" && /Belgian/.test(l.description)))
  assert.ok(list.some((l) => l.layout === "us" && l.variant === "colemak_dh"))
})

test("shipped layouts are well formed", () => {
  for (const f of fs.readdirSync(path.join(__dirname, "..", "layouts")).filter((n) => n.endsWith(".json"))) {
    const l = layoutFile(f.replace(/\.json$/, ""))
    assert.equal(l.keys.length, l.keyCount, f)
    assert.ok(l.keys.every((k) => k.w > 0 && k.h > 0), f)
    if (l.kind === "standard") assert.ok(l.keys.every((k) => k.name && k.code > 8), f)
  }
})

test("modifier keys get their own colour, apart from every combo", () => {
  const theme = { background: "#1a1b26", accent: "#7aa2f7", magenta: "#bb9af7", cyan: "#7dcfff", orange: "#ff9e64", red: "#f7768e", green: "#9ece6a", yellow: "#e0af68" }
  const combos = [64, 65, 68, 72, 4]
  const { combos: colors, mods } = M.assignColors(combos, theme)
  const comboHexes = combos.map((c) => colors[c])
  assert.equal(new Set(comboHexes).size, combos.length)
  for (const m of [1, 4, 8, 64]) assert.ok(mods[m])
  assert.equal(new Set(Object.values(mods)).size, 4)
  assert.ok(!comboHexes.includes(mods[1]) && !comboHexes.includes(mods[8]))
})

test("a combo lights up the modifier keys and home-row mods that send it", () => {
  const km = M.parseKeymap(`/ { keymap { compatible = "zmk,keymap";
    base { bindings = <&kp LGUI &mt LSHFT A &kp T &kp RSHFT &lt 1 B>; };
    other { bindings = <&trans &trans &trans &trans &trans>; };
  }; };`)
  const keys = M.buildLayer(km, 0, 0, M.indexBinds([]))
  const lit = M.modifierHighlights(keys, 65, { 64: "#super", 1: "#shift", 4: "#ctrl", 8: "#alt" })
  assert.deepEqual(lit, { 0: "#super", 1: "#shift", 3: "#shift" })
  assert.deepEqual(M.modifierHighlights(keys, 0, {}), {})
})

test("search matches every word against descriptions and combos", () => {
  const list = binds
  const hits = M.searchBinds(list, "workspace")
  assert.ok(hits.length > 5)
  assert.ok(hits.every((b) => /workspace/i.test(b.description) || /workspace/i.test(M.comboLabel(b.mods, b.key))))
  const narrow = M.searchBinds(list, "super workspace 3")
  assert.ok(narrow.length >= 1 && narrow.length < hits.length)
  assert.equal(M.searchBinds(list, "zzzz-nothing").length, 0)
})

test("SHIFT+9 lands on the ( key, plain 9 on the 9 key", () => {
  const km = M.parseKeymap(`/ { keymap { compatible = "zmk,keymap";
    base { bindings = <&kp N9 &kp A &mo 1>; };
    sym { bindings = <&kp LPAR &kp N9 &trans>; };
  }; };`)
  assert.deepEqual(M.locateKey(km, [0, 1], 0, "9", 0, M.MOD_SHIFT | M.MOD_SUPER), { layer: 1, positions: [0], info: M.layerInfos(km, 1)[0] })
  assert.deepEqual(M.locateKey(km, [0, 1], 0, "9", 0, M.MOD_SUPER).positions, [0])
  assert.equal(M.locateKey(km, [0, 1], 0, "9", 0, M.MOD_SUPER).layer, 0)
  assert.deepEqual(M.locateKey(km, [0, 1], 1, "9", 0, 0).positions, [1])
  assert.equal(M.locateKey(km, [0], 0, "9", 0, M.MOD_SHIFT).layer, 0)
})

test("timing decides between the ( key and SHIFT on the 9 key", () => {
  const km = M.parseKeymap(`/ { keymap { compatible = "zmk,keymap";
    base { bindings = <&kp N9 &kp LSHFT &mo 1>; };
    sym { bindings = <&kp LPAR &trans &trans>; };
  }; };`)
  const S = M.MOD_SHIFT, G = M.MOD_SUPER
  const together = M.resolvePress(km, [0, 1], 0, "9", 0, S | G, S, false, false)
  assert.deepEqual([together.found.layer, together.found.info.label, together.twin], [1, "(", null])
  const held = M.resolvePress(km, [0, 1], 0, "9", 0, S | G, 0, false, false)
  assert.deepEqual([held.found.layer, held.found.info.label, held.twin], [0, "9", null])
  const both = M.resolvePress(km, [0, 1], 0, "9", 0, S | G, 0, false, true)
  assert.deepEqual([both.found.info.label, both.twin.info.label, both.twin.layer], ["9", "(", 1])
  const unsure = M.resolvePress(km, [0, 1], 0, "9", 0, S | G, S, true, false)
  assert.deepEqual([unsure.found.info.label, unsure.twin.info.label], ["(", "9"])
  assert.equal(M.resolvePress(km, [0, 1], 0, "9", 0, G, 0, true, true).twin, null)
})

test("every parsed bind has a unique id", () => {
  assert.equal(new Set(binds.map((b) => b.id)).size, binds.length)
})

test("stock Omarchy binds parse from the default binding files", () => {
  const stock = M.parseStockBinds(fixture("omarchy-bindings.lua"))
  assert.ok(stock.length > 100)
  const term = stock.find((b) => b.description === "Terminal")
  assert.deepEqual([term.key, term.mods], ["return", M.MOD_SUPER])
  const pw = stock.find((b) => b.description === "Passwords")
  assert.deepEqual([pw.key, pw.mods], ["slash", M.MOD_SUPER | M.MOD_SHIFT])
  assert.ok(!stock.some((b) => /^Switch to workspace/.test(b.description)))
  assert.deepEqual(M.parseCombo("SUPER + ALT + code:10"), { key: "1", code: 10, mods: M.MOD_SUPER | M.MOD_ALT })
})

test("unmapped stock binds say what holds their combo now", () => {
  const stock = [
    { id: "stock:0", key: "w", code: 0, mods: M.MOD_SUPER, description: "Close window" },
    { id: "stock:1", key: "q", code: 0, mods: M.MOD_SUPER, description: "Close window" },
    { id: "stock:2", key: "k", code: 0, mods: M.MOD_SUPER, description: "Show key bindings" },
    { id: "stock:3", key: "y", code: 0, mods: M.MOD_SUPER, description: "Nothing here" }
  ]
  const live = [
    { id: 0, key: "q", code: 0, mods: M.MOD_SUPER, description: "Close window" },
    { id: 1, key: "k", code: 0, mods: M.MOD_SUPER, description: "Kitty" }
  ]
  const un = M.unmappedStock(stock, live)
  assert.deepEqual(un.map((u) => u.bind.description), ["Show key bindings", "Nothing here"])
  assert.deepEqual(un[0].takenBy.map((b) => b.description), ["Kitty"])
  assert.equal(un[1].takenBy.length, 0)
})

test("trainer asks about described binds on the board and accepts any matching combo", () => {
  const km = M.parseKeymap(`/ { keymap { compatible = "zmk,keymap"; base { bindings = <&kp T &kp B &kp N9>; }; }; };`)
  const live = [
    { id: 0, key: "t", code: 0, mods: 64, description: "Terminal", described: true },
    { id: 1, key: "b", code: 0, mods: 64, description: "Terminal", described: true },
    { id: 2, key: "x", code: 0, mods: 64, description: "Off board", described: true },
    { id: 3, key: "b", code: 0, mods: 65, description: "exec", described: false }
  ]
  const pool = M.trainerPool(live, km, [0])
  assert.deepEqual(pool.map((b) => b.id), [0])
  assert.ok(M.answers(live, pool[0], { key: "b", code: 0 }, 64))
  assert.ok(!M.answers(live, pool[0], { key: "b", code: 0 }, 65))
})

test("the trainer counts every combo for the same action", () => {
  assert.ok(M.sameAction("Workspace 4", "Switch to workspace 4"))
  assert.ok(!M.sameAction("Workspace 4", "Move window to workspace 4"))
  assert.ok(!M.sameAction("Workspace 4", "Workspace 5"))
  const live = [
    { id: 0, key: "t", code: 0, mods: 64, description: "Workspace 4", described: true },
    { id: 1, key: "4", code: 13, mods: 64, description: "Switch to workspace 4", described: true },
    { id: 2, key: "4", code: 13, mods: 68, description: "Move window to workspace 4", described: true }
  ]
  const km = M.parseKeymap(`/ { keymap { compatible = "zmk,keymap"; base { bindings = <&kp T &kp N4>; }; }; };`)
  const pool = M.trainerPool(live, km, [0])
  assert.deepEqual(pool.map((b) => b.id), [0, 2])
  assert.ok(M.answers(live, pool[0], { key: "4", code: 13 }, 64))
  assert.ok(!M.answers(live, pool[0], { key: "4", code: 13 }, 68))
  assert.deepEqual(M.questionBinds(live, pool[0]).map((b) => b.id), [0, 1])
})
