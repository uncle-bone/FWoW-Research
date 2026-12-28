(() => {
  const ICON = (name, size = 'large') => `https://wow.zamimg.com/images/wow/icons/${size}/${name}.jpg`;
  const IMG = {
    logo: 'assets/img/wow-forever-logo.png',
    hero: 'assets/img/hero.webp',
    raid: 'assets/img/banner-raid.webp',
    // official Blizzard role icons (LFG atlas), served by Wowhead's CDN like the class icons
    role: (r) => `https://wow.zamimg.com/images/wow/TextureAtlas/live/ui-lfg-roleicon-${r}.webp`
  };
  const TIERS = ['S', 'A', 'B', 'C', 'D'];
  const ROLES = ['dps', 'tank', 'healer'];
  const CLASSES = window.FT_CLASSES;
  const SPECS = window.FT_SPECS;
  const META = window.FT_META;
  const I18N = window.FT_I18N;

  const state = { lang: pickLang(), role: 'all', cls: null, q: '', bis: null, items: null, mode: localStorage.getItem('ft-mode') === 'pvp' ? 'pvp' : 'pve' };

  function pickLang() {
    const saved = localStorage.getItem('ft-lang');
    if (saved === 'pt' || saved === 'en') return saved;
    const langs = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || 'en'];
    return langs.some(l => /^pt\b/i.test(l)) ? 'pt' : 'en';
  }
  const t = (k) => k.split('.').reduce((o, p) => (o ? o[p] : undefined), I18N[state.lang]) ?? k;
  const L = (o) => (o ? o[state.lang] || o.en : '');
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const svg = (id, cls = 'ico') => `<svg class="${cls}" aria-hidden="true"><use href="#i-${id}"/></svg>`;
  const itemUrl = (id) => `https://www.wowhead.com/forever/${state.lang === 'pt' ? 'pt/' : ''}item=${id}`;
  const fmtDate = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString(state.lang === 'pt' ? 'pt-BR' : 'en-US', { day: '2-digit', month: 'short' });
  // The date the site shows as "updated": the newest of the numbers the bots publish (logs, sims, sim gear), in the visitor's time zone.
  const siteUpdated = () => {
    const at = [state.logs, state.sims, state.gear].map((d) => Date.parse(d?.generated)).filter(Boolean);
    return at.length ? new Date(Math.max(...at)).toLocaleDateString(state.lang === 'pt' ? 'pt-BR' : 'en-US', { day: '2-digit', month: 'short' }) : fmtDate(META.updated);
  };
  const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

  // role icon: generated 3D art, with an SVG fallback if the image is missing
  const roleImg = (r, size) => `<img src="${IMG.role(r)}" alt="" width="${size}" height="${size}" onerror="this.outerHTML='${svg(r).replace(/"/g, '&quot;')}'">`;

  const app = document.getElementById('app');

  async function loadData() {
    if (state.bis) return;
    const opt = (u) => fetch(u).then(r => (r.ok ? r.json() : null)).catch(() => null);
    const [bis, items, sims, spells, talents, pvp, tbuilds, stats, enchants, raids, logs, gear, itemSrc] = await Promise.all([
      fetch('data/bis.json').then(r => r.json()),
      fetch('data/items.json').then(r => r.json()),
      opt('data/sims.json'), opt('data/spells.json'), opt('data/talents.json'), opt('data/pvp.json'), opt('data/talent-builds.json'), opt('data/stats.json'), opt('data/enchants.json'), opt('data/raids.json'), opt('data/logs.json'), opt('data/gear.json'), opt('data/item-src.json')
    ]);
    state.bis = bis; state.items = items; state.sims = sims; state.spells = spells || {}; state.talents = talents; state.pvp = pvp; state.tbuilds = tbuilds; state.stats = stats; state.enchants = enchants; state.raids = raids; state.logs = logs; state.gear = gear; state.itemSrc = itemSrc || {};
    rateSpecs();
  }

  /* Tiers come from the numbers: each spec gets a 0-100 score, the mean of what it has of
     - logs: its Warcraft Logs value (median of the top parses per boss, data/logs.json) in % of the best spec of its role;
     - sim:  its best WoWSims build in % of the best spec of its role (tanks: damage taken, lower is better).
     S >= 95, A >= 85, B >= 75, C >= 65, D below. A spec with neither keeps Wowhead's tier (s.tierWH holds it). */
  const TIER_CUT = [['S', 95], ['A', 85], ['B', 75], ['C', 65], ['D', -Infinity]];
  const logsOf = (id) => (state.logs && state.logs.specs[id]) || null;
  function rateSpecs() {
    const reg = SPECS.filter(s => !s.exp);
    ['dps', 'tank', 'healer'].forEach(role => {
      const rs = reg.filter(s => s.role === role), m = METRIC[role];
      const topLog = Math.max(0, ...rs.map(s => (logsOf(s.id) || {}).value || 0));
      const sims = rs.map(s => simBest(s.id)).filter(Boolean).map(b => b[m]).filter(v => v > 0);
      const topSim = sims.length ? (lowerBetter(role) ? Math.min(...sims) : Math.max(...sims)) : 0;
      SPECS.filter(s => s.role === role).forEach(s => {
        if (!s.tierWH) s.tierWH = s.tier;
        const L = logsOf(s.id), b = simBest(s.id, !!s.exp);
        const logs = L && topLog ? Math.min(100, (L.value / topLog) * 100) : null;
        const sim = b && b[m] && topSim ? Math.min(100, lowerBetter(role) ? (topSim / b[m]) * 100 : (b[m] / topSim) * 100) : null;
        const parts = [logs, sim].filter(v => v != null);
        s.rate = parts.length ? { score: parts.reduce((a, c) => a + c, 0) / parts.length, logs, sim } : null;
        s.tier = s.rate ? TIER_CUT.find(([, c]) => s.rate.score >= c)[0] : s.tierWH;
      });
    });
  }
  const specScore = (s) => (s.rate ? s.rate.score : -Infinity);

  /* ---------------- sim numbers ----------------
     data/sims.json comes from tools/sims/run.py (WoWSims Forever, one shared raid scenario).
     DPS specs rank by DPS, healers by HPS (heals + absorbs), tanks by damage taken per second (lower is better). */
  const METRIC = { dps: 'dps', healer: 'hps', tank: 'dtps' };
  const lowerBetter = (role) => role === 'tank';
  const fmtN = (n) => Math.round(n).toLocaleString(state.lang === 'pt' ? 'pt-BR' : 'en-US');
  const simBuilds = (specId) => (state.sims ? state.sims.builds.filter(b => b.spec === specId) : []);
  function simBest(specId, withExp = false) {
    const list = simBuilds(specId).filter(b => withExp || !b.exp);
    if (!list.length) return null;
    const m = METRIC[list[0].role];
    return list.reduce((a, b) => ((lowerBetter(b.role) ? b[m] < a[m] : b[m] > a[m]) ? b : a));
  }
  function roleBoard(role) {
    // best regular build of every spec of the role, best first
    const rows = SPECS.filter(x => x.role === role && !x.exp).map(x => ({ spec: x, b: simBest(x.id) })).filter(r => r.b);
    const m = METRIC[role];
    rows.sort((a, b) => (lowerBetter(role) ? a.b[m] - b.b[m] : b.b[m] - a.b[m]));
    return rows;
  }
  function barPct(role, v) {
    const rows = roleBoard(role);
    if (!rows.length || !v) return 0;
    const m = METRIC[role], top = rows[0].b[m];
    return Math.max(4, Math.min(100, lowerBetter(role) ? (top / v) * 100 : (v / top) * 100));
  }
  const metricLabel = (role) => t('m_' + METRIC[role]);

  /* ---------------- chrome ---------------- */
  function renderChrome() {
    document.documentElement.lang = state.lang === 'pt' ? 'pt-BR' : 'en';
    const set = (id, k) => { const el = document.getElementById(id); if (el) el.textContent = t(k); };
    set('nav-tiers', 'nav_tiers'); set('nav-roles', 'nav_roles'); set('nav-method', 'nav_method');
    set('foot-l-tiers', 'nav_tiers'); set('foot-l-roles', 'nav_roles'); set('foot-l-method', 'nav_method');
    set('foot-h-site', 'foot_h_site'); set('foot-h-src', 'foot_h_src');
    set('foot-a', 'foot_a'); set('foot-b', 'foot_b'); set('foot-c', 'foot_c'); set('foot-copy', 'foot_copy'); set('foot-tag', 'foot_tag');
    document.querySelectorAll('.lang button').forEach(b => b.classList.toggle('on', b.dataset.lang === state.lang));
  }

  /* ---------------- home ---------------- */
  /* ---------------- PvP consensus ----------------
     data/pvp.json holds each fan site's PvP letters. No sim, log or official source ranks PvP in Forever,
     so the site averages them (S=4 ... D/F=0) and flags specs the sites disagree on. */
  function pvpOf(specId) {
    if (!state.pvp) return null;
    const sc = state.pvp.scale;
    const votes = state.pvp.sources.filter(x => x.ranks[specId]).map(x => ({ src: x, l: x.ranks[specId], v: sc[x.ranks[specId]] }));
    if (votes.length < 3) return votes.length ? { votes, avg: null } : null;
    const avg = votes.reduce((a, b) => a + b.v, 0) / votes.length;
    const vs = votes.map(x => x.v), spread = Math.max(...vs) - Math.min(...vs);
    // cuts: S needs nearly every site at S or A; 'split' means some site is 3+ letters away from another (S vs C)
    const tier = avg >= 3.3 ? 'S' : avg >= 2.75 ? 'A' : avg >= 2 ? 'B' : avg >= 1.4 ? 'C' : 'D';
    return { votes, avg, spread, tier, split: spread >= 3 };
  }
  const fmt1 = (n) => n.toLocaleString(state.lang === 'pt' ? 'pt-BR' : 'en-US', { minimumFractionDigits: 1, maximumFractionDigits: 1 });

  function pvpCard(s, i, p) {
    const c = CLASSES[s.cls];
    return `<a class="spec-card reveal" style="--c:${c.color};--d:${(i * 0.02).toFixed(2)}s" href="#/spec/${s.id}">
      <span class="ic"><img class="sp" src="${ICON(s.icon)}" alt="" loading="lazy" width="46" height="46"><img class="cl" src="${ICON(c.icon, 'small')}" alt="" loading="lazy"></span>
      <span class="t"><b>${esc(L(s.name))}${p.split ? ` <i class="split-badge" title="${esc(t('pvp_split_hint'))}">≠ <span>${t('pvp_split')}</span></i>` : ''}</b><span>${esc(L(c.name))}</span></span>
      <span class="num" title="${esc(t('pvp_avg'))}"><b>${fmt1(p.avg)}</b><small>${t('pvp_of4')}</small></span>
      <span class="role" title="${esc(t('role_' + s.role))}">${roleImg(s.role, 26)}</span>
      <span class="bar"><i style="width:${Math.max(4, p.avg / 4 * 100).toFixed(1)}%"></i></span>
    </a>`;
  }

  function specCard(s, i = 0, build = null) {
    const c = CLASSES[s.cls];
    const b = build || simBest(s.id, !!s.exp);
    const m = METRIC[s.role];
    const lg = build ? null : logsOf(s.id);
    const simTxt = b && b[m] ? `${fmtN(b[m])} ${t('u_' + m)}` : '';
    const num = lg
      ? `<span class="num" title="${esc(t('card_logs_t'))}"><b>${fmtN(lg.value)}</b><small>${t('u_' + lg.metric)} · logs</small>${simTxt ? `<small class="n2">sim ${simTxt}</small>` : ''}</span>`
      : b && b[m] ? `<span class="num" title="${esc(metricLabel(s.role))}"><b>${fmtN(b[m])}</b><small>${t('u_' + m)} · sim</small></span>`
        : `<span class="num none"><small>${t('no_sim_short')}</small></span>`;
    const bar = !build && s.rate ? s.rate.score : b && b[m] ? barPct(s.role, b[m]) : 0;
    const sub = build ? esc(build.name) : esc(L(c.name));
    const isExp = !!(s.exp || (b && b.exp));
    return `<a class="spec-card reveal${b || lg ? '' : ' nosim'}${isExp ? ' is-exp' : ''}" style="--c:${c.color};--d:${(i * 0.02).toFixed(2)}s" href="#/spec/${s.id}${build ? '?b=' + build.id : ''}">
      <span class="ic"><img class="sp" src="${ICON(s.icon)}" alt="" loading="lazy" width="46" height="46"><img class="cl" src="${ICON(c.icon, 'small')}" alt="" loading="lazy"></span>
      <span class="t"><b>${esc(L(s.name))}${isExp ? ` <i class="exp-badge" title="${esc(t('exp_hint'))}">${svg('flask')}<span>${t('exp_short')}</span></i>` : ''}</b><span>${sub}</span></span>
      ${num}
      <span class="role" title="${esc(t('role_' + s.role))}">${roleImg(s.role, 26)}</span>
      ${bar ? `<span class="bar"><i style="width:${Math.max(4, bar).toFixed(1)}%"></i></span>` : ''}
    </a>`;
  }

  function home() {
    const nItems = state.bis ? new Set(Object.values(state.bis).flatMap(b => b.slots.flatMap(s => s.items.map(i => i.id)))).size : 0;
    const orbit = Object.entries(CLASSES).map(([k, c], i, a) =>
      `<div class="orb" style="--c:${c.color}"><a href="#tierlist" data-cls="${k}" aria-label="${esc(L(c.name))}"><img src="${ICON(c.icon)}" alt="" width="64" height="64" draggable="false"></a><span class="orb-name">${esc(L(c.name))}</span></div>`).join('');
    const count = (r) => SPECS.filter(s => s.role === r).length;
    // The role's first spec in the tier list: highest tier, then the sim number, the order the list shows.
    const top = (r) => SPECS.filter(s => s.role === r && !s.exp)
      .sort((a, b) => TIERS.indexOf(a.tier) - TIERS.indexOf(b.tier) || specScore(b) - specScore(a))[0];

    app.innerHTML = `
    <header class="hero">
      <div class="hero-art" style="background-image:url('${IMG.hero}')"></div>
      <div class="wrap hero-inner">
        <div class="orbit-stage" id="orbit-stage">
          <div class="orbit-floor"></div>
          <img class="logo-core" src="${IMG.logo}" alt="World of Warcraft: Forever">
          <svg class="orbit-ring" aria-hidden="true"><ellipse id="orbit-ring"/></svg>
          <div class="orbit" id="orbit">${orbit}</div>
        </div>
        <span class="over reveal">${t('hero_over')}</span>
        <h1 class="h-xl reveal" style="--d:.06s">${t('hero_t1')} <span>${t('hero_t2')}</span></h1>
        <p class="sub reveal" style="--d:.12s">${t('hero_sub')}</p>
        <div class="hero-cta reveal" style="--d:.18s">
          <a class="btn btn-ac" href="#tierlist">${t('cta_tiers')} ${svg('arrow')}</a>
          <a class="btn btn-ghost" href="#method">${t('cta_method')}</a>
          <a class="btn btn-ghost" href="ForeverTiers.zip" download title="${esc(t('addon_hint'))}">${t('addon_cta')}</a>
        </div>
        <p class="fan-note">${t('fan_note')}</p>
      </div>
    </header>

    <div class="statbar"><div class="wrap">
      <div class="stat"><b>${SPECS.length}</b><span>${t('st_specs')}</span></div>
      <div class="stat"><b>${nItems}</b><span>${t('st_items')}</span></div>
      <div class="stat"><b>${siteUpdated()}</b><span>${t('st_updated')}</span></div>
      <div class="stat live"><b>3</b><span>${t('st_live')}</span></div>
    </div></div>

    <section class="section" id="roles">
      <div class="wrap">
        <div class="section-head center">
          <span class="over">${t('roles_over')}</span>
          <h2 class="h-lg" style="margin-top:12px">${t('roles_title')}</h2>
          <p class="sub">${t('roles_sub')}</p>
        </div>
        <div class="roles">
          ${ROLES.map((r, i) => {
            const tp = top(r), c = CLASSES[tp.cls];
            return `<button class="role-card reveal ${state.role === r ? 'on' : ''}" data-role="${r}" style="--d:${i * 0.08}s">
              <div class="art">${roleImg(r, 190).replace('<svg class="ico"', '<svg class="fallback"')}</div>
              <div class="body">
                <h3 class="h-md">${t(r)}</h3>
                <div class="meta">
                  <small>${count(r)} ${t('specs_word')}</small>
                  <span class="top">${t('top_pick')}: <img src="${ICON(tp.icon, 'small')}" alt=""> <span style="color:${c.color}">${esc(L(tp.name))}</span></span>
                </div>
              </div>
            </button>`;
          }).join('')}
        </div>
      </div>
    </section>

    <section class="section" id="tierlist" style="padding-top:0">
      <div class="wrap">
        <div class="section-head">
          <span class="over">${t('tl_kicker')}</span>
          <h2 class="h-lg" style="margin-top:12px">${t('tl_title')}</h2>
          <p class="sub" id="tl-sub">${t(state.mode === 'pvp' ? 'tl_sub_pvp' : 'tl_sub')}</p>
          <div class="mode-switch" id="mode-switch" role="tablist">
            <button data-mode="pve" class="${state.mode === 'pve' ? 'on' : ''}">PvE</button><button data-mode="pvp" class="${state.mode === 'pvp' ? 'on' : ''}">PvP</button>
          </div>
        </div>
        <div class="pvp-note" id="pvp-note"${state.mode === 'pvp' ? '' : ' hidden'}></div>
        <div class="filters">
          <div class="tabs" id="role-tabs">
            ${['all', ...ROLES].map(r => `<button data-role="${r}" class="${state.role === r ? 'on' : ''}">${t(r)} <span class="n">${r === 'all' ? SPECS.length : count(r)}</span></button>`).join('')}
          </div>
          <div class="chips ${state.cls ? 'filtered' : ''}" id="cls-chips">
            ${Object.entries(CLASSES).map(([k, c]) => `<button class="chip ${state.cls === k ? 'on' : ''}" style="--c:${c.color}" data-cls="${k}" title="${esc(L(c.name))}"><img src="${ICON(c.icon, 'medium')}" alt="${esc(L(c.name))}"></button>`).join('')}
          </div>
          <label class="search">${svg('search')}<input id="q" type="search" placeholder="${esc(t('search'))}" value="${esc(state.q)}"></label>
        </div>
        <div class="tiers" id="tiers"></div>
      </div>
    </section>

    <section class="banner">
      <div class="banner-art" style="background-image:url('${IMG.raid}')"></div>
      <div class="wrap"><div class="copy">
        <span class="over">${t('raid_over')}</span>
        <h2 class="h-lg" style="margin-top:12px">${t('raid_title')}</h2>
        <div class="raid-list"><span>Barrow Deeps</span><span>Hyjal Summit</span><span>Onyxia's Lair</span></div>
        <p>${t('raid_p')}</p>
        <a class="btn btn-ac" href="#method">${t('raid_cta')} ${svg('arrow')}</a>
      </div></div>
    </section>

    <section class="section" id="method">
      <div class="wrap">
        <div class="section-head">
          <span class="over">${t('m_kicker')}</span>
          <h2 class="h-lg" style="margin-top:12px">${t('m_title')}</h2>
          <p class="sub">${t('m_sub')}</p>
        </div>
        <div class="method">
          <div><div class="num">I</div><h3>${t('m1_t')}</h3><p>${t('m1_p')}</p>
            <div class="links">
              <a class="link-ac" href="${META.sources.dps}" target="_blank" rel="noopener">DPS ${svg('ext')}</a>
              <a class="link-ac" href="${META.sources.tank}" target="_blank" rel="noopener">${t('tank')} ${svg('ext')}</a>
              <a class="link-ac" href="${META.sources.healer}" target="_blank" rel="noopener">${t('healer')} ${svg('ext')}</a>
            </div></div>
          <div><div class="num">II</div><h3>${t('m2_t')}</h3><p>${t('m2_p')}</p>
            <div class="links"><a class="link-ac" href="https://www.wowhead.com/forever/guides/classes" target="_blank" rel="noopener">Wowhead ${svg('ext')}</a></div></div>
          <div><div class="num">III</div><h3>${t('m3_t')}</h3><p>${t('m3_p')}</p>
            <div class="links"><a class="link-ac" href="${itemUrl(12640)}" target="_blank" rel="noopener">${esc(state.items && state.lang === 'pt' && state.items[12640]?.pt || 'Lionheart Helm')} ${svg('ext')}</a></div></div>
          <div><div class="num">IV</div><h3>${t('m4_t')}</h3><p>${t('m4_p')}</p>
            <div class="links"><a class="link-ac" href="https://github.com/wowsims/forever" target="_blank" rel="noopener">WoWSims Forever ${svg('ext')}</a></div></div>
        </div>
      </div>
    </section>`;

    renderTiers();
    bindHome();
    bindOrbit();
  }

  function renderTiers() {
    const q = state.q.trim().toLowerCase();
    const match = (s) => {
      if (state.role !== 'all' && s.role !== state.role) return false;
      if (state.cls && s.cls !== state.cls) return false;
      if (q) {
        const hay = [s.name.en, s.name.pt, CLASSES[s.cls].name.en, CLASSES[s.cls].name.pt].join(' ').toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    };
    let i = 0;
    if (state.mode === 'pvp') return renderPvp(match);
    const score = specScore;
    // Experimental builds sit in the tiers with the regular specs, flagged with a flask badge. They have no logs of their
    // own, so a simmed one is rated on the sim alone (% of the best regular spec of its role), with the same cut-offs.
    const expTier = (role, v) => TIER_CUT.find(([, c]) => barPct(role, v) >= c)[0];
    const exp = [
      ...(state.sims ? state.sims.builds.filter(b => b.exp) : []).map(b => ({ s: SPECS.find(x => x.id === b.spec), b })).filter(r => r.s && match(r.s))
        .map(r => ({ ...r, tier: expTier(r.s.role, r.b[METRIC[r.s.role]]), v: r.b[METRIC[r.s.role]] })),
      ...SPECS.filter(s => s.exp && match(s)).map(s => ({ s, b: simBest(s.id, true), tier: s.tier, v: null }))
        .map(r => (r.b ? { ...r, tier: expTier(r.s.role, r.b[METRIC[r.s.role]]), v: r.b[METRIC[r.s.role]] } : r))
    ];
    document.getElementById('tiers').innerHTML = TIERS.map(tier => {
      // regular specs and experimental builds together, ordered by role then by the number
      const list = [
        ...SPECS.filter(s => s.tier === tier && !s.exp && match(s)).map(s => ({ s, b: null, v: score(s) })),
        ...exp.filter(r => r.tier === tier).map(r => ({ ...r, v: r.v == null ? -Infinity : barPct(r.s.role, r.v) }))
      ].sort((a, b) => (a.s.role === b.s.role ? b.v - a.v : ['dps', 'tank', 'healer'].indexOf(a.s.role) - ['dps', 'tank', 'healer'].indexOf(b.s.role)));
      const nExp = list.filter(r => r.b && r.b.exp || r.s.exp).length;
      return `<div class="tier-row" style="--tc:var(--t-${tier})">
        <div class="tier-label"><b>${tier}</b><small>${list.length} ${t('specs_word')}</small>${nExp ? `<small class="exp-n">${svg('flask')} ${nExp}</small>` : ''}</div>
        <div class="tier-items">${list.length ? list.map(r => specCard(r.s, i++, r.b && r.b.exp ? r.b : null)).join('') : `<span class="tier-empty">${t('empty')}</span>`}</div>
      </div>`;
    }).join('');
  }

  function renderPvp(match) {
    let i = 0;
    const P = state.pvp;
    const note = document.getElementById('pvp-note');
    if (note && P) {
      note.innerHTML = `<b>${t('pvp_note_t')}</b> ${t('pvp_note_p')} ${P.sources.map(x => `<a class="link-ac" href="${x.url}" target="_blank" rel="noopener">${esc(x.name)}</a>`).join(' · ')}`;
    }
    const rows = SPECS.filter(s => !s.exp && match(s)).map(s => ({ s, p: pvpOf(s.id) }));
    const ranked = rows.filter(r => r.p && r.p.avg != null);
    const none = rows.filter(r => !r.p || r.p.avg == null);
    document.getElementById('tiers').innerHTML = TIERS.map(tier => {
      const list = ranked.filter(r => r.p.tier === tier).sort((a, b) => b.p.avg - a.p.avg);
      const nSplit = list.filter(r => r.p.split).length;
      return `<div class="tier-row" style="--tc:var(--t-${tier})">
        <div class="tier-label"><b>${tier}</b><small>${list.length} ${t('specs_word')}</small>${nSplit ? `<small class="exp-n">≠ ${nSplit}</small>` : ''}</div>
        <div class="tier-items">${list.length ? list.map(r => pvpCard(r.s, i++, r.p)).join('') : `<span class="tier-empty">${t('empty')}</span>`}</div>
      </div>`;
    }).join('') + (none.length ? `<div class="tier-row" style="--tc:#555">
        <div class="tier-label"><b>?</b><small>${t('pvp_few')}</small></div>
        <div class="tier-items">${none.map(r => specCard(r.s, i++)).join('')}</div></div>` : '');
  }

  function setMode(m) {
    state.mode = m; localStorage.setItem('ft-mode', m);
    document.querySelectorAll('#mode-switch button').forEach(x => x.classList.toggle('on', x.dataset.mode === m));
    document.getElementById('tl-sub').textContent = t(m === 'pvp' ? 'tl_sub_pvp' : 'tl_sub');
    document.getElementById('pvp-note').hidden = m !== 'pvp';
    renderTiers();
  }

  function setRole(r) {
    state.role = r;
    document.querySelectorAll('#role-tabs button').forEach(x => x.classList.toggle('on', x.dataset.role === r));
    document.querySelectorAll('.role-card').forEach(x => x.classList.toggle('on', x.dataset.role === r));
    renderTiers();
  }
  function setClass(k) {
    state.cls = k;
    const wrap = document.getElementById('cls-chips');
    wrap.classList.toggle('filtered', !!k);
    wrap.querySelectorAll('.chip').forEach(x => x.classList.toggle('on', x.dataset.cls === k));
    renderTiers();
  }

  function bindHome() {
    document.getElementById('role-tabs').addEventListener('click', e => {
      const b = e.target.closest('button'); if (b) setRole(b.dataset.role);
    });
    document.querySelectorAll('.role-card').forEach(b => b.addEventListener('click', () => {
      setRole(state.role === b.dataset.role ? 'all' : b.dataset.role);
      document.getElementById('tierlist').scrollIntoView({ behavior: reduced() ? 'auto' : 'smooth' });
    }));
    document.getElementById('cls-chips').addEventListener('click', e => {
      const b = e.target.closest('button'); if (b) setClass(state.cls === b.dataset.cls ? null : b.dataset.cls);
    });
    document.getElementById('q').addEventListener('input', e => { state.q = e.target.value; renderTiers(); });
    document.getElementById('mode-switch').addEventListener('click', e => {
      const b = e.target.closest('button'); if (b) setMode(b.dataset.mode);
    });
    document.querySelectorAll('.orb a').forEach(a => a.addEventListener('click', () => setClass(a.dataset.cls)));
  }

  /* Orbit: icons travel on an ellipse but always face the viewer (billboards).
     Depth is faked with scale, brightness, blur and z-order, so no icon ever turns
     edge-on. Hover/focus pauses it and names the class; drag flicks it with inertia. */
  let orbitRaf = 0;
  function stopOrbit() { cancelAnimationFrame(orbitRaf); orbitRaf = 0; }

  function bindOrbit() {
    stopOrbit();
    const stage = document.getElementById('orbit-stage');
    if (!stage) return;
    const orbs = [...stage.querySelectorAll('.orb')];
    const ring = document.getElementById('orbit-ring');
    const art = document.querySelector('.hero-art');
    const N = orbs.length, TAU = Math.PI * 2;
    const still = reduced();
    const BASE = still ? 0 : 0.0028;           // rad per frame (~37 s per turn)
    let rot = 0, vel = BASE, hover = null, drag = null, moved = 0;
    let mx = 0, my = 0, tx = 0, ty = 0;        // mouse target / smoothed tilt

    const frame = () => {
      if (!stage.isConnected) return stopOrbit();
      const w = stage.clientWidth, h = stage.clientHeight;
      const small = w < 520;
      const R = Math.min(w * 0.46, 290);
      const RY = R * (0.33 + ty * 0.16);       // mouse Y opens/closes the ellipse
      const roll = tx * 0.14;                  // mouse X rolls the ring plane
      const cy = h * 0.06;
      if (!drag) {
        const target = hover ? 0 : BASE;
        vel += (target - vel) * (hover ? 0.12 : 0.03);
      }
      rot += vel;
      tx += (mx - tx) * 0.06; ty += (my - ty) * 0.06;
      const cr = Math.cos(roll), sr = Math.sin(roll);
      orbs.forEach((o, i) => {
        const a = rot + (i / N) * TAU;
        const x0 = Math.sin(a) * R, z = Math.cos(a), y0 = z * RY + cy;
        const x = x0 * cr - (y0 - cy) * sr, y = x0 * sr + (y0 - cy) * cr + cy;
        const d = (z + 1) / 2;                 // 0 back .. 1 front
        const isH = o === hover;
        const sc = (small ? 0.55 : 0.62) + d * 0.5 + (isH ? 0.22 : 0);
        o.style.transform = `translate3d(${x.toFixed(1)}px, ${y.toFixed(1)}px, 0) scale(${sc.toFixed(3)})`;
        o.style.zIndex = isH ? 300 : z > 0 ? 100 + Math.round(d * 100) : Math.round(d * 40);
        o.style.filter = isH ? 'none' : `brightness(${(0.45 + d * 0.55).toFixed(2)}) blur(${((1 - d) * 1.2).toFixed(2)}px)`;
        o.style.opacity = (0.55 + d * 0.45).toFixed(2);
      });
      if (ring) {
        ring.setAttribute('cx', w / 2); ring.setAttribute('cy', h / 2 + cy);
        ring.setAttribute('rx', R); ring.setAttribute('ry', Math.max(RY, 1));
        ring.setAttribute('transform', `rotate(${(roll * 180 / Math.PI).toFixed(2)} ${w / 2} ${h / 2 + cy})`);
      }
      if (art && !still) art.style.transform = `scale(1.06) translate(${tx * -14}px, ${ty * -10}px)`;
      orbitRaf = requestAnimationFrame(frame);
    };

    orbs.forEach(o => {
      const on = () => { hover = o; stage.classList.add('has-hover'); };
      const off = () => { if (hover === o) hover = null; stage.classList.remove('has-hover'); };
      o.addEventListener('pointerenter', on); o.addEventListener('pointerleave', off);
      o.firstElementChild.addEventListener('focus', on); o.firstElementChild.addEventListener('blur', off);
    });

    // drag / flick to spin
    stage.addEventListener('pointerdown', e => {
      if (e.button !== 0) return;
      drag = { x: e.clientX, last: e.clientX, t: performance.now() }; moved = 0;
      stage.setPointerCapture(e.pointerId);
    });
    stage.addEventListener('pointermove', e => {
      if (!drag) return;
      const dx = e.clientX - drag.last; drag.last = e.clientX;
      moved += Math.abs(dx);
      if (moved > 4) { stage.classList.add('dragging'); hover = null; }
      const dv = dx * 0.006; rot += dv; vel = dv;
    });
    const end = () => {
      if (!drag) return;
      drag = null; stage.classList.remove('dragging');
      vel = Math.max(-0.12, Math.min(0.12, vel));
    };
    stage.addEventListener('pointerup', end); stage.addEventListener('pointercancel', end);
    // a drag must not count as a click on the icon under the pointer
    stage.addEventListener('click', e => { if (moved > 4) { e.preventDefault(); e.stopPropagation(); } }, true);

    window.onmousemove = (e) => { mx = e.clientX / innerWidth - .5; my = e.clientY / innerHeight - .5; };
    frame();
  }

  /* ---------------- spec page ---------------- */
  const SKILL_PT = {
    Blacksmithing: 'Ferraria', Leatherworking: 'Couraria', Tailoring: 'Alfaiataria', Engineering: 'Engenharia',
    Enchanting: 'Encantamento', Jewelcrafting: 'Joalheria', Alchemy: 'Alquimia', Cooking: 'Culinária', Crafted: 'Fabricado'
  };
  const skill = (n) => (state.lang === 'pt' ? SKILL_PT[n] || n : n);
  const itemName = (x) => (state.lang === 'pt' && x.pt ? x.pt : x.n);
  const qc = (q) => `var(--q${q ?? 1})`;
  const missing = (id) => ({ n: `#${id}`, q: 1, ic: 'inv_misc_questionmark' });

  function srcHtml(it) {
    if (!it.src) return it.zone ? `${svg('pin')}<span>${esc(it.zone)}</span>` : '';
    const s = it.src;
    let icon = 'pin', label = s.n;
    if (s.t === 'npc') icon = 'npc';
    if (s.t === 'craft') { icon = 'craft'; label = `${t('craft')}: ${skill(s.n)}`; }
    if (s.t === 'quest') { icon = 'quest'; label = `${t('quest')}: ${s.n}`; }
    if (s.t === 'rep') label = `${t('rep')}: ${s.n}`;
    if (s.t === 'pvp') label = t('src_pvp');
    if (s.n === 'World Drop') label = t('src_world');
    const where = it.zone && (s.t === 'npc' || s.t === 'text') ? ` · ${esc(it.zone)}` : '';
    return `${svg(icon)}<span>${esc(label)}${where}</span>`;
  }
  const srcShort = (a) => {
    if (!a.src) return a.zone || '';
    return a.src.t === 'craft' ? `${t('craft')}: ${skill(a.src.n)}` : a.src.n;
  };

  function slotCard(slot, i) {
    const [top, ...rest] = slot.items;
    const it = state.items[top.id] || missing(top.id);
    const alts = rest.length ? `<details class="alts"><summary><span>+${rest.length} ${rest.length === 1 ? t('alt1') : t('alts')}</span>${svg('chev')}</summary><ul>
      ${rest.map(a => {
        const x = state.items[a.id] || missing(a.id);
        return `<li style="--qc:${qc(x.q)}"><span class="iic"><img src="${ICON(x.ic, 'medium')}" alt="" loading="lazy"></span><div><a href="${itemUrl(a.id)}" target="_blank" rel="noopener">${esc(itemName(x))}</a><small>${esc(srcShort(a))}</small></div><span class="rk ${a.rank}">${t('rk_' + a.rank)}</span></li>`;
      }).join('')}</ul></details>` : '';
    return `<div class="slot reveal" style="--d:${(i * 0.025).toFixed(3)}s">
      <div class="slot-top">
        <div class="slot-name"><span>${esc(t('slots.' + slot.slot))}</span><span class="rk ${top.rank}">${t('rk_' + top.rank)}</span></div>
        <div class="item" style="--qc:${qc(it.q)}">
          <span class="iic"><img src="${ICON(it.ic, 'large')}" alt="" loading="lazy"></span>
          <div><a class="nm" href="${itemUrl(top.id)}" target="_blank" rel="noopener">${esc(itemName(it))}</a>
          <div class="where">${srcHtml(top)}</div></div>
        </div>
      </div>${alts}
    </div>`;
  }

  // Raid loot the spec can use, raid by raid and slot by slot (data/raids.json, from Wowhead's loot guides).
  const RAID_SLOTS = ['head', 'neck', 'shoulders', 'back', 'chest', 'wrists', 'hands', 'waist', 'legs', 'feet', 'rings',
    'trinkets', 'twohand', 'mainhand', 'offhand', 'shield', 'ranged', 'relic'];
  function raidLoot(s) {
    const R = state.raids, ids = R && R.specs[s.id];
    if (!ids || !ids.length) return `<div class="nosim-box"><b>${t('raid_none_t')}</b><p>${t('raid_none_p')}</p></div>`;
    const groups = R.raids.map(r => ({ r, n: 0, slots: {} }));
    ids.forEach(id => {
      const [raid, boss, slot, il] = R.items[id];
      const g = groups.find(x => x.r.id === raid);
      if (!g) return;
      (g.slots[slot] = g.slots[slot] || []).push({ id, boss: g.r.bosses[boss], il });
      g.n++;
    });
    return `<p class="raid-note">${t('raid_note')}</p>` + groups.filter(g => g.n).map(g => `
      <div class="raid-block reveal">
        <div class="raid-h"><h3>${esc(g.r.name)}</h3><small>${g.n} ${t('raid_items')}</small>
          <a class="link-ac" href="${g.r.url}" target="_blank" rel="noopener">${t('raid_src')} ${svg('ext')}</a></div>
        <div class="gear">${RAID_SLOTS.filter(sl => g.slots[sl]).map(sl => `<div class="slot">
          <div class="slot-top"><div class="slot-name"><span>${esc(t('slots.' + sl))}</span><span>${g.slots[sl].length}</span></div></div>
          <ul class="rl">${g.slots[sl].map(x => {
            const it = state.items[x.id] || missing(x.id);
            return `<li style="--qc:${qc(it.q)}"><span class="iic"><img src="${ICON(it.ic, 'medium')}" alt="" loading="lazy"></span><div><a href="${itemUrl(x.id)}" target="_blank" rel="noopener">${esc(itemName(it))}</a><small>${esc(x.boss === 'Trash Drops' ? t('raid_trash') : x.boss)}</small></div>${x.il ? `<span class="il">${t('ilvl')} ${x.il}</span>` : ''}</li>`;
          }).join('')}</ul></div>`).join('')}</div>
      </div>`).join('');
  }

  // Real raid parses from Warcraft Logs (data/logs.json, tools/logs/refresh.py): median of the top parses per boss.
  function logsBlock(s) {
    const L = state.logs, me = L && L.specs[s.id];
    if (!me) return '';
    const loc = state.lang === 'pt' ? 'pt-BR' : 'en-US';
    const board = Object.entries(L.specs).filter(([id]) => { const x = SPECS.find(y => y.id === id); return x && x.role === s.role; })
      .sort((a, b) => b[1].value - a[1].value);
    const rank = board.findIndex(([id]) => id === s.id) + 1;
    const bosses = L.zones.flatMap(z => z.encounters.map(e => ({ z, e, v: me.bosses[e.id] }))).filter(x => x.v);
    const when = new Date(L.generated).toLocaleDateString(loc, { day: '2-digit', month: 'short', year: 'numeric' });
    const unit = t('u_' + me.metric);
    return `<div class="logs reveal">
      <div class="logs-main"><small>${t('logs_kicker')}</small>
        <div class="big">${fmtN(me.value)}<em>${unit}</em></div>
        <div class="rankline"><b>#${rank}</b> ${t('of')} ${board.length} ${t('rank_' + s.role)}<span>${fmtN(me.parses)} ${t('logs_parses')}</span></div>
        <p class="hint">${t('logs_hint').replace('{top}', L.top)}</p></div>
      <ul class="logs-b">${bosses.map(x => `<li${x.v[1] < L.minParses ? ' class="few"' : ''}><span>${esc(x.e.name)}<small>${esc(x.z.name)}</small></span>
        <b>${fmtN(x.v[0])} <small>${unit}</small></b><em>${x.v[1].toLocaleString(loc)} ${t('logs_parses')}</em></li>`).join('')}</ul>
      <p class="sim-note">${svg('clock')} ${t('logs_note').replace('{when}', when)}
        <a class="link-ac" href="${L.url}/zone/rankings/${L.zones[0].id}" target="_blank" rel="noopener">Warcraft Logs ${svg('ext')}</a></p>
    </div>`;
  }

  // Wowhead's pre-BiS list and raid loot, shown only for a spec the sim cannot gear (no WoWSims sim for it).
  const hasSimGear = (s) => !!(state.gear && Object.values(state.gear.builds).some(b => b.spec === s.id));
  function wowheadGear(s) {
    const b = state.bis[s.id];
    return `
    <section class="wrap" style="padding-bottom:96px">
      <div class="gear-head">
        <div><span class="over">${t('gear_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('gear_title')}</h2></div>
        <div class="tabs" id="gear-tabs"><button class="on" data-pane="pre">${t('tab_pre')}</button><button data-pane="raid">${t('tab_raid')}</button></div>
      </div>
      <p class="sim-note">${t('wh_only')}</p>
      <div data-pane="pre">
      <div class="legend">
        <span><i style="background:var(--t-S)"></i>${t('rk_bis')}</span>
        <span><i style="background:var(--t-A)"></i>${t('rk_great')}</span>
        <span><i style="background:var(--t-B)"></i>${t('rk_good')}</span>
        <span><i style="background:#444"></i>${t('rk_option')}</span>
      </div>
      ${b ? `<div class="gear">${b.slots.map(slotCard).join('')}</div>` : `<div class="nosim-box"><b>${t('no_bis_t')}</b><p>${t('no_bis_p')}</p></div>`}
      ${b ? `<div class="src-line"><a class="link-ac" href="${b.source}" target="_blank" rel="noopener">${t('guide_src')} ${svg('ext')}</a></div>` : ''}
      </div>
      <div data-pane="raid" hidden>${raidLoot(s)}</div>
    </section>
`;
  }

  /* ---------------- sim gear ----------------
     data/gear.json (tools/sims/gear.py): per build, the best pre-raid gear, the best gear with each raid's items and the
     best possible gear, all chosen by the WoWSims sim, plus the consumables the build is simmed with. */
  const SG_SLOT = (n, cls) => n.startsWith('ring') ? 'rings' : n.startsWith('trinket') ? 'trinkets'
    : n === 'ranged' && ['paladin', 'druid', 'shaman'].includes(cls) ? 'relic' : n;
  const CONS = [['flaskId', 'c_flask'], ['elixirIds', 'c_elixir'], ['foodId', 'c_food'], ['resourcePotId', 'c_pot'],
    ['offensivePotId', 'c_opot'], ['defensivePotId', 'c_dpot'], ['conjuredId', 'c_conj'], ['mhImbueId', 'c_mh'], ['mhWeaponImbueId', 'c_mh'],
    ['ohImbueId', 'c_oh'], ['ohWeaponImbueId', 'c_oh'], ['swapMhImbueId', 'c_swap'], ['explosiveId', 'c_expl'], ['extraIds', 'c_extra']];
  // Where a non-raid item comes from, as the Wowhead pre-BiS lists say (this spec's list first, then any other).
  function bisSource(specId, id) {
    const find = (sp) => { for (const sl of (state.bis[sp] || {}).slots || []) for (const x of sl.items) if (x.id === id && (x.src || x.zone)) return x; return null; };
    // items no list names: WoWSims' database (data/item-src.json)
    const x = state.itemSrc[id], raid = x && x.t === 'raid' && ((state.raids || {}).raids || []).find(r => r.id === x.raid);
    const db = x && { src: { t: x.t, n: raid ? [x.n, raid.name].filter(Boolean).join(' · ') : x.n || '' }, zone: x.z };
    return raid ? db : find(specId) || Object.keys(state.bis).reduce((f, sp) => f || find(sp), null) || db || null;
  }
  function simGearSection(s, focusId) {
    const G = state.gear;
    const head = `<div class="gear-head"><div><span class="over">${t('sg_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('sg_title')}</h2></div></div>`;
    const builds = G ? Object.values(G.builds).filter(b => b.spec === s.id) : [];
    if (!builds.length) return `<section class="wrap simgear" id="simgear">${head}<div class="nosim-box"><b>${t('sg_none_t')}</b><p>${t('sg_none_p')}</p></div></section>`;
    const pick = state.sgPick || {};
    const best = simBest(s.id, !!s.exp);
    const b = builds.find(x => x.id === pick.build) || builds.find(x => x.id === focusId) || builds.find(x => best && x.id === best.id) || builds[0];
    const raids = (state.raids && state.raids.raids) || [];
    const tabs = [['pre', t('sg_pre')], ...raids.filter(r => b.raids[r.id]).map(r => ['raid:' + r.id, r.name]), ['bis', 'BiS'], ['cons', t('sg_cons')]];
    const tab = tabs.some(x => x[0] === pick.tab) ? pick.tab : 'pre';
    const u = t('u_' + METRIC[b.role]);
    const loc = state.lang === 'pt' ? 'pt-BR' : 'en-US';
    const n1 = (v) => v == null ? '—' : v.toLocaleString(loc, { maximumFractionDigits: 0 });
    const sgn = (g) => (b.lowerBetter ? '−' : '+') + g.toLocaleString(loc, { maximumFractionDigits: 1 });
    const RI = state.raids ? state.raids.items : {};
    const itemRow = (id, extra = '') => {
      const it = state.items[id] || missing(id);
      const r = RI[id] && raids.find(x => x.id === RI[id][0]);
      const pb = !r && bisSource(s.id, id);
      const where = r ? `${esc(r.bosses[RI[id][1]] === 'Trash Drops' ? t('raid_trash') : r.bosses[RI[id][1]])} · ${esc(r.name)}` : pb ? srcHtml(pb) : '';
      return `<div class="item" style="--qc:${qc(it.q)}"><span class="iic"><img src="${ICON(it.ic, 'large')}" alt="" loading="lazy"></span>
        <div><a class="nm" href="${itemUrl(id)}" target="_blank" rel="noopener">${esc(itemName(it))}</a>${where ? `<div class="where">${where}</div>` : ''}${extra}</div></div>`;
    };
    const grid = (part, ups) => {
      const before = part === b.pre ? null : b.pre.gear;
      return `<div class="gear">${part.gear.map((x, i) => {
        if (!x[0]) return '';
        const name = G.slots[i];
        const changed = before && before[i][0] !== x[0];
        const alts = (ups && ups[name] || []).filter(c => c.id !== x[0]).slice(0, 3);
        return `<div class="slot${changed ? ' up' : ''}"><div class="slot-top">
          <div class="slot-name"><span>${esc(t('slots.' + SG_SLOT(name, s.cls)))}</span>${changed ? `<span class="rk bis">${t('sg_new')}</span>` : ''}</div>
          ${itemRow(x[0])}</div>${alts.length ? `<ul class="rl sg-alts">${alts.map(c => {
            const it = state.items[c.id] || missing(c.id);
            return `<li style="--qc:${qc(it.q)}"><span class="iic"><img src="${ICON(it.ic, 'medium')}" alt="" loading="lazy"></span><div><a href="${itemUrl(c.id)}" target="_blank" rel="noopener">${esc(itemName(it))}</a></div><span class="il">${sgn(c.gain)} ${u}</span></li>`;
          }).join('')}</ul>` : ''}</div>`;
      }).join('')}</div>`;
    };
    let body;
    if (tab === 'cons') {
      const c = b.consumables || {};
      body = `<div class="gear">${CONS.filter(([k]) => c[k] && (!Array.isArray(c[k]) || c[k].length)).map(([k, lab]) => `<div class="slot"><div class="slot-top">
        <div class="slot-name"><span>${t(lab)}</span></div>${[].concat(c[k]).map(id => itemRow(id)).join('')}</div></div>`).join('')}</div>
        <p class="sim-note">${t('sg_cons_note')}</p>`;
    } else {
      const part = tab === 'pre' ? b.pre : tab === 'bis' ? b.bis : b.raids[tab.slice(5)];
      const rname = tab.startsWith('raid:') ? (raids.find(r => r.id === tab.slice(5)) || {}).name : '';
      const note = tab === 'pre' ? t('sg_pre_note').replace('{set}', esc(b.pre.from)).replace('{a}', n1(b.pre.base))
        : tab === 'bis' ? t('sg_bis_note').replace('{set}', esc(b.bis.from === 'pre' ? t('sg_pre') : (raids.find(r => r.id === b.bis.from) || {}).name || b.bis.from)).replace('{a}', n1(b.bis.base))
          : t('sg_raid_note').replace('{raid}', esc(rname)).replace('{a}', n1(part.base));
      body = `<div class="sg-val"><b>${n1(part.value)}</b><em>${u}</em><span>${note}${b.lowerBetter ? ' ' + t('sg_tank') : ''}</span></div>
        ${grid(part, tab === 'pre' ? null : part.upgrades)}`;
    }
    const sets = b.sets.filter(x => x.value != null).sort((x, y) => (b.lowerBetter ? x.value - y.value : y.value - x.value));
    const when = new Date(G.generated).toLocaleDateString(loc, { day: '2-digit', month: 'short', year: 'numeric' });
    return `<section class="wrap simgear" id="simgear">${head}
      ${builds.length > 1 ? `<div class="sg-builds">${builds.map(x => `<button data-sg-build="${x.id}" class="${x.id === b.id ? 'on' : ''}">${esc(x.name)}</button>`).join('')}</div>` : ''}
      <div class="tabs sg-tabs">${tabs.map(([k, l]) => `<button data-sg-tab="${k}" class="${k === tab ? 'on' : ''}">${esc(l)}</button>`).join('')}</div>
      ${body}
      ${tab === 'cons' ? '' : `<details class="sg-sets"><summary>${t('sg_sets')} (${sets.length})</summary><ul>${sets.map(x => `<li><span>${esc(x.name)}${x.raid ? ` <i class="tag">${t('sg_raidset')}</i>` : ''}</span><b>${n1(x.value)} ${u}</b></li>`).join('')}</ul></details>`}
      <p class="sim-note addon-line"><a class="link-ac" href="ForeverTiers.zip" download>${t('addon_cta')}</a> ${esc(t('addon_hint'))}</p>
      <p class="sim-note">${svg('clock')} ${t('sg_note').replace('{v}', esc(G.sim)).replace('{n}', fmtN(G.iterations)).replace('{when}', when)}
        <a class="link-ac" href="https://github.com/wowsims/forever" target="_blank" rel="noopener">WoWSims Forever ${svg('ext')}</a></p>
    </section>`;
  }

  function numbersSection(s, focusId) {
    const sims = state.sims;
    const role = s.role, m = METRIC[role];
    const builds = simBuilds(s.id);
    const head = `<div class="gear-head"><div><span class="over">${t('num_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('num_title')}</h2></div></div>`;
    if (!sims || !builds.length) {
      return `<section class="wrap numbers">${head}<div class="nosim-box"><b>${t('no_sim_t')}</b><p>${t(role === 'healer' ? 'no_sim_heal' : 'no_sim_p')}</p></div>${logsBlock(s)}</section>`;
    }
    const main = builds.find(b => b.id === focusId) || simBest(s.id, !!s.exp) || builds[0];
    const board = roleBoard(role);
    const rank = board.findIndex(r => r.spec.id === s.id) + 1;
    const top = board[0] && board[0].b[m];
    const vsTop = top ? (lowerBetter(role) ? (top / main[m]) * 100 : (main[m] / top) * 100) : 100;
    const stat = (k, v, unit, note = '') => `<div class="nstat"><small>${t(k)}</small><b>${v}<em>${unit}</em></b>${note ? `<span>${note}</span>` : ''}</div>`;
    const stats = role === 'tank'
      ? [stat('s_tps', fmtN(main.tps), t('u_tps'), t('s_tps_n')), stat('s_hps_self', fmtN(main.hps), t('u_hps'), t('s_hps_self_n')),
         stat('s_dps', fmtN(main.dps), t('u_dps')), stat('s_death', main.death.toLocaleString(state.lang === 'pt' ? 'pt-BR' : 'en-US') + '%', '', t('s_death_n'))]
      : role === 'healer'
        ? [stat('s_absorb', main.absorbPct.toLocaleString(state.lang === 'pt' ? 'pt-BR' : 'en-US') + '%', '', t('s_absorb_n')), stat('s_tps', fmtN(main.tps), t('u_tps')),
           stat('s_oom', main.oom ? fmtN(main.oom) + 's' : '—', '', t('s_oom_n'))]
        : [stat('s_tps', fmtN(main.tps), t('u_tps'), t('s_tps_n')), stat('s_sd', '±' + fmtN(main.dpsSd), t('u_dps'), t('s_sd_n')),
           stat('s_hps_self', fmtN(main.hps), t('u_hps'))];
    const list = builds.slice().sort((a, b) => (lowerBetter(role) ? a[m] - b[m] : b[m] - a[m]));
    const blist = list.map(b => `<a class="brow${b.id === main.id ? ' on' : ''}" href="#/spec/${s.id}?b=${b.id}">
        <span class="bn">${esc(b.name)}${b.exp ? ` <i class="tag">${t('exp_tag')}</i>` : ''}${b.testing ? ` <i class="tag">${t('testing_tag')}</i>` : ''}</span>
        <span class="bb"><i style="width:${barPct(role, b[m]).toFixed(1)}%"></i></span>
        <span class="bv">${fmtN(b[m])} <small>${t('u_' + m)}</small></span></a>`).join('');
    const spellName = (x) => {
      const e = state.spells[x.t + ':' + x.id];
      if (x.t === 'pet') return { n: t('pet'), ic: 'ability_hunter_beastcall' };
      if (x.t === 'other') return { n: t('melee_auto'), ic: 'inv_sword_04' };
      return { n: e ? (state.lang === 'pt' && e.pt) || e.en : '#' + x.id, ic: e && e.ic };
    };
    const bd = main.breakdown.map(x => {
      const sp = spellName(x);
      const href = x.t === 'spell' || x.t === 'item' ? `https://www.wowhead.com/forever/${state.lang === 'pt' ? 'pt/' : ''}${x.t}=${x.id}` : null;
      const nm = href ? `<a href="${href}" target="_blank" rel="noopener">${esc(sp.n)}</a>` : esc(sp.n);
      return `<li><span class="iic">${sp.ic ? `<img src="${ICON(sp.ic, 'medium')}" alt="" loading="lazy">` : ''}</span><span class="an">${nm}</span>
        <span class="bb"><i style="width:${x.pct}%"></i></span><span class="ap">${x.pct.toLocaleString(state.lang === 'pt' ? 'pt-BR' : 'en-US')}%</span></li>`;
    }).join('');
    const sc = sims.scenario;
    const when = new Date(sims.generated).toLocaleDateString(state.lang === 'pt' ? 'pt-BR' : 'en-US', { day: '2-digit', month: 'short', year: 'numeric' });
    return `<section class="wrap numbers">${head}
      <div class="num-grid">
        <div class="num-main reveal">
          <small>${esc(metricLabel(role))}${main.exp ? ` · <i class="tag">${t('exp_tag')}</i>` : ''}</small>
          <div class="big">${fmtN(main[m])}<em>${t('u_' + m)}</em></div>
          <div class="build-name">${esc(main.name)}</div>
          <div class="rankline">${rank && !s.exp ? `<b>#${rank}</b> ${t('of')} ${board.length} ${t('rank_' + role)}` : ''}<span>${vsTop.toFixed(0)}% ${t('of_top')}</span></div>
          <div class="bigbar"><i style="width:${Math.min(100, vsTop).toFixed(1)}%"></i></div>
          ${role === 'tank' ? `<p class="hint">${t('tank_hint')}</p>` : role === 'healer' ? `<p class="hint">${t('heal_hint')}</p>` : ''}
          ${main.testing ? `<p class="hint warn">${t('testing_hint')}</p>` : ''}
        </div>
        <div class="nstats reveal" style="--d:.05s">${stats.join('')}</div>
      </div>
      <div class="num-cols">
        <div class="reveal"><h3>${t('builds_t')}</h3><div class="blist">${blist}</div></div>
        <div class="reveal" style="--d:.05s"><h3>${t(role === 'healer' ? 'bd_heal' : 'bd_dmg')}</h3><ul class="bd">${bd}</ul></div>
      </div>
      <p class="sim-note">${svg('clock')} ${t('sim_note').replace('{v}', esc(sims.sim)).replace('{n}', fmtN(sims.iterations)).replace('{d}', Math.round(sc.duration / 60)).replace('{lvl}', sc.targetLevel).replace('{when}', when)}
        <a class="link-ac" href="${sims.repo}" target="_blank" rel="noopener">WoWSims Forever ${svg('ext')}</a></p>
      ${logsBlock(s)}
    </section>`;
  }

  /* ---------------- talents ----------------
     data/talents.json holds the Forever trees (tools/sims/talents.py). A build's talents string has one digit
     per talent of each tree, in the tree file's order, trees joined by '-' (WoWSims talents_string.ts). */
  function talentTree(tree, digits, ti) {
    const pts = tree.talents.map((_, i) => +(digits[i] || 0));
    const spent = pts.reduce((a, b) => a + b, 0);
    const at = {};
    tree.talents.forEach((x, i) => { at[x.r + ',' + x.c] = i; });
    const rows = Math.max(...tree.talents.map(x => x.r)) + 1;
    const arrows = tree.talents.map((x, i) => {
      if (!x.pre) return '';
      const [pr, pc] = x.pre, on = pts[i] > 0 ? ' on' : '';
      return pc === x.c
        ? `<i class="tl-arrow v${on}" style="grid-column:${x.c + 1};grid-row:${pr + 1} / ${x.r + 2}"></i>`
        : `<i class="tl-arrow h${on}" style="grid-row:${x.r + 1};grid-column:${Math.min(pc, x.c) + 1} / ${Math.max(pc, x.c) + 2}"></i>`;
    }).join('');
    const cells = tree.talents.map((x, i) => {
      const p = pts[i], name = state.lang === 'pt' ? x.pt : x.en;
      const st = p === 0 ? 'off' : p === x.max ? 'max' : 'part';
      return `<a class="tl ${st}" style="grid-row:${x.r + 1};grid-column:${x.c + 1}" href="https://www.wowhead.com/forever/${state.lang === 'pt' ? 'pt/' : ''}spell=${x.id}" target="_blank" rel="noopener" aria-label="${esc(name)} ${p}/${x.max}">
        ${x.ic ? `<img src="${ICON(x.ic, 'medium')}" alt="" loading="lazy">` : ''}<b>${p}/${x.max}</b></a>`;
    }).join('');
    return `<div class="tl-tree reveal" style="--d:${(ti * 0.05).toFixed(2)}s">
      <div class="tl-head"><b>${esc(state.lang === 'pt' ? tree.pt : tree.en)}</b><span>${spent}</span></div>
      <div class="tl-body"${tree.bg ? ` style="--bg:url('${tree.bg}')"` : ''}><div class="tl-grid" style="grid-template-rows:repeat(${rows}, var(--tl))">${arrows}${cells}</div></div>
    </div>`;
  }

  function pvpSection(s) {
    const P = state.pvp;
    if (!P || s.exp) return '';
    const p = pvpOf(s.id);
    const head = `<div class="gear-head"><div><span class="over">${t('pvp_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('pvp_title')}</h2></div></div>`;
    const date = (d) => new Date(d + 'T12:00:00').toLocaleDateString(state.lang === 'pt' ? 'pt-BR' : 'en-US', { day: '2-digit', month: 'short' });
    const rows = P.sources.map(x => {
      const l = x.ranks[s.id];
      return `<li><a href="${x.url}" target="_blank" rel="noopener">${esc(x.name)} ${svg('ext')}</a><span class="m">${esc(L(x.mode))} · ${esc(L(x.basis))} · ${date(x.date)}</span>
        <b class="pl" style="--tc:var(--t-${l === 'F' ? 'D' : l || 'D'})">${l || '—'}</b></li>`;
    }).join('');
    const w = P.world && P.world.classes[s.cls];
    return `<section class="wrap pvp">${head}
      <div class="num-grid">
        <div class="num-main reveal">
          <small>${t('pvp_cons')}</small>
          ${p && p.avg != null ? `<div class="big pvp-big"><span style="color:var(--t-${p.tier})">${p.tier}</span><em>${fmt1(p.avg)} ${t('pvp_of4')}</em></div>
          <div class="bigbar"><i style="width:${(p.avg / 4 * 100).toFixed(1)}%"></i></div>
          <p class="hint${p.split ? ' warn' : ''}">${t(p.split ? 'pvp_split_long' : 'pvp_agree')}</p>` : `<p class="hint">${t('pvp_few_long')}</p>`}
          ${w ? `<p class="hint">${t('pvp_world')}: <b style="color:var(--t-${w})">${w}</b> · <a class="link-ac" href="${P.world.url}" target="_blank" rel="noopener">${esc(P.world.name)} ${svg('ext')}</a></p>` : ''}
        </div>
        <div class="reveal" style="--d:.05s"><ul class="pvp-src">${rows}</ul></div>
      </div>
      <p class="sim-note">${t('pvp_disclaimer')}</p>
    </section>`;
  }

  /* Talents: PvE and PvP builds from the Wowhead Forever class guides (data/talent-builds.json, built by
     tools/talents/build_guides.py), plus the builds the sim ran, so the numbers above can be traced to a tree. */
  function talentBuilds(s) {
    const g = state.tbuilds && state.tbuilds.specs[s.id];
    const list = [];
    if (g) {
      const count = {};
      g.builds.forEach(b => { const k = b.mode + (b.name || b.weave || b.melee ? '' : b.ctx); count[k] = (count[k] || 0) + 1; });
      const seen = {};
      g.builds.forEach((b, i) => {
        let name = b.name || (b.melee ? t('tb_melee') : b.weave ? t('tb_weave') : t('ctx_' + b.ctx));
        const k = b.mode + (b.name || b.weave || b.melee ? '' : b.ctx);
        if (!b.name && !b.melee && !b.weave && count[k] > 1) {
          // several unnamed builds of one kind: tell them apart by the tree that gets the most points
          const pts = b.t.split('-').map(p => p.split('').reduce((a, d) => a + +d, 0));
          const tr = (state.talents.classes[s.cls] || [])[pts.indexOf(Math.max(...pts))];
          const base = name + (tr ? ' · ' + (state.lang === 'pt' ? tr.pt : tr.en) : '');
          seen[base] = (seen[base] || 0) + 1;
          name = base;
          b._base = base;
        }
        list.push({ key: 'w' + i, mode: b.mode, ctx: b.ctx, name, t: b.t, src: 'wowhead', url: g.url, base: b._base, named: !!(b.name || b.melee || b.weave) });
      });
      const n = {};
      list.forEach(x => { if (x.base && seen[x.base] > 1) x.name = x.base + ' ' + (n[x.base] = (n[x.base] || 0) + 1); });
    }
    // a sim build run with a guide build's talents marks that guide build; only sim builds with talents of their own stay apart
    simBuilds(s.id).filter(b => b.talents && !(b.wh && b.wh[0] !== s.id)).forEach(b => {
      const g = list.find(x => x.src === 'wowhead' && x.mode === 'pve' && x.t === b.talents);
      if (g) { g.simmed = true; if (b.id === state.talFocus) state.talFocus = g.key; return; }
      list.push({ key: b.id, mode: 'pve', ctx: 'sim', name: b.name, t: b.talents, src: 'sim' });
    });
    // a guide build the sim ran for another spec page (Frostfire lives in the Fire guide) is shown here too
    simBuilds(s.id).filter(b => b.talents && b.wh && b.wh[0] !== s.id).forEach(b => {
      const og = state.tbuilds && state.tbuilds.specs[b.wh[0]];
      const gb = og && og.builds[b.wh[1]];
      if (gb && !list.some(x => x.t === b.talents)) list.push({ key: b.id, mode: 'pve', ctx: gb.ctx, name: gb.name || b.name, t: gb.t, src: 'wowhead', url: og.url, named: true, simmed: true });
    });
    return list;
  }

  function talentsSection(s, focusId) {
    const head = `<div class="gear-head"><div><span class="over">${t('tal_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('tal_title')}</h2></div></div>`;
    const trees = state.talents && state.talents.classes[s.cls];
    state.talFocus = focusId;
    const all = trees ? talentBuilds(s) : [];
    if (!all.length) {
      return `<section class="wrap talents" id="talents">${head}<div class="nosim-box"><b>${t('no_tal_t')}</b><p>${t('no_tal_p')}</p></div></section>`;
    }
    const focus = all.find(x => x.key === (state.talPick || state.talFocus));
    const mode = focus ? focus.mode : (state.talMode || (state.mode === 'pvp' ? 'pvp' : 'pve'));
    const list = all.filter(x => x.mode === mode);
    const b = focus && focus.mode === mode ? focus : list[0];
    const tabs = `<div class="mode-switch tl-mode">${['pve', 'pvp'].map(m => `<button data-tm="${m}" class="${m === mode ? 'on' : ''}">${m === 'pve' ? 'PvE' : 'PvP'} <span class="n">${all.filter(x => x.mode === m).length}</span></button>`).join('')}</div>`;
    if (!b) {
      return `<section class="wrap talents" id="talents">${head}${tabs}<div class="nosim-box"><b>${t('no_tal_pvp_t')}</b><p>${t('no_tal_pvp_p')}</p></div></section>`;
    }
    const parts = b.t.split('-');
    const split = trees.map((_, i) => (parts[i] || '').split('').reduce((a, d) => a + +d, 0)).join(' / ');
    const btn = (x) => `<button data-tb="${x.key}" class="${x.key === b.key ? 'on' : ''}"${x.simmed ? ` title="${esc(t('tb_simmed_hint'))}"` : ''}>${x.simmed ? svg('flask') + ' ' : ''}${esc(x.name)}${x.named && x.ctx !== 'pvp' && x.ctx !== 'pve' ? ` <small>${t('ctx_' + x.ctx)}</small>` : ''}</button>`;
    const guide = list.filter(x => x.src === 'wowhead'), sim = list.filter(x => x.src === 'sim');
    const pick = `<div class="tl-pick">${guide.map(btn).join('')}${sim.length ? `<span class="tl-pick-sep">${t('tb_sim_group')}</span>${sim.map(btn).join('')}` : ''}</div>`;
    const note = b.src === 'sim'
      ? `<p class="sim-note warn-note">${t('tal_note_sim')} <a class="link-ac" href="${state.sims.repo}" target="_blank" rel="noopener">WoWSims Forever ${svg('ext')}</a></p>`
      : `<p class="sim-note">${t('tal_note_wh')}${b.simmed ? ' ' + t('tal_note_simmed') : ''} <a class="link-ac" href="${b.url}" target="_blank" rel="noopener">${t('tal_open_wh')} ${svg('ext')}</a></p>`;
    return `<section class="wrap talents" id="talents">${head}${tabs}
      ${pick}
      <div class="tl-bar"><div><small>${b.src === 'sim' ? t('tal_build_sim') : t(mode === 'pvp' ? 'tal_build_pvp' : 'tal_build_pve')}</small><b>${esc(b.name)}</b><span class="tl-split">${split}</span></div></div>
      <div class="tl-trees">${trees.map((tr, i) => talentTree(tr, parts[i] || '', i)).join('')}</div>
      ${statsLine(s, b, mode)}
      ${note}
    </section>`;
  }

  // Talent mode/build buttons swap the section in place (no navigation, so the page keeps its scroll).
  document.addEventListener('click', (e) => {
    const m = e.target.closest('#talents [data-tm]'), p = e.target.closest('#talents [data-tb]');
    if (!m && !p) return;
    if (m) { state.talMode = m.dataset.tm; state.talPick = null; } else state.talPick = p.dataset.tb;
    const id = (location.hash.match(/#\/spec\/([^?]+)/) || [])[1], s = SPECS.find(x => x.id === id);
    const sec = document.getElementById('talents');
    if (!s || !sec) return;
    sec.outerHTML = talentsSection(s, null);
    const en = document.getElementById('enchants');
    if (en) { en.outerHTML = enchantsSection(s); document.getElementById('enchants').querySelectorAll('.reveal').forEach(x => x.classList.add('in')); }
    const n = document.getElementById('talents');
    n.querySelectorAll('.reveal').forEach(x => x.classList.add('in'));
    if (window.$WowheadPower) window.$WowheadPower.refreshLinks();
  });

  /* Stat priority, copied from the Wowhead Forever "Stat Priority" guide of each spec (data/stats.json,
     built by tools/stats/build_stats.py). It sits under the talent trees and follows the picked build:
     tank guides have defensive/balanced/offensive lists, and byBuild says which one goes with each build. */
  function statsLine(s, b, mode) {
    const d = state.stats && state.stats.specs[s.id];
    if (!d) return '';
    const lang = state.lang === 'pt' ? 'pt' : 'en';
    let idx = d.lists.map((_, i) => i);
    if (d.byBuild) idx = [d.byBuild[b.key] ?? d.default];
    const rows = idx.map(i => d.lists[i]).map(l => `<div class="st-row">${l.h ? `<small>${esc(l.h[lang])}</small>` : ''}<p class="st-line">${l[lang].map(x => `<span>${esc(x)}</span>`).join(' <i>&gt;</i> ')}</p></div>`).join('');
    const notes = [mode === 'pvp' ? t('st_pvp_note') : '', d.speculative ? t('st_spec_note') : ''].filter(Boolean);
    return `<div class="st-box"><div class="st-head"><b>${t('st_title')}</b><a class="link-ac" href="${d.url}" target="_blank" rel="noopener">${t('st_src')} · ${fmtDate(d.updated)} ${svg('ext')}</a></div>
      ${rows}${notes.map(n => `<p class="sim-note warn-note">${n}</p>`).join('')}</div>`;
  }

  /* Enchants and consumables, from the Wowhead Forever "Enchants & Consumables" guide of each spec
     (data/enchants.json, built by tools/enchants/build_enchants.py; names and icons in data/spells.json).
     Tank guides split some enchant slots into defensive and offensive: those follow the picked talent build,
     the same way the stat priority does (balanced builds show both). */
  function enchantApproach(s) {
    const d = state.stats && state.stats.specs[s.id];
    if (!d || !d.byBuild) return null;
    const key = state.talPick || (talentBuilds(s).find(x => x.mode === 'pve') || {}).key;
    const h = (d.lists[d.byBuild[key] ?? d.default] || {}).h;
    return h ? h.en.split(' ')[0] : null; // Defensive / Balanced / Offensive
  }
  function enchantsSection(s) {
    const d = state.enchants && state.enchants.specs[s.id];
    const head = `<div class="gear-head"><div><span class="over">${t('en_kicker')}</span><h2 class="h-lg" style="margin-top:10px">${t('en_title')}</h2></div></div>`;
    if (!d) return `<section class="wrap ench-sec" id="enchants">${head}<div class="nosim-box"><b>${t('no_en_t')}</b><p>${t('no_en_p')}</p></div></section>`;
    const lang = state.lang === 'pt' ? 'pt' : 'en';
    const url = (k, id) => `https://www.wowhead.com/forever/${lang === 'pt' ? 'pt/' : ''}${k}=${id}`;
    const chip = (x, alt) => {
      const n = state.spells[x[0] + ':' + x[1]] || {};
      return `<a class="en-chip${alt ? ' alt' : ''}" href="${url(x[0], x[1])}" target="_blank" rel="noopener" style="--qc:${qc(x[0] === 'item' ? n.q : 1)}">${n.ic ? `<img src="${ICON(n.ic, 'small')}" alt="" loading="lazy">` : ''}${x[2] ? `<small>${esc(t('tag_' + x[2]) || x[2])}</small>` : ''}${esc(n[lang] || n.en || '#' + x[1])}</a>`;
    };
    // tanks: keep the enchant rows of the build's approach ("Head · Defensive" vs "Head · Offensive")
    const ap = enchantApproach(s);
    const keep = (r) => {
      const m = r.l.en.match(/^(.*) · (Defensive|Offensive)$/);
      if (!m || !ap || ap === 'Balanced') return true;
      if (m[2] === ap) return true;
      return !d.ench.some(o => o.l.en === m[1] + ' · ' + ap); // no row of the build's approach for this slot
    };
    const rows = (list) => {
      let g = null;
      return list.filter(keep).map(r => {
        const gh = r.g && r.g.en !== g ? `<div class="en-group">${esc(r.g[lang])}</div>` : '';
        g = r.g ? r.g.en : null;
        return `${gh}<div class="en-row"><span class="en-l">${esc(r.l[lang])}</span><div class="en-items">${r.b.map(x => chip(x)).join('')}${r.a.length ? `<span class="en-or">${t('en_alt')}</span>${r.a.map(x => chip(x, true)).join('')}` : ''}</div></div>`;
      }).join('');
    };
    return `<section class="wrap ench-sec" id="enchants">${head}
      ${ap && ap !== 'Balanced' ? `<p class="sim-note">${t('en_ap_' + ap.toLowerCase())}</p>` : ''}
      <div class="en-grid">
        <div class="en-col"><h3>${t('en_ench')}</h3>${rows(d.ench) || `<p class="sim-note">${t('no_en_part')}</p>`}</div>
        <div class="en-col"><h3>${t('en_cons')}</h3>${rows(d.cons) || `<p class="sim-note">${t('no_en_part')}</p>`}</div>
      </div>
      <p class="sim-note">${t('en_note')} ${fmtDate(d.updated)}. <a class="link-ac" href="${d.url}" target="_blank" rel="noopener">${t('tal_open_wh')} ${svg('ext')}</a></p>
    </section>`;
  }

  async function specPage(id, focus) {
    const s = SPECS.find(x => x.id === id);
    if (!s) { location.hash = '#/'; return; }
    await loadData();
    state.talPick = null;
    const c = CLASSES[s.cls];
    const crit = t('crit.' + s.role);
    const roman = ['I', 'II', 'III', 'IV', 'V'];
    document.title = `${L(s.name)} ${L(c.name)} · Forever Tiers`;

    app.innerHTML = `
    <section class="spec-hero" style="--c:${c.color}">
      <div class="bg" style="background-image:url('${IMG.hero}')"></div>
      <div class="wrap">
        <nav class="crumbs"><a href="#/">${svg('back')} ${t('nav_tiers')}</a><span>/</span><span>${esc(L(c.name))}</span></nav>
        <div class="spec-head">
          <div class="emblem"><div class="emblem-in" id="emblem-in">
            <div class="emblem-frame"></div>
            <img class="main" src="${ICON(s.icon)}" alt="">
            <div class="shine"></div>
            <img class="cls" src="${ICON(c.icon)}" alt="">
          </div></div>
          <div class="spec-title">
            <span class="cls-name">${esc(L(c.name))}</span>
            <h1 class="h-xl">${esc(L(s.name))}</h1>
            <div class="pills">
              <span class="pill">${roleImg(s.role, 20)} ${t('role_' + s.role)}</span>
              <span class="pill">${t('tab_pre')}</span>
              <span class="pill">${svg('clock')} ${siteUpdated()}</span>
            </div>
          </div>
          <div class="tier-badge" style="--tc:var(--t-${s.tier})"><b>${s.tier}</b><small>${s.exp ? `${svg('flask')} ${t('exp_word')}` : 'Tier'}</small></div>
        </div>

        <div class="info">
          <div class="reveal">${s.rate && !s.exp ? `<h3>${t('why')}</h3><p class="rate">${t('rate_line').replace('{s}', Math.round(s.rate.score))
              .replace('{l}', s.rate.logs != null ? Math.round(s.rate.logs) + '%' : '—').replace('{m}', s.rate.sim != null ? Math.round(s.rate.sim) + '%' : '—')
              .replace('{t}', s.tier).replace('{w}', s.tierWH)}</p><h3>${t('why_wh')}</h3>` : `<h3>${t('why')}</h3>`}<p>${esc(L(s.why))}</p>
            ${s.exp ? '' : `<div class="src-line"><a class="link-ac" href="${META.sources[s.role]}" target="_blank" rel="noopener">${t('tier_src')} ${svg('ext')}</a></div>`}</div>
          <div class="reveal" style="--d:.06s"><h3>${t('how')}</h3>
            <ul class="crit">${crit.map((cr, i) => `<li><span class="i">${roman[i]}</span><div><b>${esc(cr[0])}</b><span>${esc(cr[1])}</span></div></li>`).join('')}</ul></div>
        </div>
      </div>
    </section>

    ${numbersSection(s, focus)}

    ${pvpSection(s)}

    ${talentsSection(s, focus)}

    ${simGearSection(s, focus)}

    ${hasSimGear(s) ? '' : wowheadGear(s)}

    ${enchantsSection(s)}`;

    const gt = document.getElementById('gear-tabs');
    if (gt) gt.onclick = (e) => {
      const btn = e.target.closest('button[data-pane]');
      if (!btn) return;
      gt.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === btn));
      gt.closest('section').querySelectorAll(':scope > div[data-pane]').forEach(p => { p.hidden = p.dataset.pane !== btn.dataset.pane; });
      refreshTooltips();
    };

    state.sgPick = null;
    state.sgSpec = [s, focus];
    if (!state.sgBound) {  // one listener for the page's lifetime; the section re-renders itself on a build or tab click
      state.sgBound = true;
      document.addEventListener('click', (e) => {
        const btn = e.target.closest('#simgear [data-sg-build], #simgear [data-sg-tab]');
        if (!btn) return;
        state.sgPick = Object.assign({}, state.sgPick, btn.dataset.sgBuild ? { build: btn.dataset.sgBuild } : { tab: btn.dataset.sgTab });
        document.getElementById('simgear').outerHTML = simGearSection(...state.sgSpec);
        refreshTooltips();
      });
    }

    const ei = document.getElementById('emblem-in');
    if (ei && !reduced()) {
      window.onmousemove = (e) => {
        const r = ei.getBoundingClientRect();
        const x = Math.max(-1, Math.min(1, (e.clientX - (r.left + r.width / 2)) / 420));
        const y = Math.max(-1, Math.min(1, (e.clientY - (r.top + r.height / 2)) / 420));
        ei.style.transform = `rotateY(${x * 24}deg) rotateX(${-y * 18}deg)`;
      };
    }
    refreshTooltips();
  }

  function refreshTooltips() {
    try { window.$WowheadPower && window.$WowheadPower.refreshLinks(); } catch (_) { /* tooltips load async */ }
  }

  /* ---------------- router ---------------- */
  const ANCHORS = ['#tierlist', '#method', '#roles'];
  async function route() {
    window.onmousemove = null;
    stopOrbit();
    renderChrome();
    const h = location.hash;
    const m = h.match(/^#\/spec\/([a-z-]+)(?:\?b=([a-z0-9-]+))?/);
    document.getElementById('nav-tiers').classList.toggle('active', !m);
    if (m) { await specPage(m[1], m[2]); window.scrollTo({ top: 0 }); return; }
    document.title = 'Forever Tiers · WoW Forever Tier List & BiS';
    try { await loadData(); } catch (_) { /* stats only */ }
    home();
    if (ANCHORS.includes(h)) document.getElementById(h.slice(1))?.scrollIntoView();
    else window.scrollTo({ top: 0 });
    refreshTooltips();
  }

  window.addEventListener('hashchange', () => {
    const h = location.hash;
    if (ANCHORS.includes(h) && document.getElementById(h.slice(1))) {
      document.getElementById(h.slice(1)).scrollIntoView({ behavior: reduced() ? 'auto' : 'smooth' });
      return;
    }
    route();
  });

  document.querySelectorAll('.lang button').forEach(b => b.addEventListener('click', () => {
    state.lang = b.dataset.lang;
    localStorage.setItem('ft-lang', state.lang);
    route();
  }));

  route();
})();
