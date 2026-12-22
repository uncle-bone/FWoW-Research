// Replay hit-ring check. Run in the browser console on a replay page served by
// 'npm run dev' (the probe it reads exists only in development builds).
// It clicks every mechanic, jumps to its first impact and checks each red ring sits on
// the hit player, or where that player stood when hit (knockbacks move them after).
(async () => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const rows = [...document.querySelectorAll('.mechanic-list .mechanic-row:not(.death-row)')];
  const out = { casts: rows.length, withHits: 0, ok: 0, rings: 0, onPlayer: 0, atHitSpot: 0, bad: [] };
  for (const row of rows) {
    row.click(); await sleep(120);
    const jump = document.querySelector('.impact-jump');
    if (!jump) continue;
    out.withHits++; jump.click(); await sleep(250);
    const probe = window.__replayProbe;
    const red = probe.rings.filter(r => r.kind === 0);
    let good = red.length > 0;
    for (const r of red) {
      out.rings++;
      const pin = probe.pins.find(p => p.id === r.id);
      const dPin = pin ? Math.hypot(pin.at.x - r.at.x, pin.at.z - r.at.z) : 99;
      const dThen = r.then ? Math.hypot(r.then.x - r.at.x, r.then.z - r.at.z) : 99;
      if (dPin < 1) out.onPlayer++;
      else if (dThen < 1) out.atHitSpot++;
      else { good = false; out.bad.push(`${row.innerText.replace(/\s+/g,' ')}: ring for ${r.id} ${dPin.toFixed(1)} yd from pin, ${dThen.toFixed(1)} yd from hit spot`); }
    }
    if (!red.length) out.bad.push(`${row.innerText.replace(/\s+/g,' ')}: no ring`);
    if (good) out.ok++;
  }
  return out;
})()
