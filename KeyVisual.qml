import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property var shell: null
  property var manifest: null
  readonly property string homePath: Quickshell.env("HOME")
  readonly property string pluginDir: (manifest && manifest.__sourceDir) || (homePath + "/.config/omarchy/plugins/jeffrey.key-visual")
  readonly property string pluginId: (manifest && manifest.id) || "jeffrey.key-visual"
  readonly property string helper: pluginDir + "/bin/key-visual"
  readonly property string configPath: (Quickshell.env("XDG_CONFIG_HOME") || homePath + "/.config") + "/omarchy/key-visual.json"
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || homePath + "/.local/state") + "/key-visual"
  readonly property string themePath: homePath + "/.local/state/omarchy/current/theme/colors.toml"

  property bool opened: false

  // ------------------------------------------------------------ loaded data
  property var settings: ({})
  property var savedState: ({})
  property string hostname: ""
  property var themeColors: ({})
  property var layouts: ({})
  property var layoutIds: []
  property var binds: []
  property var bindIndex: ({})
  property var keymapCache: ({})

  // ---------------------------------------------------------- view state
  property string boardId: ""
  property var keymap: null
  property string loadError: ""
  property bool loading: false
  property var visibleLayers: []
  property int baseLayer: 0
  property int layerIndex: 0
  property var keys: []
  property var listRows: []
  property var comboColors: ({})
  property var modColors: ({})
  property var modHighlight: ({})
  property var modDownAt: ({})
  // "" | "search" | "unmapped" | "trainer"
  property string mode: ""
  // Stepped aside: the keyboard goes back to the desktop so binds really
  // run, and the window waits small in a corner until SUPER+H.
  property bool aside: false
  readonly property bool searching: mode === "search"
  readonly property bool listMode: mode === "search" || mode === "unmapped"
  property var stockBinds: []
  property var trainerPool: []
  property var trainerQuestion: null
  property string trainerState: ""
  property string trainerNote: ""
  property string trainerAlso: ""
  property bool trainerMissed: false
  property int trainerScore: 0
  property int trainerAsked: 0
  property var trainerHistory: []
  property string lastTapText: ""
  property var beforeTap: null
  property real lastSlashAt: 0
  property string searchText: ""
  property int listCursor: -1
  readonly property bool showBothTwins: savedState.twinMode === "both"
  // Nothing chosen yet: no boards in the settings and no keyboard picked.
  readonly property bool firstRun: !(settings.boards && settings.boards.length) && !savedState.custom
                                   && !savedState.standard && !savedState.setupDone
  readonly property bool showWelcome: root.firstRun && !root.choosingLayout && root.mode === "" && !root.aside
  // The combo that opens this window, from the user's own bind, for the
  // "come back" hint.
  readonly property string openCombo: {
    for (var i = 0; i < root.binds.length; i++) {
      var b = root.binds[i]
      if (/key\s*binds?\s*visual|key\s*visual/i.test(b.description)) return Model.comboLabel(b.mods, b.key)
    }
    return ""
  }
  property var allCombos: []
  property int heldMods: 0
  property var selection: null
  property int hoverPosition: -1
  property bool choosingLayout: false
  property int layoutCursor: 0
  property string chooserStep: "type"
  property string chooserLayout: ""
  property var xkbLayouts: []
  property string xkbFilter: ""
  property int xkbCursor: 0
  property var osLayout: ({ layout: "us", variant: "" })

  readonly property var boards: {
    var out = []
    var list = settings.boards || []
    for (var i = 0; i < list.length; i++) {
      var b = list[i]
      if (!b || !b.name) continue
      if (b.xkb !== undefined) out.push({ id: "board:" + b.name, name: b.name, kind: "standard", layout: b.layout || "ansi-full", xkb: b.xkb || root.osLayout.layout, variant: b.variant || "", hosts: b.hosts || [] })
      else if (b.branch) out.push({ id: "board:" + b.name, name: b.name, kind: "git", branch: b.branch, layout: b.layout || "corne-6col", hosts: b.hosts || [] })
    }
    var custom = savedState.custom
    if (custom && custom.layout) out.push({ id: "custom", name: custom.name || "custom", kind: "file", layout: custom.layout, source: custom.source || "" })
    var std = savedState.standard
    if (std && std.layout) out.push({ id: "std", name: std.name || std.xkb, kind: "standard", layout: std.layout, xkb: std.xkb, variant: std.variant || "", description: std.description || "" })
    // Without any keymap, show this PC's own layout on a plain keyboard.
    if (!out.length) out.push({ id: "auto", name: root.osLayout.layout + (root.osLayout.variant ? " " + root.osLayout.variant : ""), kind: "standard", layout: "ansi-full", xkb: root.osLayout.layout, variant: root.osLayout.variant })
    return out
  }
  readonly property var board: {
    for (var i = 0; i < boards.length; i++) if (boards[i].id === boardId) return boards[i]
    return null
  }
  readonly property var layout: board ? (layouts[board.layout] || null) : null
  readonly property var bounds: layout ? Model.layoutBounds(layout.keys) : ({ x: 0, y: 0, width: 1, height: 1 })
  readonly property string keyCountError: {
    if (!keymap || !layout) return ""
    var bad = Model.layerCountMismatch(keymap, layout.keyCount)
    if (!bad) return ""
    return strings.t("keyCountMismatch").arg(bad.layer).arg(bad.count).arg(layout.name).arg(layout.keyCount)
  }
  readonly property bool ready: !!keymap && !!layout && !keyCountError && !loadError

  // ------------------------------------------------------------- styling
  readonly property color background: Commons.Color.menu.background
  readonly property color foreground: Commons.Color.menu.text
  readonly property color border: Commons.Color.menu.border
  readonly property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  readonly property color scrim: Commons.Color.menu.scrim
  readonly property color accent: Commons.Color.accent
  readonly property string fontFamily: Style.font.menuFamily
  readonly property int cornerRadius: Style.cornerRadius
  readonly property int pad: Style.spacing.panelPadding

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ------------------------------------------------------------ lifecycle

  function open(payloadJson) {
    var payload = {}
    try { payload = JSON.parse(payloadJson || "{}") || {} } catch (e) {}
    if (payload.comeBack && root.opened && root.aside) { root.comeBack(); return }
    root.setAsideMark(false)
    root.opened = true
    root.heldMods = 0
    root.selection = null
    root.hoverPosition = -1
    root.choosingLayout = false
    root.mode = ""
    root.aside = false
    root.modDownAt = ({})
    root.modHighlight = ({})
    Quickshell.execDetached([root.helper, "enter"])
    settingsFile.reload()
    stateFile.reload()
    themeFile.reload()
    bindsProc.running = true
    osLayoutProc.running = true
    if (!root.stockBinds.length) stockProc.running = true
    if (!root.layoutIds.length) layoutsProc.running = true
    root.pickBoard()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    if (!root.opened) return
    root.opened = false
    root.mode = ""
    root.choosingLayout = false
    trainerTimer.stop()
    root.aside = false
    root.setAsideMark(false)
    Quickshell.execDetached([root.helper, "leave"])
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  function toggle() {
    if (root.opened && root.aside) root.comeBack()
    else if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function setAsideMark(on) {
    var mark = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/key-visual-aside"
    Quickshell.execDetached(on ? ["touch", mark] : ["rm", "-f", mark])
  }

  function stepAside() {
    if (!root.opened || root.aside) return
    root.aside = true
    root.setAsideMark(true)
    root.choosingLayout = false
    root.heldMods = 0
    root.modDownAt = ({})
    Quickshell.execDetached([root.helper, "leave"])
  }

  function comeBack() {
    if (!root.aside) return
    root.aside = false
    root.setAsideMark(false)
    root.heldMods = 0
    root.modDownAt = ({})
    bindsProc.running = true
    Quickshell.execDetached(root.escapeInside ? [root.helper, "enter", "inner"] : [root.helper, "enter"])
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  // While searching or picking a keyboard, Esc belongs to the window, so
  // Hyprland switches to the mode where only SUPER+Q closes.
  readonly property bool escapeInside: root.mode !== "" || root.choosingLayout
  onEscapeInsideChanged: if (root.opened && !root.aside) Quickshell.execDetached(root.escapeInside ? [root.helper, "enter", "inner"] : [root.helper, "enter"])

  Component.onDestruction: if (root.opened) Quickshell.execDetached([root.helper, "leave"])

  // --------------------------------------------------------------- boards

  function defaultBoardId() {
    var host = root.hostname
    for (var i = 0; i < boards.length; i++) if (boards[i].hosts && boards[i].hosts.indexOf(host) >= 0) return boards[i].id
    var last = savedState.board
    for (var j = 0; j < boards.length; j++) if (boards[j].id === last || boards[j].id === "board:" + last) return boards[j].id
    return boards.length ? boards[0].id : ""
  }

  // The last board picked by hand wins over the hostname default, but only
  // for this session of the shell, so a new day starts on the local board.
  property string manualBoardId: ""

  function pickBoard() {
    var want = root.manualBoardId
    if (want && !boards.some(function(b) { return b.id === want })) want = ""
    if (savedState.board === "custom" && savedState.pickedAt && savedState.pickedAt > root.lastSeenPick) {
      want = "custom"
      root.lastSeenPick = savedState.pickedAt
    }
    root.selectBoard(want || root.defaultBoardId())
  }
  property real lastSeenPick: 0

  function selectBoard(id) {
    if (root.boardId !== id) {
      root.boardId = id
      root.layerIndex = -1
    }
    root.selection = null
    root.loadKeymap(true)
  }

  function cycleBoard(delta) {
    if (!boards.length) return
    var i = 0
    for (var k = 0; k < boards.length; k++) if (boards[k].id === root.boardId) i = k
    var next = boards[(i + delta + boards.length) % boards.length].id
    root.manualBoardId = next
    root.selectBoard(next)
    root.saveState({ board: next })
  }

  function saveState(patch) {
    var next = {}
    for (var k in savedState) next[k] = savedState[k]
    for (var p in patch) next[p] = patch[p]
    root.savedState = next
    // Only the changed keys go out: the helper merges them into the file as
    // it is then, so a change the helper made meanwhile isn't overwritten.
    var pending = {}
    for (var q in root.pendingState) pending[q] = root.pendingState[q]
    for (var c in patch) pending[c] = patch[c]
    root.pendingState = pending
    root.writeState()
  }

  // One save at a time, so an older change can never land after a newer one.
  property var pendingState: ({})
  function writeState() {
    if (stateWriter.running || Object.keys(root.pendingState).length === 0) return
    stateWriter.command = [root.helper, "save-state", JSON.stringify(root.pendingState)]
    root.pendingState = {}
    stateWriter.running = true
  }

  // -------------------------------------------------------------- keymaps

  function expandHome(p) { return String(p || "").replace(/^~(?=\/|$)/, root.homePath) }

  function loadKeymap(withFetch) {
    var b = root.board
    root.loadError = ""
    if (!b) { root.keymap = null; root.rebuild(); return }
    var cached = root.keymapCache[b.id]
    if (cached) root.applyKeymapText(cached)
    else { root.keymap = null; root.loading = true }

    keymapProc.boardId = b.id
    if (b.kind === "standard") {
      keymapProc.command = ["xkbcli", "compile-keymap", "--layout", b.xkb || "us"].concat(b.variant ? ["--variant", b.variant] : [])
    } else if (b.kind === "git") {
      keymapProc.command = [root.helper, "keymap", root.expandHome(settings.repo), (settings.remote || "origin") + "/" + b.branch, settings.keymapPath || "config/corne.keymap"]
    } else {
      keymapProc.command = ["cat", root.stateDir + "/custom.keymap"]
    }
    keymapProc.running = false
    keymapProc.running = true

    if (withFetch && b.kind === "git" && settings.repo && !fetchProc.running) {
      fetchProc.boardId = b.id
      fetchProc.command = [root.helper, "fetch", root.expandHome(settings.repo), settings.remote || "origin"]
      fetchProc.running = true
    }
  }

  function keymapRead(id, exitCode, text, errorText) {
    if (id !== root.boardId) return
    root.loading = false
    if (exitCode !== 0) {
      if (!root.keymapCache[id]) root.loadError = strings.t("readFailed").arg(String(errorText || "").trim() || ("exit " + exitCode))
      return
    }
    if (text === root.keymapCache[id] && root.keymap) return
    var cache = {}
    for (var k in root.keymapCache) cache[k] = root.keymapCache[k]
    cache[id] = text
    root.keymapCache = cache
    root.applyKeymapText(text)
  }

  function applyKeymapText(text) {
    var b = root.board
    var parsed
    if (b && b.kind === "standard") {
      if (!root.layout) { root.keymap = null; return }
      parsed = Model.buildStandardKeymap(root.layout, Model.parseXkbKeymap(text), b.description || b.name)
    } else {
      parsed = Model.parseKeymap(text)
    }
    if (parsed.error) { root.keymap = null; root.loadError = parsed.error; root.rebuild(); return }
    root.loadError = ""
    root.keymap = parsed
    root.visibleLayers = Model.visibleLayerIndexes(parsed.layers, settings.hiddenLayers || [])
    root.baseLayer = Model.baseLayerIndex(parsed.layers, settings.baseLayer, root.visibleLayers)
    if (root.layerIndex < 0 || root.layerIndex >= parsed.layers.length || root.visibleLayers.indexOf(root.layerIndex) < 0)
      root.layerIndex = root.baseLayer
    root.rebuild()
  }

  // ------------------------------------------------------------- building

  function rebuild() {
    var combos = []
    root.binds.forEach(function(b) { if (combos.indexOf(b.mods) < 0) combos.push(b.mods) })
    root.allCombos = Model.sortCombos(combos)
    var theme = {}
    for (var k in root.themeColors) theme[k] = root.themeColors[k]
    if (!theme.accent) theme.accent = String(root.accent)
    if (!theme.background) theme.background = String(Commons.Color.background)
    var colors = Model.assignColors(combos, theme)
    root.comboColors = colors.combos
    root.modColors = colors.mods

    if (!root.ready) { root.keys = []; root.listRows = []; root.modHighlight = ({}); return }
    root.keys = Model.buildLayer(root.keymap, root.layerIndex, root.baseLayer, root.bindIndex)
    root.rebuildList()
    root.updateModHighlight()
  }

  // Modifier keys of the shown combo light up in their own colour. A key
  // like "(" brings its own SHIFT, so SHIFT keys stay dark for it.
  function updateModHighlight() {
    var sel = root.selection
    var mask = sel ? Math.max(0, sel.mods) : root.heldMods
    if (sel && sel.target && sel.target.mods) mask &= ~sel.target.mods
    root.modHighlight = Model.modifierHighlights(root.keys, mask, root.modColors)
  }

  function rebuildList() {
    if (root.mode !== "") return
    if (root.selection) { root.rebuildKeyList(); return }
    var rows = []
    var filter = root.heldMods
    var shown = 0
    root.keys.forEach(function(k) {
      if (k.dimmed || !k.binds.length) return
      var sorted = k.binds.slice().sort(function(a, b) { return Model.comboRank(a.mods) - Model.comboRank(b.mods) })
      sorted.forEach(function(b) {
        if (filter && b.mods !== filter) return
        var parts = root.comboParts(b, k)
        rows.push({ type: "bind", bind: b, key: k.key, code: k.code, mods: b.mods, position: k.position, combo: parts.combo, alias: parts.alias, description: b.description })
        shown++
      })
    })
    if (!shown) rows.push({ type: "empty", text: filter ? strings.t("noBindsFor").arg(Model.modsLabel(filter)) : strings.t("noBinds") })

    var unreachable = Model.unreachableBinds(root.keymap, root.visibleLayers, root.binds)
      .filter(function(b) { return !filter || b.mods === filter })
      .sort(function(a, b) { return Model.comboRank(a.mods) - Model.comboRank(b.mods) || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0) })
    if (unreachable.length) {
      rows.push({ type: "header", text: strings.t("notOnKeyboard") + "  ·  " + Commons.I18n.formatNumber(unreachable.length) })
      unreachable.forEach(function(b) {
        rows.push({ type: "bind", bind: b, key: b.key, code: b.code, mods: b.mods, position: -1, combo: Model.comboLabel(b.mods, b.key), description: b.description })
      })
    }
    root.listRows = rows
    root.scrollToSelection()
  }

  // Names a combo by the key that sends it: "SUPER + (" on the "(" key, with
  // "SUPER + SHIFT + 9" as the alias, since both are one keystroke.
  // Standard keyboards use the label printed for the OS layout.
  function comboParts(bind, key) {
    var implied = key && key.mods ? key.mods : 0
    var standard = !!(root.keymap && root.keymap.standard)
    if (key && (standard || implied) && (bind.mods & implied) === implied)
      return { combo: Model.comboLabel(bind.mods & ~implied, bind.key, key.label), alias: implied ? Model.comboLabel(bind.mods, bind.key) : "" }
    return { combo: Model.comboLabel(bind.mods, bind.key), alias: "" }
  }

  // A looked-up key: every combo on that key, the pressed one highlighted.
  function rebuildKeyList() {
    var sel = root.selection
    var position = sel.positions.length ? sel.positions[0] : -1
    var list = Model.bindsForKey(root.bindIndex, sel.target, sel.target.mods || 0).slice().sort(function(a, b) { return Model.comboRank(a.mods) - Model.comboRank(b.mods) })
    var rows = [{ type: "header", text: strings.t("allOnKey").arg(sel.label) + "  ·  " + Commons.I18n.formatNumber(list.length) }]
    list.forEach(function(b) {
      var parts = root.comboParts(b, sel.target)
      rows.push({ type: "bind", bind: b, key: sel.target.key, code: sel.target.code, mods: b.mods, position: position, combo: parts.combo, alias: parts.alias, description: b.description })
    })
    if (!list.length) rows.push({ type: "empty", text: strings.t("noBindsOnKey").arg(sel.label) })
    rows.push({ type: "empty", text: strings.t("backToLayer") })
    root.listRows = rows
    Qt.callLater(function() { bindList.positionViewAtBeginning() })
    root.scrollToSelection()
  }

  function clearSelection() {
    if (root.mode !== "") { root.stopMode(false); return }
    if (!root.selection) return
    root.selection = null
    root.rebuildList()
    root.updateModHighlight()
  }

  onHeldModsChanged: {
    if (!root.ready || root.selection) return
    root.rebuildList()
    root.updateModHighlight()
  }
  onLayerIndexChanged: if (root.ready) root.rebuild()

  function setBinds(text) {
    var parsed = Model.parseHyprBinds(text)
    if (!parsed.length && root.binds.length) return
    root.binds = parsed
    root.bindIndex = Model.indexBinds(parsed)
    root.rebuild()
  }

  // ---------------------------------------------------------------- input

  function stepLayer(delta) {
    if (!root.visibleLayers.length) return
    var i = root.visibleLayers.indexOf(root.layerIndex)
    root.selection = null
    root.layerIndex = root.visibleLayers[(i + delta + root.visibleLayers.length) % root.visibleLayers.length]
    root.rebuildList()
  }

  // Modifiers that went down within this many ms of the key came in the
  // same USB report, so the key itself sends them (ZMK's "(" is SHIFT+9).
  readonly property int implicitWindowMs: 15

  // A key press: which physical key sent it is a guess when a modifier may
  // be built into a key. See Model.resolvePress.
  function lookupPress(key, mods, code) {
    if (!root.ready || (!key && !code)) return
    var now = Date.now()
    var implicit = 0, unknown = 0
    ;[Model.MOD_SHIFT, Model.MOD_CTRL, Model.MOD_ALT, Model.MOD_SUPER].forEach(function(bit) {
      if (!(mods & bit)) return
      var at = root.modDownAt[bit]
      if (at === undefined) unknown |= bit
      else if (now - at < root.implicitWindowMs) implicit |= bit
    })
    var res = Model.resolvePress(root.keymap, root.visibleLayers, root.layerIndex, key, code, mods, implicit | unknown, unknown !== 0, root.showBothTwins)
    root.show(key, mods, code, res ? res.found : null, res ? res.twin : null)
  }

  // A click on a key or a list row: the exact key is known.
  function lookup(key, mods, code, position) {
    if (!root.ready || (!key && !code)) return
    var found = position !== undefined && position >= 0 && root.keys[position]
      ? { layer: root.layerIndex, positions: [position], info: root.keys[position] }
      : Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, key, code, mods)
    root.show(key, mods, code, found, null)
  }

  function show(key, mods, code, found, twin) {
    var target = found ? found.info : { key: key, code: code || Model.usKeycode(key), mods: 0, label: Model.keyLabel(key) }
    var label = found && (root.keymap.standard || found.info.mods) ? found.info.label : Model.keyLabel(target.key)
    var matches = mods >= 0 ? Model.findBinds(root.binds, target, mods) : []
    if (found && found.layer !== root.layerIndex) root.layerIndex = found.layer
    var positions = found ? found.positions.slice() : []
    var twinInfo = null
    if (twin) {
      if (twin.layer === root.layerIndex) positions = positions.concat(twin.positions)
      twinInfo = { layer: twin.layer, label: twin.info.label, sameLayer: twin.layer === root.layerIndex,
                   combo: Model.comboLabel(mods & ~(twin.info.mods || 0), twin.info.key, twin.info.mods ? twin.info.label : "") }
    }
    var parts = mods >= 0 ? root.comboParts({ mods: mods, key: target.key }, target) : { combo: label, alias: "" }
    root.selection = { key: target.key, target: target, label: label, mods: mods, positions: positions, binds: matches, onBoard: !!found,
                       combo: parts.combo, alias: parts.alias, twin: twinInfo }
    root.rebuildList()
    root.updateModHighlight()
  }

  function isPicked(bind) {
    var sel = root.selection
    if (!sel || !bind) return false
    for (var i = 0; i < sel.binds.length; i++) if (sel.binds[i].id === bind.id) return true
    return false
  }

  function setTwinMode(mode) {
    root.saveState({ twinMode: mode })
  }

  // ---------------------------------------------------------------- search

  function startSearch() {
    root.mode = "search"
    root.searchText = ""
    root.selection = null
    root.refreshSearch()
  }

  function stopMode(keepSelection) {
    root.mode = ""
    trainerTimer.stop()
    if (!keepSelection) root.selection = null
    root.rebuildList()
    root.updateModHighlight()
  }

  // Points the board at one bind: switches to its layer, lights its key.
  function selectBind(bind, extra) {
    var found = root.keymap ? Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, bind.key, bind.code, bind.mods) : null
    if (found && found.layer !== root.layerIndex) root.layerIndex = found.layer
    var info = found ? found.info : null
    var parts = root.comboParts(bind, info)
    var sel = { key: bind.key, target: info || { key: bind.key, code: bind.code, mods: 0, label: Model.keyLabel(bind.key) },
                label: info && (root.keymap.standard || info.mods) ? info.label : Model.keyLabel(bind.key),
                mods: bind.mods, positions: found ? found.positions : [], binds: [bind], onBoard: !!found,
                combo: parts.combo, alias: parts.alias, twin: null, note: "" }
    for (var k in extra || {}) sel[k] = extra[k]
    root.selection = sel
    root.updateModHighlight()
  }

  // ------------------------------------------------------------ not mapped

  function startUnmapped() {
    root.mode = "unmapped"
    root.selection = null
    var list = Model.unmappedStock(root.stockBinds, root.binds)
    var rows = [{ type: "header", text: strings.t("unmappedHeader").arg(Commons.I18n.formatNumber(list.length)) },
                { type: "empty", text: strings.t("unmappedHint") }]
    list.forEach(function(u) {
      var b = u.bind
      var found = root.keymap ? Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, b.key, b.code, b.mods) : null
      var parts = root.comboParts(b, found ? found.info : null)
      rows.push({ type: "bind", bind: b, stock: true, takenBy: u.takenBy, key: b.key, code: b.code, mods: b.mods,
                  position: found ? found.positions[0] : -1, layer: found ? found.layer : -1, combo: parts.combo,
                  alias: u.takenBy.length ? strings.t("takenBy").arg(u.takenBy[0].description) : strings.t("comboFree"),
                  description: b.description })
    })
    if (!list.length) rows.push({ type: "empty", text: strings.t("allMapped") })
    root.listRows = rows
    root.listCursor = list.length ? 2 : -1
    root.showCursor()
  }

  // --------------------------------------------------------------- trainer

  function startTrainer() {
    root.trainerPool = Model.trainerPool(root.binds, root.keymap, root.visibleLayers)
    if (!root.trainerPool.length) return
    root.mode = "trainer"
    root.trainerScore = 0
    root.trainerAsked = 0
    root.trainerHistory = []
    root.listRows = [{ type: "header", text: strings.t("trainerHistory") }, { type: "empty", text: strings.t("trainerHint") }]
    root.nextQuestion()
  }

  function nextQuestion() {
    trainerTimer.stop()
    var pool = root.trainerPool
    var q = pool[Math.floor(Math.random() * pool.length)]
    if (pool.length > 1 && root.trainerQuestion && q.description === root.trainerQuestion.description)
      q = pool[(pool.indexOf(q) + 1) % pool.length]
    root.trainerQuestion = q
    root.trainerState = "ask"
    root.trainerNote = ""
    root.trainerAlso = ""
    root.trainerMissed = false
    root.trainerAsked++
    root.selection = null
    root.updateModHighlight()
  }

  // The other combos that do what the question asks, for "Also: ...".
  function otherCombos(shown) {
    var seen = {}
    return Model.questionBinds(root.binds, root.trainerQuestion).filter(function(b) {
      return !(b.mods === shown.mods && b.key === shown.key)
    }).map(function(b) {
      var found = root.keymap ? Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, b.key, b.code, b.mods) : null
      return root.comboParts(b, found ? found.info : null).combo
    }).filter(function(c) { return seen[c] ? false : (seen[c] = true) }).join(",  ")
  }

  function trainerLog(result) {
    var q = root.trainerQuestion
    var found = root.keymap ? Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, q.key, q.code, q.mods) : null
    var parts = root.comboParts(q, found ? found.info : null)
    var history = [{ type: "bind", bind: q, key: q.key, code: q.code, mods: q.mods, position: -1, combo: parts.combo,
                     alias: strings.t(result), description: q.description }].concat(root.trainerHistory).slice(0, 40)
    root.trainerHistory = history
    root.listRows = [{ type: "header", text: strings.t("trainerHistory") }].concat(history)
  }

  function trainerPress(key, mods, code) {
    var q = root.trainerQuestion
    if (!q || root.trainerState === "right") return
    var res = Model.resolvePress(root.keymap, root.visibleLayers, root.layerIndex, key, code, mods, mods, false, false)
    var target = res ? res.found.info : { key: key, code: code }
    if (Model.answers(root.binds, q, target, mods)) {
      if (root.trainerState !== "shown") {
        if (!root.trainerMissed) root.trainerScore++
        root.trainerLog(root.trainerMissed ? "resultLate" : "resultRight")
      }
      root.trainerState = "right"
      var hit = Model.findBinds(root.binds, target, mods).filter(function(b) { return Model.sameAction(b.description, q.description) })[0] || q
      root.selectBind(hit)
      root.trainerAlso = root.otherCombos(hit)
      trainerTimer.restart()
      return
    }
    var did = Model.findBinds(root.binds, target, mods)
    var combo = root.comboParts({ mods: mods, key: target.key }, res ? res.found.info : null).combo
    root.trainerMissed = true
    root.trainerState = "wrong"
    root.trainerNote = did.length ? strings.t("trainerWrong").arg(combo).arg(did[0].description) : strings.t("trainerNothing").arg(combo)
  }

  function trainerKey(event, mods) {
    var k = event.key
    if (k === Qt.Key_Escape) { root.stopMode(false); return }
    if ((k === Qt.Key_Return || k === Qt.Key_Enter) && !mods) {
      if (root.trainerState === "shown" || root.trainerState === "right") { root.nextQuestion(); return }
      root.trainerLog("resultShown")
      root.trainerState = "shown"
      root.selectBind(root.trainerQuestion)
      root.trainerAlso = root.otherCombos(root.trainerQuestion)
      return
    }
    if (k === Qt.Key_Tab && !mods) { root.stepLayer(1); return }
    if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && mods === Model.MOD_SHIFT)) { root.stepLayer(-1); return }
    if (event.isAutoRepeat) return
    root.trainerPress(Model.canonicalFromQt(event.key, event.nativeScanCode), mods, event.nativeScanCode)
  }

  Timer {
    id: trainerTimer
    interval: 900
    onTriggered: if (root.mode === "trainer") root.nextQuestion()
  }

  onSearchTextChanged: if (root.searching) root.refreshSearch()

  function refreshSearch() {
    var hits = Model.searchBinds(root.binds, root.searchText)
    var rows = [{ type: "header", text: strings.t("searchHeader").arg(Commons.I18n.formatNumber(hits.length)) }]
    hits.forEach(function(b) {
      var found = root.keymap ? Model.locateKey(root.keymap, root.visibleLayers, root.layerIndex, b.key, b.code, b.mods) : null
      var parts = root.comboParts(b, found ? found.info : null)
      rows.push({ type: "bind", bind: b, key: b.key, code: b.code, mods: b.mods, position: found ? found.positions[0] : -1,
                  layer: found ? found.layer : -1, combo: parts.combo, alias: parts.alias, description: b.description })
    })
    if (!hits.length) rows.push({ type: "empty", text: strings.t("noMatches") })
    root.listRows = rows
    root.listCursor = hits.length ? 1 : -1
    root.showCursor()
  }

  function showCursor() {
    var row = root.listRows[root.listCursor]
    if (!row || row.type !== "bind") { root.selection = null; root.updateModHighlight(); return }
    if (row.stock) root.selectBind(row.bind, { binds: row.takenBy, alias: "", note: strings.t("stockNote").arg(row.bind.description) })
    else root.selectBind(row.bind)
    var index = root.listCursor
    Qt.callLater(function() { bindList.positionViewAtIndex(index, ListView.Contain) })
  }

  function moveCursor(delta) {
    var binds = []
    root.listRows.forEach(function(r, i) { if (r.type === "bind") binds.push(i) })
    if (!binds.length) return
    var at = binds.indexOf(root.listCursor)
    var next = at < 0 ? 0 : Math.max(0, Math.min(binds.length - 1, at + delta))
    root.listCursor = binds[next]
    root.showCursor()
  }

  function listKey(event, mods) {
    var k = event.key
    if (k === Qt.Key_Escape) root.stopMode(false)
    else if (k === Qt.Key_Down || (k === Qt.Key_Tab && !mods)) root.moveCursor(1)
    else if (k === Qt.Key_Up || k === Qt.Key_Backtab) root.moveCursor(-1)
    else if (k === Qt.Key_PageDown) root.moveCursor(10)
    else if (k === Qt.Key_PageUp) root.moveCursor(-10)
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (root.selection && root.searching) root.stopMode(true) }
    else if (k === Qt.Key_Backspace) {
      if (root.searchText && root.searching) root.searchText = root.searchText.slice(0, -1)
      else root.stopMode(false)
    }
    else if (root.searching && !(mods & (Model.MOD_CTRL | Model.MOD_ALT | Model.MOD_SUPER)) && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32)
      root.searchText += event.text
  }

  function scrollToSelection() {
    if (!root.selection || root.mode !== "") return
    for (var i = 0; i < root.listRows.length; i++) {
      var r = root.listRows[i]
      if (r.type === "bind" && root.isPicked(r.bind)) {
        var index = i
        Qt.callLater(function() { bindList.positionViewAtIndex(index, ListView.Center) })
        return
      }
    }
  }

  function isModifierKey(event) {
    return event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt
        || event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R
        || event.key === Qt.Key_AltGr || event.key === Qt.Key_Hyper_L || event.key === Qt.Key_Hyper_R
  }

  function noteModifier(event, pressed) {
    var bit = Model.maskFromModifierKey(Model.canonicalFromKeycode(event.nativeScanCode))
    if (!bit) return
    var next = {}
    for (var k in root.modDownAt) next[k] = root.modDownAt[k]
    if (pressed) next[bit] = Date.now()
    else delete next[bit]
    root.modDownAt = next
  }

  function heldFrom(event, pressed) {
    var mask = Model.maskFromQt(event.modifiers)
    var own = Model.maskFromModifierKey(Model.canonicalFromKeycode(event.nativeScanCode))
    return pressed ? (mask | own) : (mask & ~own)
  }

  function handleKey(event) {
    var mods = Model.maskFromQt(event.modifiers)
    if (root.choosingLayout) { root.chooserKey(event); return }
    if (root.showWelcome && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) { root.startFilePick(); return }
    if (event.key === Qt.Key_Q && mods === Model.MOD_SUPER) { root.dismiss(); return }
    if (root.isModifierKey(event)) {
      if (!event.isAutoRepeat) root.noteModifier(event, true)
      root.heldMods = root.heldFrom(event, true)
      // SUPER on its own starts a fresh look: the old selection goes, and
      // the held-modifier preview takes over.
      if (root.mode === "" && root.heldMods === Model.MOD_SUPER && !event.isAutoRepeat) root.clearSelection()
      return
    }
    if (root.listMode) { root.listKey(event, mods); return }
    if (root.mode === "trainer") { root.trainerKey(event, mods); return }
    if (event.key === Qt.Key_Escape && !mods) { root.dismiss(); return }
    // Tapping /, t, u or a twice quickly opens search, the trainer, the not
    // mapped list or steps aside. The first tap is still an ordinary lookup.
    var tap = event.text
    if ((tap === "/" || tap === "t" || tap === "u" || tap === "a") && !event.isAutoRepeat && !(mods & (Model.MOD_CTRL | Model.MOD_ALT | Model.MOD_SUPER))) {
      var now = Date.now()
      if (tap === root.lastTapText && now - root.lastSlashAt < 450) {
        root.lastTapText = ""
        // The first tap looked up its own key; put back what was shown.
        if (root.beforeTap) {
          if (root.beforeTap.layer >= 0 && root.beforeTap.layer !== root.layerIndex) root.layerIndex = root.beforeTap.layer
          root.selection = root.beforeTap.selection
          root.rebuildList()
          root.updateModHighlight()
        }
        if (tap === "/") root.startSearch()
        else if (tap === "t") root.startTrainer()
        else if (tap === "a") root.stepAside()
        else root.startUnmapped()
        return
      }
      root.lastTapText = tap
      root.lastSlashAt = now
      root.beforeTap = { selection: root.selection, layer: root.layerIndex }
    }
    if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && (mods & Model.MOD_CTRL)) {
      root.cycleBoard(event.key === Qt.Key_Backtab || (mods & Model.MOD_SHIFT) ? -1 : 1)
      return
    }
    if (event.key === Qt.Key_Backtab) { root.stepLayer(-1); return }
    if (event.key === Qt.Key_Tab && !mods) { root.stepLayer(1); return }
    if (event.key === Qt.Key_Tab && mods === Model.MOD_SHIFT) { root.stepLayer(-1); return }
    if (event.isAutoRepeat) return
    root.heldMods = mods
    root.lookupPress(Model.canonicalFromQt(event.key, event.nativeScanCode), mods, event.nativeScanCode)
  }

  // ---------------------------------------------------------- custom file

  // Standard keyboards first: most people don't have a custom one.
  readonly property var chooserTypes: {
    var standard = [], zmk = []
    root.layoutIds.forEach(function(id) {
      var l = root.layouts[id]
      if (l) (l.kind === "standard" ? standard : zmk).push(id)
    })
    function byName(a, b) { return root.layouts[a].name.localeCompare(root.layouts[b].name) }
    return standard.sort(byName).concat(zmk.sort(byName))
  }
  readonly property var xkbMatches: {
    var f = root.xkbFilter.toLowerCase()
    if (!f) return root.xkbLayouts
    return root.xkbLayouts.filter(function(l) {
      return l.description.toLowerCase().indexOf(f) >= 0 || l.layout === f || (l.layout + " " + l.variant).indexOf(f) === 0
    })
  }

  function startFilePick() {
    if (!root.layoutIds.length) return
    root.chooserStep = "type"
    root.layoutCursor = Math.max(0, root.chooserTypes.indexOf(root.board ? root.board.layout : "ansi-full"))
    root.choosingLayout = true
    if (!root.xkbLayouts.length) xkbListProc.running = true
  }

  function chooseType(layoutId) {
    var l = root.layouts[layoutId]
    if (!l) return
    if (l.kind !== "standard") { root.pickFile(layoutId); return }
    root.chooserLayout = layoutId
    root.chooserStep = "xkb"
    root.xkbFilter = ""
    root.xkbCursor = root.xkbIndexOf(root.board && root.board.kind === "standard" ? root.board.xkb : root.osLayout.layout,
                                     root.board && root.board.kind === "standard" ? root.board.variant : root.osLayout.variant)
    Qt.callLater(function() { xkbList.positionViewAtIndex(root.xkbCursor, ListView.Center) })
  }

  function xkbIndexOf(layout, variant) {
    var list = root.xkbMatches
    for (var i = 0; i < list.length; i++) if (list[i].layout === layout && list[i].variant === (variant || "")) return i
    return 0
  }

  function skipSetup() {
    root.saveState({ setupDone: true })
  }

  function chooseXkb(entry) {
    if (!entry) return
    root.choosingLayout = false
    root.saveState({ standard: { layout: root.chooserLayout, xkb: entry.layout, variant: entry.variant, name: entry.layout + (entry.variant ? " " + entry.variant : ""), description: entry.description }, board: "std" })
    var cache = {}
    for (var k in root.keymapCache) if (k !== "std") cache[k] = root.keymapCache[k]
    root.keymapCache = cache
    root.manualBoardId = "std"
    root.layerIndex = -1
    root.boardId = ""
    root.selectBoard("std")
  }

  function chooserKey(event) {
    var types = root.chooserTypes
    if (event.key === Qt.Key_Escape) { root.choosingLayout = false; return }
    if (root.chooserStep === "type") {
      if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) root.layoutCursor = (root.layoutCursor + 1) % types.length
      else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) root.layoutCursor = (root.layoutCursor - 1 + types.length) % types.length
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.chooseType(types[root.layoutCursor])
      return
    }
    var list = root.xkbMatches
    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) root.xkbCursor = Math.min(list.length - 1, root.xkbCursor + 1)
    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) root.xkbCursor = Math.max(0, root.xkbCursor - 1)
    else if (event.key === Qt.Key_PageDown) root.xkbCursor = Math.min(list.length - 1, root.xkbCursor + 10)
    else if (event.key === Qt.Key_PageUp) root.xkbCursor = Math.max(0, root.xkbCursor - 10)
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.chooseXkb(list[root.xkbCursor]); return }
    else if (event.key === Qt.Key_Backspace) {
      if (root.xkbFilter) { root.xkbFilter = root.xkbFilter.slice(0, -1); root.xkbCursor = 0 }
      else root.chooserStep = "type"
    } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32) {
      root.xkbFilter += event.text
      root.xkbCursor = 0
    }
    xkbList.positionViewAtIndex(root.xkbCursor, ListView.Contain)
  }

  function pickFile(layoutId) {
    root.choosingLayout = false
    root.dismiss()
    Quickshell.execDetached([root.helper, "pick", layoutId])
  }

  function reloadCustom() {
    reloadProc.running = true
  }

  // ------------------------------------------------------------- sources

  FileView {
    id: settingsFile
    path: root.configPath
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.settings = JSON.parse(text()) || {} } catch (e) { root.settings = {} }
      root.keymapCache = ({})
      if (root.opened) root.pickBoard()
    }
    onLoadFailed: root.settings = ({})
  }

  FileView {
    id: stateFile
    path: root.stateDir + "/state.json"
    printErrors: false
    onLoaded: {
      try { root.savedState = JSON.parse(text()) || {} } catch (e) { root.savedState = {} }
      if (root.opened) root.pickBoard()
    }
    onLoadFailed: root.savedState = ({})
  }

  FileView {
    path: "/etc/hostname"
    printErrors: false
    onLoaded: root.hostname = text().trim()
  }

  FileView {
    id: themeFile
    path: root.themePath
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: { root.themeColors = Model.parseThemeColors(text()); root.rebuild() }
  }

  Process {
    id: stateWriter
    onExited: root.writeState()
  }

  Process {
    id: osLayoutProc
    command: ["hyprctl", "devices", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var kb = (JSON.parse(text).keyboards || []).filter(function(k) { return k.main })[0]
          if (!kb) return
          var layout = String(kb.layout || "us").split(",")[0]
          var variant = String(kb.variant || "").split(",")[0]
          if (layout !== root.osLayout.layout || variant !== root.osLayout.variant) root.osLayout = { layout: layout, variant: variant }
        } catch (e) {}
      }
    }
  }

  Process {
    id: stockProc
    // jis.lua only applies to Japanese keyboards. Web app binds live in
    // the file for this machine's region, as in Omarchy's o.region().
    command: ["sh", "-c", 'd=/usr/share/omarchy/default/hypr/bindings; for f in "$d"/*.lua; do [ "${f##*/}" = jis.lua ] || cat "$f"; done; '
                        + 'r=$(head -n1 "${OMARCHY_REGION_FILE:-/etc/omarchy/region}" 2>/dev/null); cat "$d/regions/${r:-global}.lua" 2>/dev/null; true']
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.stockBinds = Model.parseStockBinds(text) }
  }

  Process {
    id: xkbListProc
    command: ["xkbcli", "list"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.xkbLayouts = Model.parseXkbList(text) }
  }

  Process {
    id: bindsProc
    command: ["hyprctl", "binds", "-j"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.setBinds(text) }
  }

  Process {
    id: layoutsProc
    command: ["sh", "-c", 'for f in "$1"/layouts/*.json; do cat "$f"; printf "\\036"; done', "sh", root.pluginDir]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var found = {}
        var ids = []
        String(text).split("\u001e").forEach(function(chunk) {
          if (!chunk.trim()) return
          try {
            var l = JSON.parse(chunk)
            if (l && l.id && Array.isArray(l.keys)) { found[l.id] = l; ids.push(l.id) }
          } catch (e) {}
        })
        root.layouts = found
        root.layoutIds = ids
        var cached = root.board ? root.keymapCache[root.board.id] : ""
        if (cached) root.applyKeymapText(cached)
        else root.rebuild()
      }
    }
  }

  Process {
    id: keymapProc
    property string boardId: ""
    stdout: StdioCollector { id: keymapOut; waitForEnd: true }
    stderr: StdioCollector { id: keymapErr; waitForEnd: true }
    onExited: function(exitCode) { root.keymapRead(keymapProc.boardId, exitCode, String(keymapOut.text || ""), String(keymapErr.text || "")) }
  }

  Process {
    id: fetchProc
    property string boardId: ""
    onExited: if (root.opened && fetchProc.boardId === root.boardId) root.loadKeymap(false)
  }

  Process {
    id: reloadProc
    command: [root.helper, "reload"]
    onExited: function(exitCode) {
      var cache = {}
      for (var k in root.keymapCache) if (k !== "custom") cache[k] = root.keymapCache[k]
      root.keymapCache = cache
      root.loadKeymap(false)
    }
  }

  // ------------------------------------------------------------------- UI

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-key-visual"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.aside ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    // Aside, only the corner card takes clicks; the rest reaches the desktop.
    mask: Region { item: root.aside ? asideArea : null }

    Rectangle {
      anchors.fill: parent
      color: root.scrim
      opacity: root.aside ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; enabled: !root.aside; onClicked: root.dismiss() }

    // Where the card sits while stepped aside: the card scaled down in the
    // bottom right corner, with the hint above it.
    readonly property real asideScale: 0.4
    Item {
      id: asideArea
      readonly property real margin: Style.gapsOut * 3
      width: card.width * panel.asideScale
      height: card.height * panel.asideScale + asideHint.height + Style.spacing.md
      x: panel.width - width - margin
      y: panel.height - height - margin
    }

    BorderSurface {
      id: card
      width: Math.min(Style.space(1760), panel.width - Style.gapsOut * 8)
      // Grows to fit the keyboard, so there is no dead space under it.
      readonly property real wantUnit: Math.min((width - root.pad * 2) * 0.66 / (root.bounds.width + 0.2), Style.space(96))
      readonly property real wantHeight: root.pad * 2 + header.height + Style.spacing.huge * 2 + Style.spacing.lg
        + (root.bounds.height + 0.2) * wantUnit + legend.height + footer.height + Style.spacing.huge
      height: Math.min(panel.height - Style.gapsOut * 8, Math.max(Style.space(520), wantHeight))
      anchors.centerIn: parent
      radius: root.cornerRadius
      transform: [
        Scale {
          origin.x: card.width / 2
          origin.y: card.height / 2
          xScale: cardMotion.scale
          yScale: cardMotion.scale
        },
        Translate { x: cardMotion.dx; y: cardMotion.dy }
      ]
      QtObject {
        id: cardMotion
        property real scale: root.aside ? panel.asideScale : 1
        property real dx: root.aside ? asideArea.x + asideArea.width / 2 - panel.width / 2 : 0
        property real dy: root.aside ? asideArea.y + asideArea.height - card.height * panel.asideScale / 2 - panel.height / 2 : 0
        Behavior on scale { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        Behavior on dx { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        Behavior on dy { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      }
      color: root.background
      borderSpec: root.borderSpec
      padding: root.pad

      MouseArea { anchors.fill: parent; onClicked: keyCatcher.forceActiveFocus() }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) { root.handleKey(event); event.accepted = true }
        Keys.onReleased: function(event) {
          if (root.isModifierKey(event) && !event.isAutoRepeat) {
            root.noteModifier(event, false)
            root.heldMods = root.heldFrom(event, false)
          }
          event.accepted = true
        }
      }

      Item {
        id: content
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset

        // ---------------------------------------------------------- header
        Item {
          id: header
          z: 10
          anchors { left: parent.left; right: parent.right; top: parent.top }
          height: Style.spacing.controlHeight + Style.space(4)

          Row {
            id: titleRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.lg
            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: "󰌌"
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }
            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }
          }

          Row {
            id: layerTabs
            anchors.left: titleRow.right
            anchors.leftMargin: Style.spacing.huge * 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.sm
            Repeater {
              model: root.ready ? root.visibleLayers : []
              Pill {
                required property var modelData
                text: root.keymap.layers[modelData].label.replace(/_/g, " ")
                active: modelData === root.layerIndex
                onClicked: { root.selection = null; root.layerIndex = modelData; root.rebuildList() }
              }
            }
          }

          Row {
            id: headerButtons
            // Icons only when the labels would run into the layer tabs.
            readonly property bool compact: header.width - layerTabs.x - layerTabs.width - Style.spacing.huge * 2 < fullWidth
            readonly property real fullWidth: {
              var w = 0, n = 0
              for (var i = 0; i < children.length; i++) {
                var c = children[i]
                if (c.visible && c.fullWidth !== undefined) { w += c.fullWidth; n++ }
              }
              return w + Math.max(0, n - 1) * spacing
            }
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.sm
            Repeater {
              model: root.boards
              Pill {
                required property var modelData
                text: modelData.name
                icon: modelData.kind === "file" ? "󰈔" : (modelData.kind === "standard" ? "󰌓" : "󰌌")
                active: modelData.id === root.boardId
                onClicked: { root.manualBoardId = modelData.id; root.selectBoard(modelData.id); root.saveState({ board: modelData.id }) }
              }
            }
            Pill {
                compact: headerButtons.compact
              visible: root.board && root.board.kind === "file"
              icon: "󰑓"
              text: ""
              tooltip: strings.t("reload")
              onClicked: root.reloadCustom()
            }
            Pill {
                compact: headerButtons.compact
              icon: "󰐊"
              text: strings.t("tryBinds")
              subtle: true
              tooltip: strings.t("tryTooltip")
              onClicked: root.stepAside()
            }
            Pill {
                compact: headerButtons.compact
              icon: "󰑴"
              text: strings.t("trainer")
              subtle: true
              active: root.mode === "trainer"
              tooltip: strings.t("trainerTooltip")
              onClicked: root.mode === "trainer" ? root.stopMode(false) : root.startTrainer()
            }
            Pill {
                compact: headerButtons.compact
              icon: "󰌐"
              text: strings.t("unmapped")
              subtle: true
              active: root.mode === "unmapped"
              tooltip: strings.t("unmappedTooltip")
              onClicked: root.mode === "unmapped" ? root.stopMode(false) : root.startUnmapped()
            }
            Pill {
                compact: headerButtons.compact
              visible: !!root.keymap && !root.keymap.standard
              icon: root.showBothTwins ? "󰘽" : "󰥔"
              text: strings.t("keyDecision").arg(root.showBothTwins ? strings.t("twinBoth") : strings.t("twinTiming"))
              subtle: true
              tooltip: strings.t("twinTooltip")
              onClicked: root.setTwinMode(root.showBothTwins ? "guess" : "both")
            }
            Pill {
                compact: headerButtons.compact
              text: strings.t("otherKeyboard")
              icon: "󰌓"
              subtle: true
              active: root.choosingLayout
              onClicked: root.startFilePick()
            }
          }
        }

        // -------------------------------------------------------- keyboard
        Item {
          id: boardArea
          anchors { left: parent.left; top: header.bottom; bottom: footer.top; topMargin: Style.spacing.huge; bottomMargin: Style.spacing.lg }
          width: parent.width * 0.66

          readonly property real unit: root.ready
            ? Math.min(width / (root.bounds.width + 0.2), (height - legend.height - Style.spacing.huge) / (root.bounds.height + 0.2))
            : 60

          MouseArea {
            anchors.fill: parent
            onClicked: { root.clearSelection(); keyCatcher.forceActiveFocus() }
          }

          Item {
            id: keyboard
            width: root.bounds.width * boardArea.unit
            height: root.bounds.height * boardArea.unit
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(0, (parent.height - legend.height - Style.spacing.huge - height) / 2)
            visible: root.ready

            Repeater {
              model: root.ready ? root.keys : []
              KeyCap {
                required property var modelData
                required property int index
                info: modelData
                geom: root.layout.keys[index] || ({ x: 0, y: 0, w: 1, h: 1, r: 0, rx: 0, ry: 0 })
                unit: boardArea.unit
                originX: root.bounds.x
                originY: root.bounds.y
                comboColors: root.comboColors
                foreground: root.foreground
                background: root.background
                fontFamily: root.fontFamily
                previewMask: root.heldMods && !root.selection ? root.heldMods : -1
                modTint: root.modHighlight[index] || ""
                selected: !!root.selection && root.selection.positions.indexOf(index) >= 0
                faded: !!root.selection && root.selection.positions.length > 0 && root.selection.positions.indexOf(index) < 0 && !root.modHighlight[index]
                plain: root.mode === "trainer"
                onPicked: {
                  if (modelData.kind !== "key" || root.mode === "trainer") return
                  if (root.mode !== "") root.stopMode(false)
                  root.lookup(modelData.key, -1, modelData.code, index)
                }
                onHoverChanged: function(inside) {
                  if (inside) root.hoverPosition = index
                  else if (root.hoverPosition === index) root.hoverPosition = -1
                }
              }
            }
          }

          Flow {
            id: legend
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: Style.spacing.lg
            visible: root.ready
            Repeater {
              model: root.allCombos
              Row {
                required property var modelData
                spacing: Style.spacing.sm
                opacity: !root.heldMods || root.heldMods === modelData ? 1 : 0.3
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(10); height: width; radius: width / 2
                  color: root.comboColors[modelData] || root.foreground
                }
                Text {
                  textFormat: Text.PlainText
                  text: Model.modsLabel(modelData)
                  color: root.foreground
                  opacity: 0.8
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
            }
            Row {
              spacing: Style.spacing.sm
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(10); height: width; radius: Style.space(2)
                color: "transparent"
                border.width: 1
                border.color: Util.alpha(root.foreground, 0.5)
              }
              Text {
                textFormat: Text.PlainText
                text: strings.t("legendFree")
                color: root.foreground
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
            }
          }

          // Empty and error states.
          Column {
            anchors.centerIn: parent
            width: parent.width * 0.8
            spacing: Style.spacing.lg
            visible: !root.ready
            Text {
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: root.loadError || root.keyCountError ? "󰌐" : (root.loading ? "󰔟" : "󰌌")
              color: root.loadError || root.keyCountError ? Commons.Color.urgent : root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge * 1.6
            }
            Text {
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.Wrap
              text: root.loadError || root.keyCountError || (root.loading || (root.board && !root.layout) ? strings.t("loading") : strings.t("noBoards"))
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
            }
            Text {
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.Wrap
              visible: !root.board && !root.loading
              text: strings.t("noBoardsHint")
              color: root.foreground
              opacity: 0.6
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }
          }
        }

        // ---------------------------------------------------------- list
        Rectangle {
          id: side
          anchors { right: parent.right; top: header.bottom; bottom: footer.top; topMargin: Style.spacing.huge; bottomMargin: Style.spacing.lg }
          anchors.left: boardArea.right
          anchors.leftMargin: Style.spacing.huge
          radius: Math.max(root.cornerRadius, Style.space(6))
          color: Util.alpha(root.foreground, 0.035)
          border.width: 1
          border.color: Util.alpha(root.foreground, 0.08)
          clip: true

          // Selected combo, big.
          Rectangle {
            id: detail
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Style.spacing.lg }
            height: (root.mode === "trainer" ? trainerColumn.implicitHeight : detailColumn.implicitHeight) + Style.spacing.xxl * 2
            radius: Math.max(root.cornerRadius, Style.space(5))
            readonly property string tint: root.mode === "trainer" ? (root.trainerState === "right" ? String(root.themeColors.green || root.accent)
                                                                       : root.trainerState === "wrong" ? String(Commons.Color.urgent) : String(root.accent))
              : !root.selection ? String(root.foreground)
              : root.selection.mods < 0 ? String(root.accent)
              : root.selection.binds.length ? (root.comboColors[root.selection.mods] || String(root.accent)) : String(root.foreground)
            readonly property bool strong: !!root.selection || root.mode === "trainer"
            color: Util.alpha(tint, strong ? 0.12 : 0.04)
            border.width: 1
            border.color: Util.alpha(tint, strong ? 0.5 : 0.1)

            Column {
              id: trainerColumn
              visible: root.mode === "trainer"
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl; rightMargin: Style.spacing.xxl }
              spacing: Style.spacing.sm
              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: strings.t("trainerScore").arg(Commons.I18n.formatNumber(root.trainerScore)).arg(Commons.I18n.formatNumber(Math.max(0, root.trainerAsked - (root.trainerState === "right" || root.trainerState === "shown" ? 0 : 1))))
                color: detail.tint
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.trainerQuestion ? root.trainerQuestion.description : ""
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.trainerState === "right" ? strings.t("trainerRight").arg(root.selection ? root.selection.combo : "")
                    : root.trainerState === "shown" ? strings.t("trainerShown").arg(root.selection ? root.selection.combo : "")
                    : root.trainerState === "wrong" ? root.trainerNote
                    : strings.t("trainerAsk")
                color: root.trainerState === "ask" ? root.foreground : detail.tint
                opacity: root.trainerState === "ask" ? 0.55 : 1
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                visible: text.length > 0 && (root.trainerState === "right" || root.trainerState === "shown")
                text: root.trainerAlso ? strings.t("trainerAlso").arg(root.trainerAlso) : ""
                color: root.foreground
                opacity: 0.7
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Behavior on color { ColorAnimation { duration: Style.duration(110) } }

            Column {
              id: detailColumn
              visible: root.mode !== "trainer"
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl; rightMargin: Style.spacing.xxl }
              spacing: Style.spacing.sm
              Text {
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                text: root.selection ? root.selection.combo
                    : (root.heldMods ? Model.modsLabel(root.heldMods) + " + …" : strings.t("pressAny"))
                color: root.selection && (root.selection.binds.length || root.selection.mods < 0) ? detail.tint : root.foreground
                opacity: root.selection || root.heldMods ? 1 : 0.55
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
                font.bold: !!root.selection
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                visible: text.length > 0
                text: root.selection && root.selection.alias ? strings.t("sameAs").arg(root.selection.alias) : ""
                color: root.foreground
                opacity: 0.5
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                visible: text.length > 0
                readonly property var twin: root.selection ? root.selection.twin : null
                text: !twin ? "" : (twin.sameLayer ? strings.t("twinHere").arg(twin.combo)
                                                   : strings.t("twinOther").arg(twin.combo).arg(root.keymap.layers[twin.layer].label.replace(/_/g, " ")))
                color: root.accent
                opacity: 0.85
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                MouseArea {
                  anchors.fill: parent
                  enabled: !!parent.twin && !parent.twin.sameLayer
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { var t = parent.twin; root.layerIndex = t.layer; root.selection = null; root.rebuildList(); root.updateModHighlight() }
                }
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                visible: text.length > 0
                text: root.selection && root.selection.note ? root.selection.note : ""
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Repeater {
                model: root.selection ? root.selection.binds : []
                Text {
                  required property var modelData
                  textFormat: Text.PlainText
                  width: detailColumn.width
                  wrapMode: Text.Wrap
                  text: modelData.description
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                }
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                visible: !!root.selection && root.selection.mods >= 0 && root.selection.binds.length === 0
                text: root.selection ? (root.selection.onBoard ? strings.t("free").arg(root.selection.combo)
                                                               : strings.t("notOnShownLayers").arg(root.selection.label)) : ""
                color: root.foreground
                opacity: 0.75
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                visible: !root.selection && !root.heldMods
                text: strings.tn("binds", root.binds.length).arg(Commons.I18n.formatNumber(root.binds.length))
                color: root.foreground
                opacity: 0.45
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
            }
          }

          Rectangle {
            id: searchBar
            visible: root.searching
            anchors { left: parent.left; right: parent.right; top: detail.bottom; margins: Style.spacing.lg; topMargin: Style.spacing.md }
            height: Style.spacing.controlHeight + Style.space(6)
            radius: height / 2
            color: Util.alpha(root.accent, 0.08)
            border.width: 1
            border.color: Util.alpha(root.accent, 0.6)
            Row {
              anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl }
              spacing: Style.spacing.md
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: ""
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
              }
              Text {
                id: searchShown
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: root.searchText || strings.t("searchPlaceholder")
                color: root.foreground
                opacity: root.searchText ? 1 : 0.45
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, Style.space(2)); height: Style.font.body * 1.2
                color: root.accent
                // A caret blinks at a constant rate; with animations off it
                // just stays on.
                SequentialAnimation on opacity {
                  running: root.searching && Style.duration(530) > 0
                  loops: Animation.Infinite
                  NumberAnimation { from: 1; to: 0; duration: Style.duration(530); easing.type: Easing.Linear }
                  NumberAnimation { from: 0; to: 1; duration: Style.duration(530); easing.type: Easing.Linear }
                }
              }
            }
          }

          ListView {
            id: bindList
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Style.spacing.lg; topMargin: Style.spacing.md }
            anchors.top: root.searching ? searchBar.bottom : detail.bottom
            clip: true
            model: root.listRows
            boundsBehavior: Flickable.StopAtBounds
            spacing: Style.space(1)
            highlightMoveDuration: 0
            reuseItems: true

            delegate: Item {
              id: row
              required property var modelData
              required property int index
              width: bindList.width
              height: modelData.type === "header" ? Style.font.title + Style.spacing.huge * 1.6
                    : Math.max(Style.spacing.popupRowHeight, rowText.implicitHeight + Style.spacing.md * 2, comboCol.implicitHeight + Style.spacing.md * 2)
              readonly property bool isBind: modelData.type === "bind"
              readonly property string tint: isBind ? (root.comboColors[modelData.mods] || String(root.foreground)) : String(root.foreground)
              readonly property bool picked: isBind && root.isPicked(modelData.bind)
              readonly property bool cursor: root.listMode && index === root.listCursor
              readonly property bool hoveredKey: isBind && modelData.position >= 0 && modelData.position === root.hoverPosition

              Rectangle {
                anchors.fill: parent
                radius: Math.max(root.cornerRadius, Style.space(4))
                visible: row.isBind
                color: row.picked || row.cursor ? Util.alpha(row.tint, 0.24) : (row.hoveredKey || rowMouse.containsMouse ? Util.alpha(row.tint, 0.09) : "transparent")
                border.width: row.picked || row.cursor ? 1 : 0
                border.color: Util.alpha(row.tint, 0.85)
              }

              Text {
                textFormat: Text.PlainText
                visible: row.modelData.type !== "bind"
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Style.spacing.sm; leftMargin: Style.spacing.md }
                text: row.modelData.text || ""
                color: row.modelData.type === "header" ? root.accent : root.foreground
                opacity: row.modelData.type === "header" ? 0.9 : 0.5
                font.family: root.fontFamily
                font.pixelSize: row.modelData.type === "header" ? Style.font.subtitle : Style.font.body
                font.bold: row.modelData.type === "header"
                font.capitalization: row.modelData.type === "header" ? Font.AllUppercase : Font.MixedCase
                font.letterSpacing: row.modelData.type === "header" ? 1 : 0
              }

              Row {
                visible: row.isBind
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.md; rightMargin: Style.spacing.md }
                spacing: Style.spacing.lg
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(4); height: Style.font.title; radius: width / 2
                  color: row.tint
                }
                Column {
                  id: comboCol
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(Math.max(comboText.implicitWidth, aliasText.visible ? aliasText.implicitWidth : 0), bindList.width * 0.46)
                  Text {
                    id: comboText
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.modelData.combo || ""
                    color: row.tint
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }
                  Text {
                    id: aliasText
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    visible: !!row.modelData.alias
                    text: row.modelData.alias ? "= " + row.modelData.alias : ""
                    color: root.foreground
                    opacity: 0.45
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }
                Text {
                  id: rowText
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width - comboCol.width - Style.space(4) - Style.spacing.lg * 2
                  wrapMode: Text.Wrap
                  maximumLineCount: 2
                  elide: Text.ElideRight
                  text: row.modelData.description || ""
                  color: root.foreground
                  opacity: 0.85
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                enabled: row.isBind
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (root.mode === "trainer") return
                  if (root.listMode) { root.listCursor = row.index; root.showCursor() }
                  else root.lookup(row.modelData.key, row.modelData.mods, row.modelData.code, row.modelData.position)
                }
              }
            }
          }
        }

        // ---------------------------------------------------------- footer
        Row {
          id: footer
          anchors { left: parent.left; bottom: parent.bottom }
          height: Style.font.body + Style.spacing.md * 2
          spacing: Style.spacing.huge * 1.5
          Repeater {
            model: root.searching ? [
              { k: "↑ ↓", t: strings.t("hintMove") },
              { k: "Enter", t: strings.t("hintKeep") },
              { k: "Esc", t: strings.t("hintEndSearch") }
            ] : root.mode === "unmapped" ? [
              { k: "↑ ↓", t: strings.t("hintMove") },
              { k: "Esc", t: strings.t("hintBack") }
            ] : root.mode === "trainer" ? [
              { k: "⌨", t: strings.t("hintAnswer") },
              { k: "Enter", t: strings.t("hintShowNext") },
              { k: "Tab", t: strings.t("hintLayers") },
              { k: "Esc", t: strings.t("hintEndTrainer") }
            ] : [
              { k: "Tab", t: strings.t("hintLayers") },
              { k: "/ /", t: strings.t("hintSearch") },
              { k: "t t", t: strings.t("hintTrainer") },
              { k: "u u", t: strings.t("hintUnmapped") },
              { k: "a a", t: strings.t("hintAside") },
              { k: "⌨", t: strings.t("hintPress") },
              { k: "Esc", t: strings.t("hintClose") }
            ]
            Row {
              required property var modelData
              spacing: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: keyHint.implicitWidth + Style.spacing.lg * 2
                height: keyHint.implicitHeight + Style.spacing.xs * 2
                radius: Style.space(4)
                color: Util.alpha(root.foreground, 0.07)
                border.width: 1
                border.color: Util.alpha(root.foreground, 0.15)
                Text {
                  id: keyHint
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: parent.parent.modelData.k
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: parent.modelData.t
                color: root.foreground
                opacity: 0.55
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors { right: parent.right; verticalCenter: footer.verticalCenter }
          visible: !!root.board
          text: !root.board ? "" : (root.board.kind === "git" ? root.board.branch
                                 : root.board.kind === "standard" ? (root.board.description || root.board.xkb + (root.board.variant ? " (" + root.board.variant + ")" : ""))
                                 : (root.board.source || "")) + (root.layout ? "  ·  " + root.layout.name : "")
          color: root.foreground
          opacity: 0.4
          elide: Text.ElideLeft
          width: Math.min(implicitWidth, parent.width - footer.width - Style.spacing.huge)
          horizontalAlignment: Text.AlignRight
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        // ------------------------------------------------- first run
        Rectangle {
          anchors.fill: parent
          visible: root.showWelcome && root.opened
          color: Util.alpha(root.background, 0.78)
          radius: root.cornerRadius
          MouseArea { anchors.fill: parent }

          Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.6, Style.space(520))
            height: welcome.implicitHeight + Style.spacing.huge * 2
            radius: Math.max(root.cornerRadius, Style.space(6))
            color: root.background
            border.width: 1
            border.color: Util.alpha(root.accent, 0.6)

            Column {
              id: welcome
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Style.spacing.huge }
              spacing: Style.spacing.lg
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: strings.t("welcomeTitle")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: strings.t("welcomeIntro")
                color: root.foreground
                opacity: 0.7
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Repeater {
                model: [strings.t("welcomeStep1"), strings.t("welcomeStep2"), strings.t("welcomeStep3")]
                Row {
                  required property var modelData
                  required property int index
                  width: welcome.width
                  spacing: Style.spacing.lg
                  Rectangle {
                    width: Style.font.title * 1.5; height: width; radius: width / 2
                    color: Util.alpha(root.accent, 0.16)
                    border.width: 1
                    border.color: Util.alpha(root.accent, 0.7)
                    Text {
                      textFormat: Text.PlainText
                      anchors.centerIn: parent
                      text: Commons.I18n.formatNumber(parent.parent.index + 1)
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    width: welcome.width - Style.font.title * 1.5 - Style.spacing.lg
                    wrapMode: Text.Wrap
                    text: parent.modelData
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
              Item { width: 1; height: Style.spacing.sm }
              Row {
                spacing: Style.spacing.md
                Pill {
                  text: strings.t("welcomeChoose")
                  icon: "󰌓"
                  active: true
                  onClicked: root.startFilePick()
                }
                Pill {
                  text: strings.t("welcomeKeep")
                  subtle: true
                  onClicked: root.skipSetup()
                }
              }
            }
          }
        }

        // ------------------------------------------------ layout chooser
        Rectangle {
          anchors.fill: parent
          visible: root.choosingLayout
          color: Util.alpha(root.background, 0.82)
          radius: root.cornerRadius
          MouseArea { anchors.fill: parent; onClicked: root.choosingLayout = false }

          Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.6, Style.space(440))
            height: chooser.implicitHeight + Style.spacing.huge * 2
            radius: Math.max(root.cornerRadius, Style.space(6))
            color: root.background
            border.width: 1
            border.color: Util.alpha(root.accent, 0.6)
            MouseArea { anchors.fill: parent }

            Column {
              id: chooser
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Style.spacing.huge }
              spacing: Style.spacing.md
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.chooserStep === "type" ? strings.t("stepType") : strings.t("stepXkb")
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.chooserStep === "type" ? strings.t("pickLayout") : strings.t("pickXkb")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.chooserStep === "type" ? strings.t("pickLayoutHint")
                    : strings.t("pickXkbHint").arg(root.layouts[root.chooserLayout] ? root.layouts[root.chooserLayout].name : "")
                color: root.foreground
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Item { width: 1; height: Style.spacing.sm }

              Repeater {
                model: root.chooserStep === "type" ? root.chooserTypes : []
                Column {
                  id: typeEntry
                  required property var modelData
                  required property int index
                  width: chooser.width
                  readonly property var info: root.layouts[modelData] || ({})
                  readonly property bool firstOfGroup: index === 0 || (root.layouts[root.chooserTypes[index - 1]] || {}).kind !== info.kind
                  Text {
                    textFormat: Text.PlainText
                    visible: typeEntry.firstOfGroup
                    topPadding: typeEntry.index === 0 ? 0 : Style.spacing.lg
                    bottomPadding: Style.spacing.sm
                    leftPadding: Style.spacing.md
                    text: typeEntry.info.kind === "standard" ? strings.t("standardGroup") : strings.t("zmkGroup")
                    color: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1
                  }
                  Rectangle {
                    width: chooser.width
                    height: Style.spacing.popupRowHeight
                    radius: Math.max(root.cornerRadius, Style.space(4))
                    readonly property bool current: typeEntry.index === root.layoutCursor
                    color: current ? Util.alpha(root.accent, 0.16) : (pickMouse.containsMouse ? Util.alpha(root.foreground, 0.06) : "transparent")
                    border.width: current ? 1 : 0
                    border.color: Util.alpha(root.accent, 0.6)
                    Text {
                      textFormat: Text.PlainText
                      anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl }
                      text: typeEntry.info.name || typeEntry.modelData
                      color: parent.current ? root.accent : root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.title
                    }
                    Text {
                      textFormat: Text.PlainText
                      anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Style.spacing.xxl }
                      text: typeEntry.info.keyCount ? strings.tn("keyCount", typeEntry.info.keyCount).arg(Commons.I18n.formatNumber(typeEntry.info.keyCount)) : ""
                      color: root.foreground
                      opacity: 0.5
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    MouseArea {
                      id: pickMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onContainsMouseChanged: if (containsMouse) root.layoutCursor = typeEntry.index
                      onClicked: root.chooseType(typeEntry.modelData)
                    }
                  }
                }
              }

              Rectangle {
                visible: root.chooserStep === "xkb"
                width: chooser.width
                height: Style.spacing.controlHeight + Style.space(6)
                radius: height / 2
                color: Util.alpha(root.accent, 0.08)
                border.width: 1
                border.color: Util.alpha(root.accent, 0.6)
                Text {
                  textFormat: Text.PlainText
                  anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl }
                  text: "  " + (root.xkbFilter || strings.t("xkbPlaceholder"))
                  color: root.foreground
                  opacity: root.xkbFilter ? 1 : 0.5
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                Text {
                  textFormat: Text.PlainText
                  anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Style.spacing.xxl }
                  text: Commons.I18n.formatNumber(root.xkbMatches.length)
                  color: root.foreground
                  opacity: 0.45
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              ListView {
                id: xkbList
                visible: root.chooserStep === "xkb"
                width: chooser.width
                height: visible ? Math.min(Style.space(420), card.height * 0.5) : 0
                clip: true
                model: root.chooserStep === "xkb" ? root.xkbMatches : []
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: root.xkbCursor
                highlightMoveDuration: 0
                delegate: Rectangle {
                  id: xkbRow
                  required property var modelData
                  required property int index
                  width: xkbList.width
                  height: Style.spacing.popupRowHeight
                  radius: Math.max(root.cornerRadius, Style.space(4))
                  readonly property bool current: index === root.xkbCursor
                  readonly property bool isOs: modelData.layout === root.osLayout.layout && modelData.variant === root.osLayout.variant
                  color: current ? Util.alpha(root.accent, 0.16) : (xkbMouse.containsMouse ? Util.alpha(root.foreground, 0.06) : "transparent")
                  border.width: current ? 1 : 0
                  border.color: Util.alpha(root.accent, 0.6)
                  Text {
                    textFormat: Text.PlainText
                    anchors { left: parent.left; right: xkbCode.left; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.xxl; rightMargin: Style.spacing.lg }
                    elide: Text.ElideRight
                    text: xkbRow.modelData.description + (xkbRow.isOs ? "  ·  " + strings.t("thisPc") : "")
                    color: xkbRow.current ? root.accent : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    id: xkbCode
                    textFormat: Text.PlainText
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Style.spacing.xxl }
                    text: xkbRow.modelData.layout + (xkbRow.modelData.variant ? " " + xkbRow.modelData.variant : "")
                    color: root.foreground
                    opacity: 0.45
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  MouseArea {
                    id: xkbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.chooseXkb(xkbRow.modelData)
                  }
                }
              }
            }
          }
        }
      }
    }

    // Clicking the small card comes back too.
    MouseArea {
      x: asideArea.x
      y: asideArea.y + asideHint.height + Style.spacing.md
      width: asideArea.width
      height: asideArea.height - asideHint.height - Style.spacing.md
      visible: root.aside
      cursorShape: Qt.PointingHandCursor
      onClicked: root.comeBack()
    }

    Rectangle {
      id: asideHint
      x: asideArea.x + asideArea.width - width
      y: asideArea.y
      width: hintRow.implicitWidth + Style.spacing.xxl * 2
      height: hintRow.implicitHeight + Style.spacing.lg * 2
      radius: height / 2
      color: root.background
      border.width: 1
      border.color: Util.alpha(root.accent, 0.7)
      opacity: root.aside ? 1 : 0
      visible: opacity > 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
      Row {
        id: hintRow
        anchors.centerIn: parent
        spacing: Style.spacing.md
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: "󰐊"
          color: root.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: root.openCombo ? strings.t("asideHint").arg(root.openCombo) : strings.t("asideHintNoKey")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
    }

  }

  // Small rounded toggle used for layers, boards and actions.
  component Pill: Rectangle {
    id: pill
    property string text: ""
    property string icon: ""
    property string tooltip: ""
    property bool active: false
    property bool subtle: false
    property bool compact: false
    readonly property string tipText: tooltip || (compact ? text : "")
    readonly property real fullWidth: (icon ? iconLabel.implicitWidth : 0) + (icon && text ? pillRow.spacing : 0)
                                      + (text ? textLabel.implicitWidth : 0) + Style.spacing.controlPaddingX * 2
    signal clicked()
    height: Style.spacing.controlHeight
    width: pillRow.implicitWidth + Style.spacing.controlPaddingX * 2
    radius: height / 2
    color: active ? Util.alpha(root.accent, 0.18) : (pillMouse.containsMouse ? Util.alpha(root.foreground, 0.08) : (subtle ? "transparent" : Util.alpha(root.foreground, 0.035)))
    border.width: 1
    border.color: active ? Util.alpha(root.accent, 0.75) : Util.alpha(root.foreground, subtle ? 0.2 : 0.1)
    Behavior on color { ColorAnimation { duration: Style.duration(100) } }
    Row {
      id: pillRow
      anchors.centerIn: parent
      spacing: Style.spacing.md
      Text {
        id: iconLabel
        textFormat: Text.PlainText
        visible: pill.icon.length > 0
        anchors.verticalCenter: parent.verticalCenter
        text: pill.icon
        color: pill.active ? root.accent : root.foreground
        opacity: pill.active ? 1 : 0.7
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
      }
      Text {
        id: textLabel
        textFormat: Text.PlainText
        visible: pill.text.length > 0 && (!pill.compact || !pill.icon)
        anchors.verticalCenter: parent.verticalCenter
        text: pill.text
        color: pill.active ? root.accent : root.foreground
        opacity: pill.active ? 1 : 0.75
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: pill.active
      }
    }
    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.clicked()
      onContainsMouseChanged: if (containsMouse && pill.tipText) tipTimer.restart(); else { tipTimer.stop(); pill.tipShown = false }
    }
    property bool tipShown: false
    Timer { id: tipTimer; interval: 450; onTriggered: pill.tipShown = true }
    Rectangle {
      visible: pill.tipShown
      anchors { top: parent.bottom; right: parent.right; topMargin: Style.spacing.md }
      width: Math.min(tipText.implicitWidth, Style.space(340)) + Style.spacing.xxl * 2
      height: tipText.implicitHeight + Style.spacing.lg * 2
      radius: Math.max(root.cornerRadius, Style.space(4))
      color: root.background
      border.width: 1
      border.color: Util.alpha(root.accent, 0.6)
      Text {
        id: tipText
        textFormat: Text.PlainText
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Style.space(340))
        wrapMode: Text.Wrap
        text: pill.compact && pill.tooltip ? pill.text + ": " + pill.tooltip : pill.tipText
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }
}
