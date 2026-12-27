// What is different on Linux (1.0.38): where the game sits in Wine / Lutris / Bottles / Steam prefixes, how to see it run,
// starting with the computer, and swapping the AppImage for a newer one.
"use strict";
const fs = require("fs");
const path = require("path");
const os = require("os");

const GAME = ["Program Files (x86)/World of Warcraft", "Program Files/World of Warcraft", "World of Warcraft", "Games/World of Warcraft"];
const dirs = (p) => { try { return fs.readdirSync(p, { withFileTypes: true }).filter((d) => d.isDirectory() || d.isSymbolicLink()).map((d) => path.join(p, d.name)); } catch (e) { return []; } };

// every place a Wine prefix usually is, below this home folder
function prefixes(home = os.homedir()) {
  const steam = [".steam/steam", ".steam/root", ".local/share/Steam", ".var/app/com.valvesoftware.Steam/.local/share/Steam"];
  const bottles = [".local/share/bottles/bottles", ".var/app/com.usebottles.bottles/data/bottles/bottles"];
  return [path.join(home, ".wine"), ...dirs(path.join(home, "Games")), ...dirs(path.join(home, "Faugus")), ...dirs(path.join(home, ".local/share/wineprefixes")),
    ...bottles.flatMap((b) => dirs(path.join(home, b))),
    ...steam.flatMap((s) => dirs(path.join(home, s, "steamapps/compatdata")).map((d) => path.join(d, "pfx")))];
}
function guessWowPaths(home = os.homedir()) {
  const out = [];
  for (const p of prefixes(home)) for (const g of GAME) out.push(path.join(p, "drive_c", g, "_forever_"));
  for (const g of ["Games/World of Warcraft", "World of Warcraft"]) out.push(path.join(home, g, "_forever_"));      // outside a prefix
  return out;
}

// is a process with this name / command line the game? (WowUp is an addon manager, not the game)
const isGame = (name) => /(^|[\\/])wow(?!up)[\w\- ]*\.exe$/i.test(String(name || "").trim());
// (Wine shows the .exe it runs as the first word of the command line)
function gameRunning(proc = "/proc", failed = false) {
  let ids = [];
  try { ids = fs.readdirSync(proc).filter((d) => /^\d+$/.test(d)); } catch (e) { return failed; }
  for (const id of ids) {
    try { if (fs.readFileSync(path.join(proc, id, "cmdline"), "utf8").split("\0").slice(0, 3).some(isGame)) return true; } catch (e) { /* gone, or not ours */ }
  }
  return false;
}

// "Start with the computer": an entry in the desktop's autostart folder (Electron's own setting does nothing on Linux)
const autostartFile = (home, env) => path.join(env.XDG_CONFIG_HOME || path.join(home, ".config"), "autostart", "foreverdb-sync.desktop");
function autostart(on, exe, home = os.homedir(), env = process.env, flags = []) {
  const f = autostartFile(home, env);
  try {
    if (!on || !exe) { fs.rmSync(f, { force: true }); return false; }
    // (in a .desktop file: \ " ` $ are escaped inside the quotes, and % is doubled)
    const quoted = '"' + exe.replace(/([\\"`$])/g, "\\$1").replace(/\\/g, "\\\\").replace(/%/g, "%%") + '"';
    const start = [quoted, ...flags, "--hidden"].join(" ");
    const text = `[Desktop Entry]\nType=Application\nName=ForeverDB Sync\nExec=${start}\nTerminal=false\nX-GNOME-Autostart-enabled=true\n`;
    fs.mkdirSync(path.dirname(f), { recursive: true });
    let had = ""; try { had = fs.readFileSync(f, "utf8"); } catch (e) { /* new */ }
    if (had !== text) fs.writeFileSync(f, text);
    return true;
  } catch (e) { return false; }
}

// what this copy had to be started with (no Electron sandbox on this system, no FUSE): the next start needs it too
function startFlags(argv = process.argv, env = process.env) {
  const out = [];
  if (env.APPIMAGE && (env.APPIMAGE_EXTRACT_AND_RUN || !/\/\.mount_/.test(env.APPDIR || "/.mount_"))) out.push("--appimage-extract-and-run");
  if (argv.includes("--no-sandbox")) out.push("--no-sandbox");
  return out;
}

// put the downloaded AppImage in the running one's place (the old one keeps running until the app restarts). -> its path
function replaceAppImage(current, downloaded) {
  if (!current || !fs.existsSync(current)) throw new Error("This copy can't replace itself - download the new AppImage from GitHub.");
  const tmp = current + ".new";
  try {
    fs.copyFileSync(downloaded, tmp);
    fs.chmodSync(tmp, 0o755);
    fs.renameSync(tmp, current);
    fs.rmSync(downloaded, { force: true });
  } catch (e) { fs.rmSync(tmp, { force: true }); throw e; }
  return current;
}

module.exports = { prefixes, guessWowPaths, isGame, gameRunning, autostart, autostartFile, startFlags, replaceAppImage };
