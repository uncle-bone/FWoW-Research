// The owner's own Questicus recordings (QuesticusCollect in each WoW account's SavedVariables\Questicus.lua), sent by his
// app (requests-sync-app R-11: the PC script sync-recordings.ps1 that sent them stopped on 2026-12-15). Each account is
// named as that script named it - the first 12 hex of SHA-256 of the account folder's name - so the build carries on with
// recorded/qrec-<hash>. Only that one block goes out, without its working list ("recent"); never settings or anything else.
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const lua = require("./lua");

const acctHash = (name) => crypto.createHash("sha256").update(String(name), "utf8").digest("hex").slice(0, 12);

// [{ acct, text, sum }] for every account that has a recording
function read(wowPath) {
  const root = path.join(wowPath, "WTF", "Account");
  let names = [];
  try { names = fs.readdirSync(root, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name); } catch (e) { return []; }
  const out = [];
  for (const n of names) {
    let text;
    try { text = fs.readFileSync(path.join(root, n, "SavedVariables", "Questicus.lua"), "utf8"); } catch (e) { continue; }
    let b = lua.block(text.replace(/^\uFEFF/, ""), "QuesticusCollect");
    if (!b) continue;
    b = lua.dropKey(b, "recent");
    out.push({ acct: acctHash(n), text: b, sum: crypto.createHash("sha256").update(b).digest("hex") });
  }
  return out;
}

module.exports = { read, acctHash };
