// DB-Builder (addon folder DBBuilder): the finds a player made in game, and back into the game who is logged in, what the server
// has and the points the owner gave. In game nothing can log in by itself: DBBuilderDB.login says "yes", the app asks here.
"use strict";
const fs = require("fs");
const path = require("path");
const lua = require("./lua");
const { replaceFile } = require("./collector");

const KEY = /^(?:[vtre]:[1-9]\d{0,8}|g:[cqoi][1-9]\d{0,8})$/;
const HEAD = "-- written by ForeverDB Sync";
const num = (v) => (Number.isFinite(Number(v)) ? Math.floor(Number(v)) : 0);
const folder = (wow) => path.join(wow, "Interface", "AddOns", "DBBuilder");
const installed = (wow) => !!wow && fs.existsSync(path.join(folder(wow), "DBBuilder.toc"));

// every account's finds together (the first time each was made), and the newest answer about logging in
function read(wow) {
  const root = path.join(wow, "WTF", "Account"), out = { finds: {}, login: "", loginAt: 0 };
  let names = [];
  try { names = fs.readdirSync(root, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name); } catch (e) { return out; }
  for (const n of names) {
    let d;
    try {
      let text = fs.readFileSync(path.join(root, n, "SavedVariables", "DBBuilder.lua"), "utf8");
      if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
      const b = lua.block(text, "DBBuilderDB");
      d = b && lua.parse(b.slice(b.indexOf("{")));
    } catch (e) { continue; }                                  // (none, or being written right now)
    if (!d || typeof d !== "object") continue;
    for (const [k, f] of Object.entries(d.finds && typeof d.finds === "object" ? d.finds : {})) {
      const t = num(f && f.t);
      if (KEY.test(k) && t > 0 && (!Object.hasOwn(out.finds, k) || t < out.finds[k])) out.finds[k] = t;
    }
    if ((d.login === "yes" || d.login === "no") && num(d.loginAt) > out.loginAt) { out.login = d.login; out.loginAt = num(d.loginAt); }
  }
  return out;
}
const str = (s) => '"' + String(s == null ? "" : s).replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\|/g, "||").slice(0, 80) + '"';
// what the game reads at the next /reload; null = nobody is logged in (no = the question that was answered with a no)
function text(me, no) {
  if (!me) return HEAD + `\nDBBuilderSync = { on = false, no = ${num(no)} }\n`;
  return HEAD + `\nDBBuilderSync = { on = true, nick = ${str(me.nick)}, at = ${num(me.at)}, points = ${num(me.points)}, sent = {\n`
    + Object.keys(me.sent).filter((k) => KEY.test(k)).sort().map((k) => `  ["${k}"] = 1,\n`).join("") + "} }\n";
}
// (without the time: a file is only written when something else in it is new)
const same = (a, b) => a.replace(/ at = \d+,/, "") === b.replace(/ at = \d+,/, "");
function write(wow, me, no) {
  if (!installed(wow)) return false;
  const file = path.join(folder(wow), "Sync.lua"), next = text(me, no);
  let was = "";
  try { was = fs.readFileSync(file, "utf8"); } catch (e) { /* none yet */ }
  if (same(was, next)) return false;
  fs.writeFileSync(file + ".tmp", next);
  replaceFile(file + ".tmp", file);
  return true;
}
module.exports = { read, write, text, installed, KEY };
