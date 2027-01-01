.pragma library
// What the keys are called and what they can do. An action is a list: ["key", [codes]], ["media", code], ["fn", layer],
// ["macro", n, mode], ["off"], ["clear"] or ["other", text].

// ---- the usual names; the ones that change with the language come from the texts, under "s.li.k.<code>"
var named = { 40: "Enter", 41: "Esc", 42: "Backspace", 43: "Tab", 45: "-", 46: "=", 47: "[", 48: "]", 49: "\\", 50: "#", 51: ";", 52: "'", 53: "`", 54: ",", 55: ".", 56: "/", 57: "Caps Lock",
  70: "Print Screen", 71: "Scroll Lock", 72: "Pause", 73: "Insert", 74: "Home", 75: "Page Up", 76: "Delete", 77: "End", 78: "Page Down", 83: "Num Lock", 84: "Num /", 85: "Num *", 86: "Num -", 87: "Num +", 88: "Num Enter", 99: "Num .", 100: "\\ ISO", 101: "Menu", 135: "/ ABNT2", 136: "Kana", 137: "¥", 138: "Henkan", 139: "Muhenkan" }
for (var i = 0; i < 26; i++) named[4 + i] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".charAt(i)
for (i = 0; i < 10; i++) { named[30 + i] = "1234567890".charAt(i); named[89 + i] = "Num " + "1234567890".charAt(i) }
for (i = 1; i <= 24; i++) named[i <= 12 ? 57 + i : 91 + i] = "F" + i
// On a cap there is little room.
var short_ = { 57: "Caps", 70: "Prt", 71: "Scr", 73: "Ins", 75: "PgUp", 76: "Del", 78: "PgDn", 79: "→", 80: "←", 81: "↓", 82: "↑", 44: "", 224: "Ctrl", 225: "Shift", 226: "Alt", 227: "Super", 228: "Ctrl", 229: "Shift", 230: "Alt", 231: "Super", 83: "Num", 84: "/", 85: "*", 86: "-", 87: "+", 88: "Enter", 99: ".", 136: "かな", 138: "変換", 139: "無変換" }
for (i = 0; i < 10; i++) short_[89 + i] = "1234567890".charAt(i)

function run(a, b) { var r = []; for (var i = a; i <= b; i++) r.push(i); return r }
var groups = [["letters", run(4, 29)], ["numbers", run(30, 39).concat(run(45, 49), run(51, 56), [50, 100, 135, 137])], ["functions", run(58, 69).concat(run(104, 115))], ["moves", [41, 43, 57, 44, 40, 42, 73, 76, 74, 77, 75, 78, 80, 82, 81, 79, 70, 71, 72, 101]], ["held", run(224, 231)], ["pad", run(83, 99)]]
var media = [205, 181, 182, 183, 226, 233, 234, 111, 112, 402, 394, 404, 545, 547, 548, 551, 387]

// ---- the codes of the kernel for the keys of a real keyboard, to know which one was pressed
var pressed = { 1: 41, 14: 42, 15: 43, 28: 40, 29: 224, 42: 225, 54: 229, 56: 226, 57: 44, 58: 57, 12: 45, 13: 46, 26: 47, 27: 48, 43: 49, 39: 51, 40: 52, 41: 53, 51: 54, 52: 55, 53: 56, 86: 100, 89: 135, 124: 137, 97: 228, 100: 230, 125: 227, 126: 231, 127: 101,
  99: 70, 70: 71, 119: 72, 110: 73, 102: 74, 104: 75, 111: 76, 107: 77, 109: 78, 106: 79, 105: 80, 108: 81, 103: 82, 69: 83, 98: 84, 55: 85, 74: 86, 78: 87, 96: 88, 83: 99, 82: 98, 79: 89, 80: 90, 81: 91, 75: 92, 76: 93, 77: 94, 71: 95, 72: 96, 73: 97, 87: 68, 88: 69 }
;["16QWERTYUIOP", "30ASDFGHJKL", "44ZXCVBNM"].forEach(function(r) { for (var k = 2; k < r.length; k++) pressed[Number(r.slice(0, 2)) + k - 2] = 4 + r.charCodeAt(k) - 65 })
for (i = 0; i < 10; i++) { pressed[2 + i] = 30 + i; pressed[59 + i] = 58 + i }
function typed(scan) { return pressed[scan - 8] || 0 }
// The ones that are held come first, and there is room for three.
function combined(codes) { return codes.filter(function(c) { return c >= 224 }).concat(codes.filter(function(c) { return c < 224 })).slice(0, 3) }

// ---- where the keys are: [place in the keyboard's own table, width], and a gap where there is no place
var rows = [
  [[0, 1], [-1, .5], [6, 1], [12, 1], [18, 1], [24, 1], [-1, .25], [30, 1], [36, 1], [42, 1], [48, 1], [-1, .25], [54, 1], [60, 1], [66, 1], [72, 1], [-1, .25], [78, 1], [84, 1]],
  [[1, 1], [7, 1], [13, 1], [19, 1], [25, 1], [31, 1], [37, 1], [43, 1], [49, 1], [55, 1], [61, 1], [67, 1], [73, 1], [79, 2], [-1, .25], [85, 1]],
  [[2, 1.5], [8, 1], [14, 1], [20, 1], [26, 1], [32, 1], [38, 1], [44, 1], [50, 1], [56, 1], [62, 1], [68, 1], [74, 1], [80, 1.5], [-1, .25], [86, 1]],
  [[3, 1.75], [9, 1], [15, 1], [21, 1], [27, 1], [33, 1], [39, 1], [45, 1], [51, 1], [57, 1], [63, 1], [69, 1], [81, 2.25], [-1, .25], [87, 1]],
  [[4, 2.25], [16, 1], [22, 1], [28, 1], [34, 1], [40, 1], [46, 1], [52, 1], [58, 1], [64, 1], [70, 1], [76, 1.75], [-1, .25], [82, 1], [88, 1]],
  [[5, 1.25], [17, 1.25], [23, 1.25], [41, 6.25], [53, 1], [59, 1], [71, 1], [-1, .25], [77, 1], [83, 1], [89, 1]]]
var usual = { 0: 41, 6: 58, 12: 59, 18: 60, 24: 61, 30: 62, 36: 63, 42: 64, 48: 65, 54: 66, 60: 67, 66: 68, 72: 69, 78: 76, 84: 0, 1: 53, 7: 30, 13: 31, 19: 32, 25: 33, 31: 34, 37: 35, 43: 36, 49: 37, 55: 38, 61: 39, 67: 45, 73: 46, 79: 42, 85: 74, 2: 43, 8: 20, 14: 26, 20: 8, 26: 21, 32: 23, 38: 28, 44: 24, 50: 12, 56: 18, 62: 19, 68: 47, 74: 48, 80: 49, 86: 75, 3: 57, 9: 4, 15: 22, 21: 7, 27: 9, 33: 10, 39: 11, 45: 13, 51: 14, 57: 15, 63: 51, 69: 52, 81: 40, 87: 78, 4: 225, 16: 29, 22: 27, 28: 6, 34: 25, 40: 5, 46: 17, 52: 16, 58: 54, 64: 55, 70: 56, 76: 229, 82: 82, 88: 77, 5: 224, 17: 227, 23: 226, 41: 44, 53: 230, 59: 0, 71: 228, 77: 80, 83: 81, 89: 79 }
// The drawing of a keyboard of 75%: { at, x, y, w, h, code, knob }. The row of the functions stands a little apart.
function drawing(knob) {
  var all = []
  rows.forEach(function(row, r) {
    var x = 0
    row.forEach(function(k) { if (k[0] >= 0) all.push({ at: k[0], x: x, y: r ? r + 0.2 : 0, w: k[1], h: 1, code: k[0] === 84 && !knob ? 73 : usual[k[0]], knob: knob && k[0] === 84, fn: k[0] === 59 }); x += k[1] })
  })
  return all
}

// ---- its effects: [number, name, steps of speed, has a colour, how many directions, how it is drawn, turned the other way]
function effect(list, mode) { return list.find(function(m) { return m[0] === mode }) || [mode, "", 4, true, 0, 1] }

// ---- colours
function hex(c) { return ("0" + Math.round(c.r * 255).toString(16)).slice(-2) + ("0" + Math.round(c.g * 255).toString(16)).slice(-2) + ("0" + Math.round(c.b * 255).toString(16)).slice(-2) }
function near(tone, by) { return Qt.hsva((Math.max(0, tone.hsvHue) + by + 1) % 1, tone.hsvSaturation, Math.max(0.85, tone.hsvValue), 1) }

// ---- finding out which keyboard it is: where a key is asked for, and what the ones that were pressed mean
// Each of them is a place that every keyboard has, so the answer is the key that is there.
function aim(keys, what) {
  var of = function(c) { return keys.findIndex(function(k) { return k.code === c }) }, far = function(f) { var b = -1; keys.forEach(function(k, i) { if (b < 0 || f(k) > f(keys[b])) b = i }); return b }
  if (what === "under") { var e = of(41); return keys.findIndex(function(k) { return e >= 0 && k.x < 0.3 && k.y > keys[e].y && k.y < keys[e].y + 1.9 && (k.code === 53 || k.code === 43) }) }
  if (what === "last") return far(function(k) { return (k.y + k.h) * 100 + k.x })
  if (what === "top") return far(function(k) { return k.x - k.y * 100 })
  if (what === "z") return of(100) >= 0 ? of(100) : of(225)
  return of(135) >= 0 ? of(135) : of(56)
}
// The next question, given what was answered; none when it is known.
function question(said) {
  if (said.under === undefined) return "under"
  if (said.last === undefined) return "last"
  if (said.top === undefined && said.under === 53) return "top"
  if (said.z === undefined) return "z"
  return said.slash === undefined ? "slash" : ""
}
function verdict(said) {
  var pad = said.last === 88 || said.last === 99, arrows = said.last === 79, edge = said.top === 72 || said.top === 71
  var size = said.under !== 53 ? arrows ? "65" : "60" : pad ? edge || said.top === 86 || said.top === 83 ? "full" : "96" : edge ? "tkl" : "75"
  return [size, said.slash === 135 ? said.z === 100 ? "abnt" : "jis" : said.z === 100 ? "iso" : "ansi"]
}
