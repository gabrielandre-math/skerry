.pragma library

var weekdays = [
  ["sunday", "domingo"], ["monday", "segunda"], ["tuesday", "terca"], ["wednesday", "quarta"],
  ["thursday", "quinta"], ["friday", "sexta"], ["saturday", "sabado"]
]

// The letters without their marks, one for one: what was composed (Korean, Japanese) is composed again.
function plain(s) { return String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[\u02bb\u02bc\u2018\u2019]/g, "'").normalize("NFC") }
function pad(n) { return (n < 10 ? "0" : "") + n }
function dayKey(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) }
function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }

// A word of the language in use, with the small word before it and the ending it takes ("on friday", "в пятницу"). Where words are
// not set apart, it is found anywhere.
function called(name) {
  var w = plain(name).trim().toLowerCase().replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  if (!w) return null
  if (/[\u3040-\u9fff\uac00-\ud7af]/.test(w)) return new RegExp(w, "i")
  return new RegExp("\\s(?:(?:am|an|de|den|el|en|i|il|kl|la|le|na|on|op|pa|u|um|v|ve|vo|w|we|в|во|на|у) )?" + (w.length > 4 ? w.slice(0, -1) + "\\S{0,3}" : w) + "(?=\\s)", "i")
}

// "dentist tomorrow at 3pm", "call bank friday 9:30", "lunch 12/01 13h"
// `words` are those of a third language: { today, tomorrow, days: [sunday, ...] }
function event(text, now, fallbackDay, words) {
  var rest = " " + String(text || "").trim() + " "
  var flat = plain(rest)
  var day = fallbackDay || dayKey(now)
  var time = ""

  function cut(match) {
    rest = rest.slice(0, match.index) + " " + rest.slice(match.index + match[0].length)
    flat = plain(rest)
  }

  function find(name) { var r = called(name); return r ? r.exec(flat) : null }

  var m = /\s(?:as |at |a )?(\d{1,2})(?::(\d{2})|h(\d{2})?|\s?([ap]m)|\s?uhr|[時点點시])(?=\s)/i.exec(flat)
  if (m) {
    var hour = Number(m[1]), minute = Number(m[2] || m[3] || 0)
    var half = (m[4] || "").toLowerCase()
    if (half === "pm" && hour < 12) hour += 12
    if (half === "am" && hour === 12) hour = 0
    if (hour < 24 && minute < 60) { time = pad(hour) + ":" + pad(minute); cut(m) }
  }

  m = /\s(?:depois de amanha|day after tomorrow)(?=\s)/i.exec(flat)
  if (m) { day = dayKey(addDays(now, 2)); cut(m) }
  else if ((m = /\s(?:amanha|tomorrow)(?=\s)/i.exec(flat))) { day = dayKey(addDays(now, 1)); cut(m) }
  else if ((m = /\s(?:hoje|today)(?=\s)/i.exec(flat))) { day = dayKey(now); cut(m) }
  else if ((m = /\s(?:dia |em |on )?(\d{1,2})\/(\d{1,2})(?=\s)/i.exec(flat)) && Number(m[2]) >= 1 && Number(m[2]) <= 12 && Number(m[1]) >= 1 && Number(m[1]) <= 31) {
    var d = new Date(now.getFullYear(), Number(m[2]) - 1, Number(m[1]))
    if (dayKey(d) < dayKey(now)) d = new Date(now.getFullYear() + 1, Number(m[2]) - 1, Number(m[1]))
    day = dayKey(d); cut(m)
  } else if (words && (m = find(words.tomorrow))) { day = dayKey(addDays(now, 1)); cut(m) }
  else if (words && (m = find(words.today))) { day = dayKey(now); cut(m) }
  else {
    for (var i = 0; i < 7; i++) {
      m = new RegExp("\\s(?:na |no |on )?(?:" + weekdays[i].join("|") + ")(?:-feira)?(?=\\s)", "i").exec(flat) || (words ? find(words.days[i]) : null)
      if (!m) continue
      day = dayKey(addDays(now, ((i - now.getDay() + 7) % 7) || 7)); cut(m)
      break
    }
  }
  return { title: rest.replace(/\s+/g, " ").trim().slice(0, 120), day: day, time: time }
}

// Arithmetic only: numbers, + - * / ^ % and brackets. Null when it is not a sum.
function sum(text) {
  var s = String(text || "").replace(/,/g, ".").replace(/[x×]/gi, "*").replace(/÷/g, "/").replace(/\s+/g, "")
  if (!/^[\d.+\-*\/^%()]+$/.test(s) || !/\d/.test(s) || !/[+\-*\/^%]/.test(s.slice(1))) return null
  var i = 0
  function expr() { var v = term(); while (s[i] === "+" || s[i] === "-") { var o = s[i++]; var r = term(); v = o === "+" ? v + r : v - r } return v }
  function term() { var v = power(); while (s[i] === "*" || s[i] === "/") { var o = s[i++]; var r = power(); v = o === "*" ? v * r : v / r } return v }
  function power() { var v = unary(); if (s[i] === "^") { i++; return Math.pow(v, power()) } return v }
  function unary() { if (s[i] === "-") { i++; return -unary() } if (s[i] === "+") { i++; return unary() } return atom() }
  function atom() {
    var v
    if (s[i] === "(") { i++; v = expr(); if (s[i++] !== ")") throw 0 }
    else { var m = /^(\d+\.?\d*|\.\d+)/.exec(s.slice(i)); if (!m) throw 0; i += m[0].length; v = Number(m[0]) }
    while (s[i] === "%") { i++; v /= 100 }
    return v
  }
  try { var v = expr(); return i === s.length && isFinite(v) ? Math.round(v * 1e10) / 1e10 : null } catch (e) { return null }
}

function clock(seconds) {
  var s = Math.max(0, Math.floor(seconds)), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
  return (h ? h + ":" + pad(m) : m) + ":" + pad(s % 60)
}
