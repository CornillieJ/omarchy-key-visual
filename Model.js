// Pure logic for Key Visual: ZMK keymap parsing, key name mapping, matching
// Hyprland binds to physical keys and picking combo colours. Qt-free so it
// runs under node (tests/model.test.js).

var MOD_SHIFT = 1
var MOD_CTRL = 4
var MOD_ALT = 8
var MOD_SUPER = 64
var MOD_MASK = MOD_SHIFT | MOD_CTRL | MOD_ALT | MOD_SUPER

// ---------------------------------------------------------------- key names
//
// Keys are compared by "canonical" name: the lowercase X keysym a plain US
// layout produces for the unshifted key. Hyprland binds by keysym or XKB
// keycode, ZMK by HID usage, and Qt hands us the XKB keycode, so all three
// are folded into this one name.

var XKB_KEYCODES = {
  9: "escape", 10: "1", 11: "2", 12: "3", 13: "4", 14: "5", 15: "6", 16: "7", 17: "8", 18: "9", 19: "0",
  20: "minus", 21: "equal", 22: "backspace", 23: "tab",
  24: "q", 25: "w", 26: "e", 27: "r", 28: "t", 29: "y", 30: "u", 31: "i", 32: "o", 33: "p",
  34: "bracketleft", 35: "bracketright", 36: "return", 37: "control_l",
  38: "a", 39: "s", 40: "d", 41: "f", 42: "g", 43: "h", 44: "j", 45: "k", 46: "l",
  47: "semicolon", 48: "apostrophe", 49: "grave", 50: "shift_l", 51: "backslash",
  52: "z", 53: "x", 54: "c", 55: "v", 56: "b", 57: "n", 58: "m", 59: "comma", 60: "period", 61: "slash",
  62: "shift_r", 63: "kp_multiply", 64: "alt_l", 65: "space", 66: "caps_lock",
  67: "f1", 68: "f2", 69: "f3", 70: "f4", 71: "f5", 72: "f6", 73: "f7", 74: "f8", 75: "f9", 76: "f10",
  77: "num_lock", 78: "scroll_lock",
  79: "kp_7", 80: "kp_8", 81: "kp_9", 82: "kp_subtract", 83: "kp_4", 84: "kp_5", 85: "kp_6", 86: "kp_add",
  87: "kp_1", 88: "kp_2", 89: "kp_3", 90: "kp_0", 91: "kp_decimal",
  94: "less", 95: "f11", 96: "f12", 104: "kp_enter", 105: "control_r", 106: "kp_divide", 107: "print",
  108: "alt_r", 110: "home", 111: "up", 112: "prior", 113: "left", 114: "right", 115: "end", 116: "down",
  117: "next", 118: "insert", 119: "delete", 121: "xf86audiomute", 122: "xf86audiolowervolume",
  123: "xf86audioraisevolume", 127: "pause", 133: "super_l", 134: "super_r", 135: "menu",
  141: "xf86copy", 143: "xf86paste", 145: "xf86cut", 148: "xf86calculator",
  171: "xf86audionext", 172: "xf86audioplay", 173: "xf86audioprev", 174: "xf86audiostop",
  176: "xf86audiorewind", 209: "xf86audiopause", 216: "xf86audioforward",
  191: "f13", 192: "f14", 193: "f15", 194: "f16", 195: "f17", 196: "f18", 197: "f19", 198: "f20",
  199: "f21", 200: "f22", 201: "f23", 202: "f24",
  232: "xf86monbrightnessdown", 233: "xf86monbrightnessup"
}

var HYPR_ALIASES = {
  enter: "return", esc: "escape", page_up: "prior", pageup: "prior", page_down: "next", pagedown: "next",
  pgup: "prior", pgdn: "next", del: "delete", ins: "insert", bspc: "backspace", caps: "caps_lock",
  super: "super_l", ctrl: "control_l", control: "control_l", shift: "shift_l", alt: "alt_l",
  dot: "period", sys_req: "print", printscreen: "print", xf86audiomedia: "xf86audioplay"
}

// ZMK key names (with their aliases) to canonical names.
var ZMK_KEYS = (function() {
  var table = {}
  function add(names, canonical) { names.split(" ").forEach(function(n) { table[n] = canonical }) }
  "ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("").forEach(function(c) { add(c, c.toLowerCase()) })
  for (var d = 0; d <= 9; d++) add("N" + d + " NUMBER_" + d, String(d))
  for (var k = 0; k <= 9; k++) add("KP_N" + k + " KP_NUMBER_" + k, "kp_" + k)
  for (var f = 1; f <= 24; f++) add("F" + f, "f" + f)
  add("ENTER RET RETURN RETURN2 RET2", "return")
  add("ESCAPE ESC", "escape")
  add("BACKSPACE BSPC", "backspace")
  add("TAB", "tab")
  add("SPACE SPC", "space")
  add("MINUS", "minus")
  add("EQUAL", "equal")
  add("LEFT_BRACKET LBKT", "bracketleft")
  add("RIGHT_BRACKET RBKT", "bracketright")
  add("BACKSLASH BSLH NON_US_HASH NUHS", "backslash")
  add("NON_US_BACKSLASH NON_US_BSLH NUBS", "less")
  add("SEMICOLON SEMI", "semicolon")
  add("SINGLE_QUOTE SQT APOSTROPHE APOS", "apostrophe")
  add("GRAVE", "grave")
  add("COMMA", "comma")
  add("PERIOD DOT", "period")
  add("SLASH FSLH", "slash")
  add("CAPSLOCK CAPS CLCK LOCKING_CAPS LCAPS", "caps_lock")
  add("PRINTSCREEN PSCRN", "print")
  add("SCROLLLOCK SLCK", "scroll_lock")
  add("PAUSE_BREAK PAUSE", "pause")
  add("INSERT INS", "insert")
  add("HOME", "home")
  add("PAGE_UP PG_UP", "prior")
  add("DELETE DEL", "delete")
  add("END", "end")
  add("PAGE_DOWN PG_DN", "next")
  add("RIGHT RIGHT_ARROW RARW", "right")
  add("LEFT LEFT_ARROW LARW", "left")
  add("DOWN DOWN_ARROW DARW", "down")
  add("UP UP_ARROW UARW", "up")
  add("KP_NUMLOCK KP_NUM KP_NLCK", "num_lock")
  add("KP_SLASH KP_DIVIDE", "kp_divide")
  add("KP_ASTERISK KP_MULTIPLY", "kp_multiply")
  add("KP_MINUS KP_SUBTRACT", "kp_subtract")
  add("KP_PLUS", "kp_add")
  add("KP_ENTER", "kp_enter")
  add("KP_DOT", "kp_decimal")
  add("K_APPLICATION K_APP K_CONTEXT_MENU K_CMENU", "menu")
  add("C_VOLUME_UP C_VOL_UP K_VOLUME_UP K_VOL_UP K_VOLUME_UP2 K_VOL_UP2", "xf86audioraisevolume")
  add("C_VOLUME_DOWN C_VOL_DN K_VOLUME_DOWN K_VOL_DN K_VOLUME_DOWN2 K_VOL_DN2", "xf86audiolowervolume")
  add("C_MUTE K_MUTE K_MUTE2", "xf86audiomute")
  add("C_PLAY_PAUSE C_PP K_PLAY_PAUSE K_PP C_PLAY K_PLAY", "xf86audioplay")
  add("C_NEXT K_NEXT", "xf86audionext")
  add("C_PREVIOUS C_PREV K_PREVIOUS K_PREV", "xf86audioprev")
  add("C_STOP K_STOP", "xf86audiostop")
  add("C_PAUSE", "xf86audiopause")
  add("K_UNDO", "undo")
  add("K_AGAIN K_REDO", "redo")
  add("K_FIND", "find")
  add("K_HELP", "help")
  add("KP_EQUAL", "kp_equal")
  add("C_EJECT K_EJECT", "xf86eject")
  // Names from ZMK before 2.0 that old keymaps still use.
  add("BKSP", "backspace")
  add("GRAV", "grave")
  add("EQL", "equal")
  add("CMMA", "comma")
  add("RET", "return")
  add("VOLU M_VOLU", "xf86audioraisevolume")
  add("VOLD M_VOLD", "xf86audiolowervolume")
  add("M_NEXT", "xf86audionext")
  add("M_PREV", "xf86audioprev")
  add("M_PLAY", "xf86audioplay")
  add("M_STOP", "xf86audiostop")
  add("M_MUTE", "xf86audiomute")
  add("C_REWIND C_RW K_REWIND", "xf86audiorewind")
  add("C_FAST_FORWARD C_FF K_FAST_FORWARD", "xf86audioforward")
  add("C_BRIGHTNESS_INC C_BRI_UP C_BRI_INC", "xf86monbrightnessup")
  add("C_BRIGHTNESS_DEC C_BRI_DN C_BRI_DEC", "xf86monbrightnessdown")
  add("K_CUT C_AC_CUT", "xf86cut")
  add("K_COPY C_AC_COPY", "xf86copy")
  add("K_PASTE C_AC_PASTE", "xf86paste")
  add("C_AL_CALCULATOR C_AL_CALC K_CALCULATOR K_CALC", "xf86calculator")
  return table
})()

// ZMK names that are a US-layout key pressed with SHIFT.
var ZMK_SHIFTED = (function() {
  var table = {}
  function add(names, canonical) { names.split(" ").forEach(function(n) { table[n] = canonical }) }
  add("EXCLAMATION EXCL", "1")
  add("AT_SIGN AT", "2")
  add("HASH POUND", "3")
  add("DOLLAR DLLR", "4")
  add("PERCENT PRCNT", "5")
  add("CARET", "6")
  add("AMPERSAND AMPS", "7")
  add("ASTERISK ASTRK STAR", "8")
  add("LEFT_PARENTHESIS LPAR", "9")
  add("RIGHT_PARENTHESIS RPAR", "0")
  add("UNDERSCORE UNDER", "minus")
  add("PLUS", "equal")
  add("LEFT_BRACE LBRC", "bracketleft")
  add("RIGHT_BRACE RBRC", "bracketright")
  add("PIPE PIPE2", "backslash")
  add("COLON", "semicolon")
  add("DOUBLE_QUOTES DQT", "apostrophe")
  add("TILDE TILDE2", "grave")
  add("LESS_THAN LT", "comma")
  add("GREATER_THAN GT", "period")
  add("QUESTION QMARK", "slash")
  return table
})()

var ZMK_MODIFIERS = (function() {
  var table = {}
  function add(names, mask, side) { names.split(" ").forEach(function(n) { table[n] = { mask: mask, side: side } }) }
  add("LSHIFT LSHFT LEFT_SHIFT", MOD_SHIFT, "l")
  add("RSHIFT RSHFT RIGHT_SHIFT", MOD_SHIFT, "r")
  add("LCTRL LCTL LEFT_CONTROL", MOD_CTRL, "l")
  add("RCTRL RCTL RIGHT_CONTROL", MOD_CTRL, "r")
  add("LALT LEFT_ALT", MOD_ALT, "l")
  add("RALT RIGHT_ALT", MOD_ALT, "r")
  add("LGUI LEFT_GUI LMETA LEFT_META LWIN LEFT_WIN LCMD LEFT_COMMAND", MOD_SUPER, "l")
  add("RGUI RIGHT_GUI RMETA RIGHT_META RWIN RIGHT_WIN RCMD RIGHT_COMMAND", MOD_SUPER, "r")
  return table
})()

var MOD_WRAPPERS = { LS: MOD_SHIFT, RS: MOD_SHIFT, LC: MOD_CTRL, RC: MOD_CTRL, LA: MOD_ALT, RA: MOD_ALT, LG: MOD_SUPER, RG: MOD_SUPER }

// Short labels drawn on keycaps.
var KEY_LABELS = {
  escape: "Esc", backspace: "⌫", tab: "Tab", return: "Enter", space: "Space", minus: "-", equal: "=",
  bracketleft: "[", bracketright: "]", backslash: "\\", less: "<>", semicolon: ";", apostrophe: "'",
  grave: "`", comma: ",", period: ".", slash: "/", caps_lock: "Caps", print: "PrtSc", scroll_lock: "ScrLk",
  pause: "Pause", insert: "Ins", home: "Home", prior: "PgUp", delete: "Del", end: "End", next: "PgDn",
  right: "→", left: "←", down: "↓", up: "↑", num_lock: "Num", menu: "Menu",
  xf86audioraisevolume: "Vol+", xf86audiolowervolume: "Vol−", xf86audiomute: "Mute", xf86audioplay: "⏯", xf86audiopause: "⏸",
  xf86audionext: "⏭", xf86audioprev: "⏮", xf86audiostop: "⏹", xf86audiorewind: "⏪", xf86audioforward: "⏩",
  xf86monbrightnessup: "Bri+", xf86monbrightnessdown: "Bri−", xf86cut: "Cut", xf86copy: "Copy",
  xf86paste: "Paste", xf86calculator: "Calc", kp_divide: "KP/", kp_multiply: "KP*", kp_subtract: "KP-",
  kp_add: "KP+", kp_enter: "KP⏎", kp_decimal: "KP.", super_l: "Super", super_r: "Super",
  alt_l: "Alt", alt_r: "Alt", control_l: "Ctrl", control_r: "Ctrl", shift_l: "Shift", shift_r: "Shift"
}

var SHIFTED_LABELS = {
  "1": "!", "2": "@", "3": "#", "4": "$", "5": "%", "6": "^", "7": "&", "8": "*", "9": "(", "0": ")",
  minus: "_", equal: "+", bracketleft: "{", bracketright: "}", backslash: "|", semicolon: ":",
  apostrophe: "\"", grave: "~", comma: "<", period: ">", slash: "?"
}

function keyLabel(canonical) {
  if (!canonical) return ""
  if (KEY_LABELS[canonical]) return KEY_LABELS[canonical]
  if (/^f\d+$/.test(canonical)) return canonical.toUpperCase()
  if (/^kp_\d$/.test(canonical)) return "KP" + canonical.slice(3)
  if (canonical.length === 1) return canonical.toUpperCase()
  if (canonical.indexOf("xf86") === 0) return canonical.slice(4)
  if (canonical.indexOf("mouse") === 0) return mouseLabel(canonical)
  return canonical
}

function mouseLabel(key) {
  var names = { "mouse:272": "Left click", "mouse:273": "Right click", "mouse:274": "Middle click",
                "mouse:275": "Mouse back", "mouse:276": "Mouse forward", mouse_up: "Scroll up", mouse_down: "Scroll down",
                mouse_left: "Scroll left", mouse_right: "Scroll right" }
  return names[key] || key
}

function canonicalFromHypr(key, keycode) {
  if (keycode && XKB_KEYCODES[keycode]) return XKB_KEYCODES[keycode]
  if (!key) return ""
  if (/^code:\d+$/.test(key)) return XKB_KEYCODES[Number(key.slice(5))] || key
  if (key.indexOf("mouse") === 0 || key.indexOf("switch:") === 0) return key
  var lower = key.toLowerCase()
  return HYPR_ALIASES[lower] || lower
}

function canonicalFromKeycode(code) {
  return XKB_KEYCODES[code] || ""
}

// ZMK keymaps assume a US OS layout, so their keys get the US keycode.
var US_CODES = (function() {
  var t = {}
  for (var code in XKB_KEYCODES) if (!t[XKB_KEYCODES[code]]) t[XKB_KEYCODES[code]] = Number(code)
  return t
})()

function usKeycode(canonical) {
  return US_CODES[canonical] || 0
}

// Qt key codes to canonical names. Shifted symbols fold back to their US key,
// because Hyprland binds the unshifted key plus SHIFT.
var QT_KEYS = (function() {
  var t = {}
  for (var c = 0x41; c <= 0x5a; c++) t[c] = String.fromCharCode(c + 32)
  for (var d = 0x30; d <= 0x39; d++) t[d] = String.fromCharCode(d)
  var plain = { 0x20: "space", 0x2d: "minus", 0x3d: "equal", 0x5b: "bracketleft", 0x5d: "bracketright",
    0x5c: "backslash", 0x3b: "semicolon", 0x27: "apostrophe", 0x60: "grave", 0x2c: "comma", 0x2e: "period", 0x2f: "slash",
    0x21: "1", 0x40: "2", 0x23: "3", 0x24: "4", 0x25: "5", 0x5e: "6", 0x26: "7", 0x2a: "8", 0x28: "9", 0x29: "0",
    0x5f: "minus", 0x2b: "equal", 0x7b: "bracketleft", 0x7d: "bracketright", 0x7c: "backslash", 0x3a: "semicolon",
    0x22: "apostrophe", 0x7e: "grave", 0x3c: "comma", 0x3e: "period", 0x3f: "slash",
    0x01000000: "escape", 0x01000001: "tab", 0x01000002: "tab", 0x01000003: "backspace", 0x01000004: "return",
    0x01000005: "kp_enter", 0x01000006: "insert", 0x01000007: "delete", 0x01000008: "pause", 0x01000009: "print",
    0x01000010: "home", 0x01000011: "end", 0x01000012: "left", 0x01000013: "up", 0x01000014: "right",
    0x01000015: "down", 0x01000016: "prior", 0x01000017: "next", 0x01000024: "caps_lock", 0x01000025: "num_lock",
    0x01000026: "scroll_lock", 0x01000055: "menu",
    0x01000070: "xf86audiolowervolume", 0x01000071: "xf86audiomute", 0x01000072: "xf86audioraisevolume",
    0x01000080: "xf86audioplay", 0x01000081: "xf86audiostop", 0x01000082: "xf86audioprev", 0x01000083: "xf86audionext",
    0x01000085: "xf86audiopause", 0x01000086: "xf86audioplay", 0x010000b2: "xf86monbrightnessup",
    0x010000b3: "xf86monbrightnessdown", 0x010000cb: "xf86calculator", 0x010000cf: "xf86copy", 0x010000d0: "xf86cut",
    0x010000e2: "xf86paste" }
  for (var k in plain) t[k] = plain[k]
  for (var f = 1; f <= 35; f++) t[0x01000030 + f - 1] = "f" + f
  return t
})()

// Prefers Qt's key, so a non-US OS layout still matches keysym binds; the
// XKB keycode is the fallback for keys Qt has no code for.
function canonicalFromQt(key, nativeScanCode) {
  return QT_KEYS[key] || XKB_KEYCODES[nativeScanCode] || ""
}

// ----------------------------------------------------------------- modifiers

function modsList(mask) {
  var out = []
  if (mask & MOD_SUPER) out.push("SUPER")
  if (mask & MOD_CTRL) out.push("CTRL")
  if (mask & MOD_ALT) out.push("ALT")
  if (mask & MOD_SHIFT) out.push("SHIFT")
  return out
}

function modsLabel(mask) {
  var list = modsList(mask)
  return list.length ? list.join(" + ") : "No modifier"
}

function comboLabel(mask, canonical, label) {
  var list = modsList(mask)
  list.push(label || keyLabel(canonical))
  return list.join(" + ")
}

function bitCount(mask) {
  var n = 0
  for (var m = mask; m; m &= m - 1) n++
  return n
}

// SUPER combos first (the ones Jeffrey cares about most), then by how many
// modifiers, then a fixed order so colours never shuffle between opens.
function comboRank(mask) {
  var superFirst = (mask & MOD_SUPER) ? 0 : 1
  var order = [MOD_SUPER, MOD_SHIFT, MOD_CTRL, MOD_ALT]
  var tie = 0
  order.forEach(function(bit, i) { if (mask & bit) tie += 1 << (3 - i) })
  return superFirst * 10000 + bitCount(mask) * 100 + (15 - tie)
}

function sortCombos(masks) {
  return masks.slice().sort(function(a, b) { return comboRank(a) - comboRank(b) })
}

// Qt.ShiftModifier etc. to a Hyprland modmask.
function maskFromQt(modifiers) {
  var mask = 0
  if (modifiers & 0x02000000) mask |= MOD_SHIFT
  if (modifiers & 0x04000000) mask |= MOD_CTRL
  if (modifiers & 0x08000000) mask |= MOD_ALT
  if (modifiers & 0x10000000) mask |= MOD_SUPER
  return mask
}

// The modifier a modifier key itself adds, by canonical name.
function maskFromModifierKey(canonical) {
  if (canonical === "shift_l" || canonical === "shift_r") return MOD_SHIFT
  if (canonical === "control_l" || canonical === "control_r") return MOD_CTRL
  if (canonical === "alt_l" || canonical === "alt_r") return MOD_ALT
  if (canonical === "super_l" || canonical === "super_r") return MOD_SUPER
  return 0
}

// ------------------------------------------------------------ keymap parsing

function stripComments(text) {
  return String(text || "").replace(/\/\*[\s\S]*?\*\//g, " ").replace(/\/\/[^\n]*/g, " ")
}

function matchingBrace(text, open) {
  var depth = 0
  for (var i = open; i < text.length; i++) {
    var c = text[i]
    if (c === "{") depth++
    else if (c === "}") {
      depth--
      if (depth === 0) return i
    } else if (c === "\"") {
      var end = text.indexOf("\"", i + 1)
      if (end < 0) return -1
      i = end
    }
  }
  return -1
}

// Splits a macro's arguments at top-level commas.
function splitArgs(text) {
  var out = [], depth = 0, current = ""
  for (var i = 0; i < text.length; i++) {
    var c = text[i]
    if (c === "(") depth++
    else if (c === ")") depth--
    if (c === "," && depth === 0) { out.push(current.trim()); current = "" }
    else current += c
  }
  out.push(current.trim())
  return out
}

// A small C preprocessor: object and function-like #define, which keymaps
// use for layer names and home-row-mod shorthands. #include and #if lines
// are dropped; anything defined in an included file stays unexpanded.
function expandDefines(text) {
  var source = String(text || "").replace(/\\\r?\n/g, " ")
  var defines = {}
  var kept = []
  source.split("\n").forEach(function(line) {
    var m = /^\s*#\s*define\s+([A-Za-z_]\w*)(\(([^)]*)\))?(.*)$/.exec(line)
    if (m) {
      defines[m[1]] = { params: m[2] !== undefined ? m[3].split(",").map(function(p) { return p.trim() }).filter(function(p) { return p.length }) : null,
                        body: m[4].trim() }
      kept.push("")
    } else if (/^\s*#/.test(line)) {
      kept.push("")
    } else {
      kept.push(line)
    }
  })
  var out = kept.join("\n")
  var names = Object.keys(defines)
  if (!names.length) return out

  function expandOnce(input) {
    var changed = false
    var pattern = /[A-Za-z_]\w*/g
    var result = ""
    var last = 0
    var m
    while ((m = pattern.exec(input)) !== null) {
      var def = defines[m[0]]
      var before = m.index > 0 ? input[m.index - 1] : ""
      if (!def || before === "&" || before === "\"") continue
      var end = m.index + m[0].length
      var replacement
      if (def.params === null) {
        replacement = def.body
      } else {
        var open = end
        while (open < input.length && /\s/.test(input[open])) open++
        if (input[open] !== "(") continue
        var depth = 0, close = -1
        for (var i = open; i < input.length; i++) {
          if (input[i] === "(") depth++
          else if (input[i] === ")") { depth--; if (depth === 0) { close = i; break } }
        }
        if (close < 0) continue
        var args = splitArgs(input.slice(open + 1, close))
        replacement = def.body
        def.params.forEach(function(param, k) {
          replacement = replacement.replace(new RegExp("\\b" + param + "\\b", "g"), args[k] !== undefined ? args[k] : "")
        })
        replacement = replacement.replace(/\s*##\s*/g, "")
        end = close + 1
      }
      result += input.slice(last, m.index) + replacement
      last = end
      pattern.lastIndex = end
      changed = true
    }
    return { text: result + input.slice(last), changed: changed }
  }

  for (var pass = 0; pass < 8; pass++) {
    var step = expandOnce(out)
    out = step.text
    if (!step.changed) break
  }
  return out
}

// Splits "&kp A &lt 3 BSPC &kp LS(LA(SLASH))" into one string per binding.
function splitBindings(text) {
  var out = []
  var tokens = String(text).trim().split(/\s+/).filter(function(t) { return t.length })
  var current = null
  var depth = 0
  tokens.forEach(function(token) {
    if (depth === 0 && token[0] === "&") {
      if (current !== null) out.push(current)
      current = token
    } else if (current !== null) {
      current += " " + token
    }
    for (var i = 0; i < token.length; i++) {
      if (token[i] === "(") depth++
      else if (token[i] === ")") depth = Math.max(0, depth - 1)
    }
  })
  if (current !== null) out.push(current)
  return out
}

// Returns { layers: [{ name, label, bindings: [string] }] } or { error }.
function parseKeymap(text) {
  var source = expandDefines(stripComments(text))
  var marker = source.search(/compatible\s*=\s*"zmk,keymap"/)
  if (marker < 0) return { error: "No ZMK keymap found (no node with compatible = \"zmk,keymap\")." }
  var open = source.lastIndexOf("{", marker)
  var close = matchingBrace(source, open)
  if (open < 0 || close < 0) return { error: "The keymap node is not closed." }
  var body = source.slice(open + 1, close)

  var layers = []
  var childPattern = /([A-Za-z_][\w-]*)\s*(?::\s*[\w-]+\s*)?\{/g
  var match
  while ((match = childPattern.exec(body)) !== null) {
    var start = match.index + match[0].length - 1
    var end = matchingBrace(body, start)
    if (end < 0) break
    var inner = body.slice(start + 1, end)
    var bindings = /bindings\s*=\s*<([\s\S]*?)>\s*;/.exec(inner)
    if (bindings) {
      var label = /(?:display-name|label)\s*=\s*"([^"]*)"/.exec(inner)
      layers.push({ name: match[1], label: label ? label[1] : match[1], bindings: splitBindings(bindings[1]) })
    }
    childPattern.lastIndex = end + 1
  }
  if (!layers.length) return { error: "The keymap has no layers." }
  return { layers: layers }
}

// Unwraps "LS(LA(SLASH))" into { name: "SLASH", mods: SHIFT|ALT }.
function unwrapKey(param) {
  var mods = 0
  var name = String(param || "").trim()
  var wrapped
  while ((wrapped = /^([LR][SCAG])\((.*)\)$/.exec(name)) !== null) {
    mods |= MOD_WRAPPERS[wrapped[1]]
    name = wrapped[2].trim()
  }
  return { name: name, mods: mods }
}

// What one keypress sends: { kind: "key", key, mods } | { kind: "mod", mask } | null.
function resolveKeyParam(param) {
  var unwrapped = unwrapKey(param)
  var name = unwrapped.name
  if (ZMK_MODIFIERS[name]) return { kind: "mod", mask: ZMK_MODIFIERS[name].mask | unwrapped.mods, side: ZMK_MODIFIERS[name].side }
  if (ZMK_KEYS[name]) return { kind: "key", key: ZMK_KEYS[name], mods: unwrapped.mods }
  if (ZMK_SHIFTED[name]) return { kind: "key", key: ZMK_SHIFTED[name], mods: unwrapped.mods | MOD_SHIFT }
  return null
}

function modName(mask) {
  var list = modsList(mask).map(function(m) { return m.charAt(0) + m.slice(1).toLowerCase() })
  return list.join("+")
}

var BEHAVIOR_LABELS = {
  bt: "BT", out: "Out", bootloader: "Boot", sys_reset: "Reset", soft_off: "Off", ext_power: "Power",
  caps_word: "CapsW", key_repeat: "Repeat", rgb_ug: "RGB", bl: "Light", studio_unlock: "Studio",
  mkp: "Click", mmv: "Mouse", msc: "Scroll", gresc: "Esc`"
}

function layerName(layers, index) {
  var layer = layers && layers[index]
  return layer ? layer.label : "L" + index
}

// Describes one binding string for drawing and matching:
// { kind: "key"|"mod"|"layer"|"trans"|"none"|"fn", key, mods, label, hold }
function classifyBinding(binding, layers) {
  var parts = String(binding || "").trim().split(/\s+/)
  var behavior = (parts[0] || "").replace(/^&/, "")
  var params = parts.slice(1)
  var rest = params.join(" ")
  var out = { kind: "fn", key: "", mods: 0, label: behavior, hold: "", holdMods: 0, raw: binding }

  function asKey(param) {
    var resolved = resolveKeyParam(param)
    if (!resolved) { out.kind = "fn"; out.label = unwrapKey(param).name || behavior; return }
    if (resolved.kind === "mod") {
      out.kind = "mod"; out.mods = resolved.mask; out.label = modName(resolved.mask); return
    }
    out.kind = "key"; out.key = resolved.key; out.mods = resolved.mods
    out.label = (resolved.mods & MOD_SHIFT) && SHIFTED_LABELS[resolved.key] && resolved.mods === MOD_SHIFT
      ? SHIFTED_LABELS[resolved.key] : keyLabel(resolved.key)
    if (resolved.mods && !(resolved.mods === MOD_SHIFT && SHIFTED_LABELS[resolved.key]))
      out.label = modName(resolved.mods) + "+" + out.label
  }

  switch (behavior) {
  case "kp": case "kt": case "key_press": case "key_toggle": case "cp":
    asKey(rest); break
  case "sk": case "sticky_key":
    asKey(rest); if (out.kind === "mod") out.hold = "sticky"; break
  case "trans": out.kind = "trans"; out.label = "▽"; break
  case "none": out.kind = "none"; out.label = ""; break
  case "mo": case "to": case "tog": case "sl":
    out.kind = "layer"
    out.label = layerName(layers, Number(params[0]))
    out.hold = { mo: "hold", to: "go", tog: "toggle", sl: "once" }[behavior]
    break
  case "lt":
    asKey(params.slice(1).join(" "))
    out.hold = layerName(layers, Number(params[0]))
    break
  case "mt":
    var holdMod = resolveKeyParam(params[0])
    asKey(params.slice(1).join(" "))
    out.hold = holdMod && holdMod.kind === "mod" ? modName(holdMod.mask) : params[0]
    out.holdMods = holdMod && holdMod.kind === "mod" ? holdMod.mask : 0
    break
  default:
    // Custom hold-taps (&ht LSHFT A, &hm LGUI A): the tap is the last
    // parameter, the hold the first.
    if (!BEHAVIOR_LABELS[behavior] && params.length === 2 && resolveKeyParam(params[1]) && resolveKeyParam(params[1]).kind === "key") {
      asKey(params[1])
      var held = resolveKeyParam(params[0])
      out.hold = held && held.kind === "mod" ? modName(held.mask) : (isFinite(Number(params[0])) ? layerName(layers, Number(params[0])) : params[0])
      out.holdMods = held && held.kind === "mod" ? held.mask : 0
      break
    }
    out.kind = "fn"
    out.label = BEHAVIOR_LABELS[behavior] || behavior
    if (behavior === "bt" && params[0]) out.hold = params[0].replace(/^BT_/, "").toLowerCase()
    else if (behavior === "out" && params[0]) out.hold = params[0].replace(/^OUT_/, "").toLowerCase()
    else if (behavior === "mkp" && params[0]) out.hold = params[0]
  }
  return out
}

// ------------------------------------------------------------- Hyprland binds

// Hyprland's bind list to [{ key, mods, description, mouse }]: global submap
// only, without hardware switches and silent watchers.
function parseHyprBinds(json) {
  var list
  try { list = typeof json === "string" ? JSON.parse(json) : json } catch (e) { return [] }
  if (!Array.isArray(list)) return []
  var out = []
  list.forEach(function(b) {
    if (!b || (b.submap && b.submap !== "")) return
    if (String(b.key || "").indexOf("switch:") === 0) return
    var key = canonicalFromHypr(b.key, b.keycode)
    if (!key) return
    var description = b.has_description && b.description ? String(b.description) : ""
    // A non-consuming bind without a description only watches the key (Blip
    // tracking text selection, say); the key still does its normal thing.
    if (b.non_consuming && !description) return
    if (!description) {
      var dispatcher = String(b.dispatcher || "").replace(/^HL\.Dispatcher\((.*)\)$/, "$1")
      description = dispatcher + (b.arg && !/^\d+$/.test(String(b.arg)) ? " " + b.arg : "")
    }
    var code = Number(b.keycode) || (/^code:\d+$/.test(String(b.key)) ? Number(String(b.key).slice(5)) : 0)
    out.push({ id: out.length, key: key, code: code, mods: (Number(b.modmask) || 0) & MOD_MASK, description: description,
               described: !!(b.has_description && b.description), mouse: !!b.mouse })
  })
  return out
}

// Keysym binds match a key by its symbol in the OS layout, keycode binds
// (code:10) by the physical key.
function bindMatches(bind, target) {
  return bind.code ? bind.code === target.code : bind.key === target.key
}

function indexBinds(binds) {
  var index = { byKey: {}, byCode: {} }
  binds.forEach(function(b) {
    if (b.code) (index.byCode[b.code] = index.byCode[b.code] || []).push(b)
    else (index.byKey[b.key] = index.byKey[b.key] || []).push(b)
  })
  return index
}

// Binds a physical key can trigger. A key that already sends SHIFT (like
// "+", which is SHIFT+=) only reaches binds that include SHIFT.
function bindsForKey(bindIndex, target, impliedMods) {
  var list = (bindIndex.byKey[target.key] || []).concat(target.code ? (bindIndex.byCode[target.code] || []) : [])
  if (!impliedMods) return list
  return list.filter(function(b) { return (b.mods & impliedMods) === impliedMods })
}

// ------------------------------------------------------------------- layers

function visibleLayerIndexes(layers, hidden) {
  var hiddenSet = {}
  ;(hidden || []).forEach(function(h) { hiddenSet[String(h).toLowerCase()] = true })
  var out = []
  layers.forEach(function(layer, i) {
    if (!hiddenSet[layer.name.toLowerCase()] && !hiddenSet[layer.label.toLowerCase()]) out.push(i)
  })
  return out.length ? out : layers.map(function(_, i) { return i })
}

function baseLayerIndex(layers, preferred, visible) {
  var want = String(preferred || "default_layer").toLowerCase()
  for (var i = 0; i < layers.length; i++)
    if (layers[i].name.toLowerCase() === want || layers[i].label.toLowerCase() === want) return i
  return visible && visible.length ? visible[0] : 0
}

// Classified keys of one layer, computed once per keymap.
function layerInfos(keymap, index) {
  var layer = keymap.layers[index]
  if (!layer.infos) {
    layer.infos = layer.bindings.map(function(binding) {
      var info = classifyBinding(binding, keymap.layers)
      info.code = info.kind === "key" ? usKeycode(info.key) : 0
      return info
    })
  }
  return layer.infos
}

// Everything the view needs for one layer: one entry per physical key.
function buildLayer(keymap, layerIndex, baseIndex, bindIndex) {
  var infos = layerInfos(keymap, layerIndex)
  var baseInfos = keymap.layers[baseIndex] ? layerInfos(keymap, baseIndex) : null
  return infos.map(function(info, position) {
    var dimmed = false
    if (info.kind === "trans" && baseInfos && layerIndex !== baseIndex) {
      info = baseInfos[position]
      dimmed = true
    }
    var binds = info.kind === "key" ? bindsForKey(bindIndex, info, info.mods) : []
    var combos = []
    binds.forEach(function(b) { if (combos.indexOf(b.mods) < 0) combos.push(b.mods) })
    return {
      position: position,
      kind: info.kind,
      key: info.key,
      code: info.code || 0,
      mods: info.mods,
      label: info.label,
      hold: info.hold || "",
      holdMods: info.holdMods || 0,
      dimmed: dimmed,
      binds: binds,
      combos: sortCombos(combos),
      free: info.kind === "key" && !dimmed && binds.length === 0
    }
  })
}

// Binds whose key sits on none of the given layers.
function unreachableBinds(keymap, layerIndexes, binds) {
  var keys = {}, codes = {}
  layerIndexes.forEach(function(i) {
    layerInfos(keymap, i).forEach(function(info) {
      if (info.kind !== "key") return
      keys[info.key] = true
      if (info.code) codes[info.code] = true
    })
  })
  return binds.filter(function(b) { return b.code ? !codes[b.code] : !keys[b.key] })
}

// Where a pressed key lives. Prefers the current layer, then the shown
// layers in keymap order. Standard keyboards match the physical keycode,
// ZMK keymaps the key name. Returns { layer, positions, info } or null.
//
// A ZMK key like "(" sends SHIFT+9, the same keystroke as SHIFT on the 9
// key. With mods known, keys whose built-in modifiers are all held win, the
// most built-in modifiers first, so SHIFT+9 lands on "(" and plain 9 on 9.
function locateKey(keymap, layerIndexes, currentLayer, key, code, mods) {
  var byCode = !!keymap.standard && !!code
  var known = mods !== undefined && mods >= 0
  function positionsOn(index, strict) {
    var best = -2, out = []
    layerInfos(keymap, index).forEach(function(info, position) {
      if (info.kind !== "key" || !(byCode ? info.code === code : info.key === key)) return
      var implied = info.mods || 0
      var score = 0
      if (known) {
        if (implied & ~mods) { if (strict) return; score = -1 }
        else score = bitCount(implied)
      }
      if (score > best) { best = score; out = [] }
      if (score === best) out.push(position)
    })
    return { score: best, positions: out }
  }
  var order = [currentLayer].concat(layerIndexes.filter(function(i) { return i !== currentLayer }))
  order = order.filter(function(i) { return layerIndexes.indexOf(i) >= 0 })
  var passes = known ? [true, false] : [false]
  for (var p = 0; p < passes.length; p++) {
    var pick = null
    for (var i = 0; i < order.length; i++) {
      var found = positionsOn(order[i], passes[p])
      if (found.positions.length && (!pick || found.score > pick.score)) pick = { layer: order[i], score: found.score, positions: found.positions }
    }
    if (pick) return { layer: pick.layer, positions: pick.positions, info: layerInfos(keymap, pick.layer)[pick.positions[0]] }
  }
  return null
}

// A keypress whose modifiers may be built into a key ("(" is SHIFT+9).
// implicitMask: modifiers that arrived together with the key, or that the
// window never saw go down. Returns { found, twin } where twin is the other
// key that sends the same keystroke, kept only when asked for or unsure.
function resolvePress(keymap, layerIndexes, currentLayer, key, code, mods, implicitMask, unsure, showBoth) {
  var found = locateKey(keymap, layerIndexes, currentLayer, key, code, mods & implicitMask)
  if (!found) return null
  var other = locateKey(keymap, layerIndexes, currentLayer, key, code, found.info.mods ? 0 : mods)
  if (other && (other.info.mods || 0) === (found.info.mods || 0)) other = null
  return { found: found, twin: other && (showBoth || unsure) ? other : null }
}

function findBinds(binds, target, mods) {
  return binds.filter(function(b) { return b.mods === mods && bindMatches(b, target) })
}

// ----------------------------------------------------------- Omarchy stock

var COMBO_MODS = { SUPER: MOD_SUPER, WIN: MOD_SUPER, SHIFT: MOD_SHIFT, CTRL: MOD_CTRL, CONTROL: MOD_CTRL, ALT: MOD_ALT }

// "SUPER + SHIFT + RETURN" to { key, code, mods }, or null.
function parseCombo(text) {
  var parts = String(text || "").split("+").map(function(p) { return p.trim() }).filter(function(p) { return p.length })
  if (!parts.length) return null
  var mods = 0
  for (var i = 0; i < parts.length - 1; i++) {
    var m = COMBO_MODS[parts[i].toUpperCase()]
    if (!m) return null
    mods |= m
  }
  var last = parts[parts.length - 1]
  var code = /^code:\d+$/i.test(last) ? Number(last.slice(5)) : 0
  var key = canonicalFromHypr(last, code)
  if (!key || key.indexOf("mouse") === 0) return null
  return { key: key, code: code, mods: mods }
}

// Binds from Omarchy's default binding files, written with plain strings.
// Loop-made binds (workspaces) are skipped.
function parseStockBinds(lua) {
  var out = []
  var seen = {}
  var pattern = /o\.bind(?:_toggle)?\(\s*"([^"]*)"(?:\s*\.\.\s*keyboard\.key\(\s*"(\w+)"\s*\))?\s*,\s*"([^"]+)"\s*,/g
  var m
  while ((m = pattern.exec(String(lua || ""))) !== null) {
    var combo = parseCombo(m[1] + (m[2] || ""))
    if (!combo) continue
    var id = m[3] + "|" + combo.mods + "|" + combo.key
    if (seen[id]) continue
    seen[id] = true
    out.push({ id: "stock:" + out.length, key: combo.key, code: combo.code, mods: combo.mods, description: m[3], stock: true })
  }
  return out
}

// Stock binds whose description none of the live binds carry, each with
// what holds its combo now ({ bind, takenBy }).
function unmappedStock(stock, live) {
  var have = {}
  live.forEach(function(b) { have[String(b.description).toLowerCase()] = true })
  var done = {}
  return stock.filter(function(s) {
    var d = s.description.toLowerCase()
    if (have[d] || done[d]) return false
    done[d] = true
    return true
  }).map(function(s) {
    return { bind: s, takenBy: findBinds(live, s, s.mods) }
  }).sort(function(a, b) { return comboRank(a.bind.mods) - comboRank(b.bind.mods) || (a.bind.key < b.bind.key ? -1 : 1) })
}

// ------------------------------------------------------------------ trainer

var FILLER_WORDS = { switch: 1, to: 1, go: 1, focus: 1, on: 1, the: 1, open: 1, launch: 1, show: 1, a: 1 }

function descriptionWords(text) {
  return String(text || "").toLowerCase().split(/[^a-z0-9]+/).filter(function(w) { return w.length })
}

// Two descriptions name the same action when they match after dropping
// filler words: "Workspace 4" and "Switch to workspace 4", but not "Move
// window to workspace 4".
function sameAction(a, b) {
  var x = descriptionWords(a).filter(function(w) { return !FILLER_WORDS[w] }).join(" ")
  var y = descriptionWords(b).filter(function(w) { return !FILLER_WORDS[w] }).join(" ")
  return x.length > 0 && x === y
}

// Binds worth asking about: a real description, a key on the board, and
// one question per action.
function trainerPool(binds, keymap, layerIndexes) {
  var picked = []
  return binds.filter(function(b) {
    if (!b.described || b.mouse) return false
    if (picked.some(function(p) { return sameAction(p.description, b.description) })) return false
    if (keymap && !locateKey(keymap, layerIndexes, layerIndexes[0] || 0, b.key, b.code, b.mods)) return false
    picked.push(b)
    return true
  })
}

// Every bind that does what the question asks.
function questionBinds(binds, question) {
  return binds.filter(function(b) { return b.described && sameAction(b.description, question.description) })
}

// A pressed combo answers a question when it triggers any bind for the
// same action.
function answers(binds, question, target, mods) {
  return findBinds(binds, target, mods).some(function(b) { return sameAction(b.description, question.description) })
}

// --------------------------------------------------------- standard keyboards

var KEYSYM_CHARS = {
  ampersand: "&", quotedbl: "\"", apostrophe: "'", parenleft: "(", parenright: ")", section: "§",
  exclam: "!", minus: "-", equal: "=", plus: "+", dollar: "$", percent: "%", numbersign: "#",
  asterisk: "*", slash: "/", backslash: "\\", bar: "|", at: "@", bracketleft: "[", bracketright: "]",
  braceleft: "{", braceright: "}", grave: "`", asciitilde: "~", asciicircum: "^", underscore: "_",
  question: "?", period: ".", comma: ",", semicolon: ";", colon: ":", less: "<", greater: ">",
  twosuperior: "²", threesuperior: "³", degree: "°", sterling: "£", mu: "µ", notsign: "¬",
  exclamdown: "¡", questiondown: "¿", ssharp: "ß", eacute: "é", egrave: "è", agrave: "à", ugrave: "ù",
  ccedilla: "ç", udiaeresis: "ü", odiaeresis: "ö", adiaeresis: "ä", ntilde: "ñ", oslash: "ø", ae: "æ",
  aring: "å", masculine: "º", ordfeminine: "ª", dead_acute: "´", dead_grave: "`", dead_circumflex: "^",
  dead_diaeresis: "¨", dead_tilde: "~", dead_cedilla: "¸", dead_caron: "ˇ", dead_abovering: "˚",
  plusminus: "±", onehalf: "½", periodcentered: "·", guillemotleft: "«", guillemotright: "»", EuroSign: "€"
}

var KEYSYM_MODIFIERS = {
  shift_l: MOD_SHIFT, shift_r: MOD_SHIFT, control_l: MOD_CTRL, control_r: MOD_CTRL,
  alt_l: MOD_ALT, alt_r: MOD_ALT, meta_l: MOD_ALT, meta_r: MOD_ALT, super_l: MOD_SUPER, super_r: MOD_SUPER,
  iso_level3_shift: -1, iso_level5_shift: -1, mode_switch: -1, hyper_l: -1, hyper_r: -1
}

var KEYSYM_CANONICAL = { kp_home: "kp_7", kp_up: "kp_8", kp_prior: "kp_9", kp_left: "kp_4", kp_begin: "kp_5",
  kp_right: "kp_6", kp_end: "kp_1", kp_down: "kp_2", kp_next: "kp_3", kp_insert: "kp_0", kp_delete: "kp_decimal" }

function keysymLabel(sym) {
  if (!sym) return ""
  if (KEYSYM_CHARS[sym]) return KEYSYM_CHARS[sym]
  var lower = sym.toLowerCase()
  if (sym.length === 1) return sym.toUpperCase()
  if (KEY_LABELS[KEYSYM_CANONICAL[lower] || lower]) return KEY_LABELS[KEYSYM_CANONICAL[lower] || lower]
  if (lower === "iso_level3_shift") return "AltGr"
  return keyLabel(KEYSYM_CANONICAL[lower] || lower)
}

// Keycodes and symbols out of `xkbcli compile-keymap`.
function parseXkbKeymap(text) {
  var source = String(text || "")
  var codes = {}, symbols = {}
  var m
  var codePattern = /<(\w+)>\s*=\s*(\d+)\s*;/g
  while ((m = codePattern.exec(source)) !== null) codes[m[1]] = Number(m[2])
  var aliasPattern = /alias\s+<(\w+)>\s*=\s*<(\w+)>\s*;/g
  while ((m = aliasPattern.exec(source)) !== null) if (codes[m[2]] && !codes[m[1]]) codes[m[1]] = codes[m[2]]
  var keyPattern = /key\s+<(\w+)>\s*\{([\s\S]*?)\}\s*;/g
  while ((m = keyPattern.exec(source)) !== null) {
    var list = /(?:^|[^\w\]])\[([^\]]*)\]/.exec(m[2])
    if (list) symbols[m[1]] = list[1].split(",").map(function(v) { return v.trim() }).filter(function(v) { return v.length })
  }
  return { codes: codes, symbols: symbols }
}

// A one-layer keymap for a standard keyboard, labelled by an OS layout.
function buildStandardKeymap(layout, xkb, title) {
  var infos = layout.keys.map(function(k) {
    var syms = xkb.symbols[k.name] || []
    var sym = syms[0] || ""
    var lower = sym.toLowerCase()
    var code = xkb.codes[k.name] || k.code || 0
    if (KEYSYM_MODIFIERS[lower] !== undefined) {
      var mask = KEYSYM_MODIFIERS[lower]
      return { kind: "mod", key: "", code: code, mods: mask > 0 ? mask : 0, label: mask > 0 ? modName(mask) : keysymLabel(sym), hold: "" }
    }
    if (!sym || sym === "NoSymbol") return { kind: "none", key: "", code: code, mods: 0, label: "", hold: "" }
    var label = keysymLabel(sym)
    var shifted = syms[1] && syms[1] !== "NoSymbol" ? keysymLabel(syms[1]) : ""
    var hold = shifted && shifted !== label && shifted.toUpperCase() !== label.toUpperCase() ? shifted : ""
    return { kind: "key", key: KEYSYM_CANONICAL[lower] || lower, code: code, mods: 0, label: label, hold: hold }
  })
  return { standard: true, layers: [{ name: "base", label: title || "base", bindings: infos.map(function() { return "" }), infos: infos }] }
}

// The layouts and variants `xkbcli list` knows, sorted by description.
function parseXkbList(text) {
  var out = []
  var section = String(text || "").split(/^layouts:\s*$/m)[1] || ""
  section.split(/^- /m).forEach(function(entry) {
    var layout = /layout:\s*'([^']*)'/.exec(entry)
    var variant = /variant:\s*'([^']*)'/.exec(entry)
    var description = /description:\s*(.+)/.exec(entry)
    if (layout && description) out.push({ layout: layout[1], variant: variant ? variant[1] : "", description: description[1].trim() })
  })
  return out.sort(function(a, b) { return a.description.localeCompare(b.description) })
}

// ------------------------------------------------------------------- layout

// Corners of one layout key after rotation, in key units.
function keyCorners(k) {
  var rad = (k.r || 0) * Math.PI / 180
  var cos = Math.cos(rad), sin = Math.sin(rad)
  var ox = k.r ? k.rx : 0, oy = k.r ? k.ry : 0
  return [[k.x, k.y], [k.x + k.w, k.y], [k.x, k.y + k.h], [k.x + k.w, k.y + k.h]].map(function(p) {
    var dx = p[0] - ox, dy = p[1] - oy
    return [ox + dx * cos - dy * sin, oy + dx * sin + dy * cos]
  })
}

// Bounding box of a whole layout, rotated keys included.
// The first layer whose key count differs from the layout, or null.
function layerCountMismatch(keymap, keyCount) {
  for (var i = 0; i < keymap.layers.length; i++)
    if (keymap.layers[i].bindings.length !== keyCount)
      return { layer: keymap.layers[i].label, count: keymap.layers[i].bindings.length }
  return null
}

function layoutBounds(keys) {
  var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
  keys.forEach(function(k) {
    keyCorners(k).forEach(function(p) {
      minX = Math.min(minX, p[0]); minY = Math.min(minY, p[1])
      maxX = Math.max(maxX, p[0]); maxY = Math.max(maxY, p[1])
    })
  })
  if (!keys.length) return { x: 0, y: 0, width: 0, height: 0 }
  return { x: minX, y: minY, width: maxX - minX, height: maxY - minY }
}

// ------------------------------------------------------------------- colours

function parseHex(hex) {
  var m = /^#?([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(String(hex || "").trim())
  if (!m) return null
  var n = parseInt(m[1], 16)
  return { r: (n >> 16) & 255, g: (n >> 8) & 255, b: n & 255 }
}

function toHex(c) {
  function part(v) { var s = Math.round(Math.max(0, Math.min(255, v))).toString(16); return s.length < 2 ? "0" + s : s }
  return "#" + part(c.r) + part(c.g) + part(c.b)
}

function distance(a, b) {
  var dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b
  return Math.sqrt(dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11)
}

function hslToRgb(h, s, l) {
  function f(n) {
    var k = (n + h / 30) % 12
    var a = s * Math.min(l, 1 - l)
    return 255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)))
  }
  return { r: f(0), g: f(8), b: f(4) }
}

// Reads the colour lines of a theme's colors.toml.
function parseThemeColors(toml) {
  var out = {}
  String(toml || "").split("\n").forEach(function(line) {
    var m = /^\s*([a-z_]+)\s*=\s*"(#[0-9a-fA-F]{6,8})"/.exec(line)
    if (m) out[m[1]] = m[2].slice(0, 7)
  })
  return out
}

var PALETTE_ORDER = ["accent", "magenta", "cyan", "bright_blue", "orange", "red", "green", "blue",
                     "yellow", "bright_magenta", "bright_cyan", "bright_red", "bright_green", "brown"]

// One distinct colour per combo, in combo order. Themes often reuse a colour
// for several names, so near-duplicates (and colours close to the
// background) are skipped and the rest is filled with spread-out hues.
var SINGLE_MODS = [MOD_SUPER, MOD_SHIFT, MOD_CTRL, MOD_ALT]

// Each combo and each single modifier gets its own colour, so a modifier
// key can light up in a colour no combo uses.
function assignColors(combos, theme) {
  var all = combos.slice()
  SINGLE_MODS.forEach(function(m) { if (all.indexOf(m) < 0) all.push(m) })
  var colors = assignComboColors(all, theme, combos)
  var mods = {}
  SINGLE_MODS.forEach(function(m) { mods[m] = colors[m] })
  return { combos: colors, mods: mods }
}

// Keys that send or hold a modifier in mask: { position: colour }.
function modifierHighlights(keys, mask, modColors) {
  var out = {}
  if (!mask) return out
  keys.forEach(function(k) {
    var bits = (k.kind === "mod" ? k.mods : k.holdMods || 0) & mask
    if (!bits) return
    for (var i = 0; i < SINGLE_MODS.length; i++)
      if (bits & SINGLE_MODS[i]) { out[k.position] = modColors[SINGLE_MODS[i]]; return }
  })
  return out
}

// Binds whose description or combo contains every word of the query.
function searchBinds(binds, query) {
  var words = String(query || "").toLowerCase().split(/\s+/).filter(function(w) { return w.length })
  return binds.filter(function(b) {
    var hay = (b.description + " " + comboLabel(b.mods, b.key)).toLowerCase()
    return words.every(function(w) { return hay.indexOf(w) >= 0 })
  }).sort(function(a, b) {
    return comboRank(a.mods) - comboRank(b.mods) || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0)
  })
}

// Combos come first in the palette, single modifiers after them.
function assignComboColors(combos, theme, firstPick) {
  var background = parseHex(theme.background) || { r: 0, g: 0, b: 0 }
  var used = []
  var candidates = []
  PALETTE_ORDER.forEach(function(name) {
    var c = parseHex(theme[name])
    if (!c || distance(c, background) < 60) return
    for (var i = 0; i < candidates.length; i++) if (distance(candidates[i], c) < 45) return
    candidates.push(c)
  })
  var light = (background.r + background.g + background.b) / 3 > 128
  var hue = 0
  var out = {}
  var first = firstPick || combos
  var order = sortCombos(first.slice()).concat(sortCombos(combos.filter(function(m) { return first.indexOf(m) < 0 })))
  order.forEach(function(mask) {
    var c = candidates.length ? candidates.shift() : null
    while (!c) {
      var tryColor = hslToRgb(hue % 360, 0.75, light ? 0.42 : 0.62)
      hue += 47
      var clash = used.some(function(u) { return distance(u, tryColor) < 45 })
      if (!clash || hue > 360 * 4) c = tryColor
    }
    used.push(c)
    out[mask] = toHex(c)
  })
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    MOD_SHIFT: MOD_SHIFT, MOD_CTRL: MOD_CTRL, MOD_ALT: MOD_ALT, MOD_SUPER: MOD_SUPER,
    canonicalFromHypr: canonicalFromHypr,
    canonicalFromKeycode: canonicalFromKeycode,
    canonicalFromQt: canonicalFromQt,
    keyLabel: keyLabel,
    modsLabel: modsLabel,
    comboLabel: comboLabel,
    sortCombos: sortCombos,
    comboRank: comboRank,
    maskFromQt: maskFromQt,
    maskFromModifierKey: maskFromModifierKey,
    splitBindings: splitBindings,
    expandDefines: expandDefines,
    parseKeymap: parseKeymap,
    classifyBinding: classifyBinding,
    parseHyprBinds: parseHyprBinds,
    indexBinds: indexBinds,
    bindsForKey: bindsForKey,
    bindMatches: bindMatches,
    usKeycode: usKeycode,
    layerInfos: layerInfos,
    parseXkbKeymap: parseXkbKeymap,
    buildStandardKeymap: buildStandardKeymap,
    parseXkbList: parseXkbList,
    visibleLayerIndexes: visibleLayerIndexes,
    baseLayerIndex: baseLayerIndex,
    buildLayer: buildLayer,
    unreachableBinds: unreachableBinds,
    locateKey: locateKey,
    findBinds: findBinds,
    layoutBounds: layoutBounds,
    layerCountMismatch: layerCountMismatch,
    assignColors: assignColors,
    modifierHighlights: modifierHighlights,
    searchBinds: searchBinds,
    resolvePress: resolvePress,
    parseCombo: parseCombo,
    parseStockBinds: parseStockBinds,
    unmappedStock: unmappedStock,
    trainerPool: trainerPool,
    answers: answers,
    sameAction: sameAction,
    questionBinds: questionBinds,
    parseThemeColors: parseThemeColors,
    assignComboColors: assignComboColors
  }
}
