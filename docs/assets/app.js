/* Olist E-commerce dashboard - Faza Al-Farabi */
(function () {
  'use strict';
  const X = window.DASH_DATA, F = D.fmt;
  const M = X.months, S = X.states, C = X.cats;
  const mIdx = ym => M.indexOf(ym);
  const UF = { AC: 'Acre', AL: 'Alagoas', AP: 'Amapá', AM: 'Amazonas', BA: 'Bahia', CE: 'Ceará', DF: 'Distrito Federal', ES: 'Espírito Santo', GO: 'Goiás', MA: 'Maranhão', MT: 'Mato Grosso', MS: 'Mato Grosso do Sul', MG: 'Minas Gerais', PA: 'Pará', PB: 'Paraíba', PR: 'Paraná', PE: 'Pernambuco', PI: 'Piauí', RJ: 'Rio de Janeiro', RN: 'Rio Grande do Norte', RS: 'Rio Grande do Sul', RO: 'Rondônia', RR: 'Roraima', SC: 'Santa Catarina', SP: 'São Paulo', SE: 'Sergipe', TO: 'Tocantins' };
  const TILE = { RR: [2, 0], AP: [4, 0], AM: [1, 1], PA: [3, 1], MA: [4, 1], CE: [5, 1], RN: [6, 1], AC: [0, 2], RO: [1, 2], MT: [2, 2], TO: [3, 2], PI: [4, 2], PE: [5, 2], PB: [6, 2], MS: [2, 3], GO: [3, 3], DF: [4, 3], BA: [5, 3], AL: [6, 3], SP: [3, 4], MG: [4, 4], ES: [5, 4], SE: [6, 4], PR: [3, 5], RJ: [4, 5], SC: [3, 6], RS: [3, 7] };
  const BUCKETS = ['Not delivered', '8+ days early', '1–7 days early', 'On the day', '1–3 days late', '4–7 days late', '8–14 days late', '15+ days late'];
  const PTYPE = { credit_card: 'Credit card', boleto: 'Boleto', voucher: 'Voucher', debit_card: 'Debit card' };
  const INST = ['', '1 payment', '2–3', '4–6', '7–9', '10+'];
  const catName = c => { const s = c.replace(/_/g, ' '); return s.charAt(0).toUpperCase() + s.slice(1); };
  const stars = v => F.num(v, 2) + '★';
  // order cube columns
  const O = { m: 0, s: 1, b: 2, n: 3, rev: 4, frt: 5, dd: 6, ed: 7, rvn: 8, rvs: 9, low: 10, st1: 11 };

  function agg(rows) {
    const a = { n: 0, rev: 0, frt: 0, dlv: 0, late: 0, dd: 0, ed: 0, rvn: 0, rvs: 0, low: 0, st: [0, 0, 0, 0, 0],
      onRv: 0, onRs: 0, onLow: 0, lateRv: 0, lateRs: 0, lateLow: 0, onSt: [0, 0, 0, 0, 0], lateSt: [0, 0, 0, 0, 0] };
    for (const r of rows) {
      a.n += r[O.n]; a.rev += r[O.rev]; a.frt += r[O.frt]; a.rvn += r[O.rvn]; a.rvs += r[O.rvs]; a.low += r[O.low];
      for (let k = 0; k < 5; k++) a.st[k] += r[O.st1 + k];
      if (r[O.b] > 0) {
        a.dlv += r[O.n]; a.dd += r[O.dd]; a.ed += r[O.ed];
        const late = r[O.b] >= 4;
        if (late) { a.late += r[O.n]; a.lateRv += r[O.rvn]; a.lateRs += r[O.rvs]; a.lateLow += r[O.low]; for (let k = 0; k < 5; k++) a.lateSt[k] += r[O.st1 + k]; }
        else { a.onRv += r[O.rvn]; a.onRs += r[O.rvs]; a.onLow += r[O.low]; for (let k = 0; k < 5; k++) a.onSt[k] += r[O.st1 + k]; }
      }
    }
    a.aov = a.n ? a.rev / a.n : null; a.lateRate = a.dlv ? a.late / a.dlv : null; a.avgDays = a.dlv ? a.dd / a.dlv : null;
    a.avgEst = a.dlv ? a.ed / a.dlv : null; a.review = a.rvn ? a.rvs / a.rvn : null; a.lowShare = a.rvn ? a.low / a.rvn : null;
    a.frtPct = a.rev ? a.frt / a.rev : null;
    return a;
  }

  function compute(st) {
    const sIdx = st.state === 'all' ? -1 : S.indexOf(st.state);
    const inRange = m => m >= st.from && m <= st.to;
    const rows = X.order_cube.filter(r => inRange(r[O.m]) && (sIdx < 0 || r[O.s] === sIdx));
    const ctx = { st, sIdx, rows, tot: agg(rows) };
    ctx.months = []; for (let m = st.from; m <= st.to; m++) ctx.months.push(m);
    const byM = new Map(ctx.months.map(m => [m, []])); rows.forEach(r => byM.get(r[O.m]).push(r));
    ctx.monthly = ctx.months.map(m => Object.assign({ m }, agg(byM.get(m))));
    // year-over-year on the same months, when the previous year is fully in the data
    const prevOk = ctx.months.every(m => m - 12 >= 0) && ctx.months.length <= 12;
    if (prevOk) {
      const prev = X.order_cube.filter(r => r[O.m] >= st.from - 12 && r[O.m] <= st.to - 12 && (sIdx < 0 || r[O.s] === sIdx));
      const p = agg(prev); if (p.n > 500) ctx.prev = p;
    }
    // by state over the period (ignores the state filter: the map is also the selector)
    const allState = X.order_cube.filter(r => inRange(r[O.m]));
    const bs = S.map(() => []); allState.forEach(r => bs[r[O.s]].push(r));
    ctx.byState = S.map((code, i) => Object.assign({ code }, agg(bs[i])));
    ctx.allRev = ctx.byState.reduce((a, b) => a + b.rev, 0);
    // delay buckets
    const bb = BUCKETS.map(() => []); rows.forEach(r => bb[r[O.b]].push(r));
    ctx.buckets = bb.map(agg);
    // categories
    const cat = new Float64Array(C.length), items = new Float64Array(C.length);
    for (const r of X.cat_cube) if (inRange(r[0]) && (sIdx < 0 || r[1] === sIdx)) { cat[r[2]] += r[4]; items[r[2]] += r[3]; }
    ctx.cats = Array.from(cat, (v, i) => ({ name: C[i], rev: v, items: items[i] })).filter(c => c.rev > 0).sort((a, b) => b.rev - a.rev);
    ctx.catTotal = ctx.cats.reduce((a, b) => a + b.rev, 0);
    // payments: [m, s, ptype, instBucket, orders, rev, payValue]
    const pt = X.ptypes.map(() => ({ n: 0, pv: 0 })), ib = INST.map(() => ({ n: 0, pv: 0 }));
    for (const r of X.pay_cube) if (inRange(r[0]) && (sIdx < 0 || r[1] === sIdx)) {
      pt[r[2]].n += r[4]; pt[r[2]].pv += r[6]; if (r[2] === 0) { ib[r[3]].n += r[4]; ib[r[3]].pv += r[6]; }
    }
    ctx.pay = pt; ctx.inst = ib;
    return ctx;
  }

  const periodText = st => st.from === st.to ? D.monthLabel(M[st.from]) : `${D.monthLabel(M[st.from])} – ${D.monthLabel(M[st.to])}`;
  const where = st => (st.state === 'all' ? 'all states' : UF[st.state]);
  function delta(cur, prev, upGood = true, kind = 'pct') {
    if (prev == null || cur == null) return null;
    const ch = kind === 'pct' ? cur / prev - 1 : cur - prev;
    if (!isFinite(ch)) return null;
    const dir = ch > 0.0005 ? 'up' : ch < -0.0005 ? 'down' : 'flat';
    const tone = dir === 'flat' ? 'flat' : (dir === 'up') === upGood ? 'good' : 'bad';
    const text = kind === 'pct' ? F.signedPct(ch) : kind === 'pp' ? F.pp(ch) : (ch >= 0 ? '+' : '−') + F.num(Math.abs(ch), 2);
    return { dir, tone, text };
  }

  D.init({
    currency: 'R$',
    tabs: [
      { id: 'sales', label: 'Sales overview' },
      { id: 'delivery', label: 'Delivery & reviews' },
      { id: 'customers', label: 'Customers & sellers', static: 'Full-period view (Sep 2016 – Sep 2018). The filters apply to the other two pages.' }
    ],
    filters: [
      { type: 'period', label: 'Period', labels: M, fmt: D.monthLabel,
        presets: [{ label: 'All time', from: 0, to: M.length - 1 }, { label: '2017', from: mIdx('2017-01'), to: mIdx('2017-12') }, { label: '2018 Jan–Aug', from: mIdx('2018-01'), to: mIdx('2018-08') }] },
      { type: 'select', key: 'state', label: 'Customer state', all: 'All states', options: Object.keys(UF).sort().map(k => [k, `${k} · ${UF[k]}`]) }
    ],
    scope: ctx => `<b>${F.int(ctx.tot.n)}</b> orders · ${D.esc(where(ctx.st))}`,
    compute
  });

  /* ======================= SALES ======================= */
  const spk = (mo, f) => mo.map(x => (x.n >= 300 ? f(x) : null));
  D.kpis('sales', ctx => {
    const t = ctx.tot, p = ctx.prev, mo = ctx.monthly;
    const yoy = p ? ' vs same months a year earlier' : '';
    return [
      { hero: true, label: 'Product revenue', value: F.money(t.rev), delta: p && delta(t.rev, p.rev), sub: p ? yoy : `${periodText(ctx.st)} · excl. freight`, spark: spk(mo, x => x.rev) },
      { label: 'Orders', value: F.int(t.n), delta: p && delta(t.n, p.n), sub: p ? 'YoY' : 'valid sales', spark: spk(mo, x => x.n) },
      { label: 'Average order', value: F.money2(t.aov || 0), delta: p && delta(t.aov, p.aov), sub: p ? 'YoY' : 'product revenue / order', spark: spk(mo, x => x.aov) },
      { label: 'Average review', value: t.review ? stars(t.review) : '–', delta: p && delta(t.review, p.review, true, 'abs'), sub: p ? 'YoY' : `${F.int(t.rvn)} reviews`, spark: spk(mo, x => x.review) },
      { label: 'Late deliveries', value: F.pct(t.lateRate), delta: p && delta(t.lateRate, p.lateRate, false, 'pp'), sub: p ? 'YoY' : 'of delivered orders', spark: spk(mo, x => x.lateRate) }
    ];
  });

  D.card({
    tab: 'sales', id: 'trend', span: 8, height: 320, title: 'Monthly sales',
    controls: [{ key: 'metric', label: 'Metric', value: 'rev', options: [['rev', 'Revenue'], ['n', 'Orders'], ['aov', 'Avg order']] }],
    sub: (ctx, c) => {
      const mo = ctx.monthly.filter(x => x.n > 0); if (!mo.length) return 'No orders in this selection.';
      if (ctx.prev && c.metric !== 'aov') { const k = c.metric; return `<b>${F.signedPct(ctx.tot[k] / ctx.prev[k] - 1)}</b> vs the same months a year earlier (${k === 'rev' ? F.money(ctx.prev.rev) + ' → ' + F.money(ctx.tot.rev) : F.int(ctx.prev.n) + ' → ' + F.int(ctx.tot.n)})`; }
      const best = mo.reduce((a, b) => (b[c.metric] > a[c.metric] ? b : a));
      const v = c.metric === 'rev' ? F.money(best.rev) : c.metric === 'n' ? F.int(best.n) : F.money2(best.aov);
      return `Peak month: <b>${D.monthLabel(M[best.m])}</b> (${v})${M[best.m] === '2017-11' ? ', the Black Friday month' : ''}`;
    },
    render(ctx, c) {
      const k = c.metric, fmt = k === 'rev' ? F.money : k === 'n' ? F.int : F.money2;
      const vals = ctx.monthly.map(x => (x.n ? x[k] : null));
      const max = Math.max(...vals.filter(v => v != null));
      const T = D.T;
      return {
        option: {
          grid: D.grid({ top: 22 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const x = ctx.monthly[ps[0].dataIndex];
            return D.tip(D.monthLabel(M[x.m]), [{ color: T.s[0], sq: true, value: fmt(x[k] || 0), name: ({ rev: 'revenue', n: 'orders', aov: 'average order' })[k] }],
              `${F.int(x.n)} orders · ${F.money(x.rev)} revenue${x.n < 1000 ? ' · low-volume month' : ''}`); } }),
          xAxis: D.catAxis(ctx.months.map(m => D.monthShort(M[m]))),
          yAxis: D.valAxis({ fmt: k === 'n' ? F.axis : v => D.cur + F.axis(v) }),
          series: [D.bar({ color: T.s[0], data: vals.map(v => ({ value: v, label: v === max && vals.length > 1 ? D.valueLabel(fmt) : undefined })) })]
        },
        table: { head: ['Month', 'Orders', 'Revenue', 'Avg order'], rows: ctx.monthly.map(x => [D.monthLabel(M[x.m]), F.int(x.n), F.money2(x.rev), x.n ? F.money2(x.aov) : '–']) },
        note: ctx.st.from === 0 ? 'Sep–Dec 2016 and Sep 2018 sit at the edges of the dataset and have very few orders.' : null
      };
    }
  });

  function stateMap(ctx, c, metricDefs) {
    const md = metricDefs[c.metric];
    const tiles = ctx.byState.map(s => ({ code: s.code, x: TILE[s.code][0], y: TILE[s.code][1], value: s.n ? md.val(s) : null,
      sub: s.n ? `${F.int(s.n)} orders · ${F.money(s.rev)}` : '' }));
    return {
      option: D.tileMap(tiles, { metric: md.label, fmt: md.fmt, reverse: md.reverse, name: code => `${code} · ${UF[code]}`, selected: ctx.st.state,
        onClick: true, clickHint: 'Click to filter' }),
      onClick: p => { const code = p.data && p.data[3]; if (code) D.set({ state: ctx.st.state === code ? 'all' : code }); },
      table: { head: ['State', 'Orders', 'Revenue', md.label], rows: ctx.byState.filter(s => s.n).sort((a, b) => b.rev - a.rev).map(s => [`${s.code} · ${UF[s.code]}`, F.int(s.n), F.money2(s.rev), md.fmt(md.val(s))]) }
    };
  }
  const SALES_MAP = {
    share: { label: 'Revenue', val: s => s.rev, fmt: v => F.money(v) },
    n: { label: 'Orders', val: s => s.n, fmt: F.int },
    aov: { label: 'Average order', val: s => s.aov, fmt: F.money2 }
  };
  D.card({
    tab: 'sales', id: 'map', span: 4, height: 320, title: 'Where customers buy',
    controls: [{ key: 'metric', value: 'share', options: [['share', 'Revenue'], ['n', 'Orders'], ['aov', 'Avg order']] }],
    sub: ctx => { const top = ctx.byState.slice().sort((a, b) => b.rev - a.rev)[0]; return `<b>${top.code}</b> buys ${F.pct(top.rev / ctx.allRev, 0)} of revenue · click a state to filter`; },
    render: (ctx, c) => stateMap(ctx, c, SALES_MAP)
  });

  D.card({
    tab: 'sales', id: 'cats', span: 7, height: 360, title: 'Top categories by revenue',
    sub: ctx => { const t3 = ctx.cats.slice(0, 3).reduce((a, b) => a + b.rev, 0); return ctx.cats.length ? `Top 3 categories bring <b>${F.pct(t3 / ctx.catTotal)}</b> of revenue; ${ctx.cats.length} categories sold` : 'No sales in this selection.'; },
    render(ctx) {
      const top = ctx.cats.slice(0, 10).reverse(), T = D.T;
      return {
        option: {
          grid: D.grid({ top: 4, right: 96 }),
          tooltip: D.tooltip({ trigger: 'item', formatter: p => { const x = top[p.dataIndex]; return D.tip(catName(x.name), [{ color: T.s[0], sq: true, value: F.money(x.rev), name: 'revenue' }, { value: F.pct(x.rev / ctx.catTotal), name: 'of revenue' }, { value: F.int(x.items), name: 'items sold' }]); } }),
          xAxis: D.valAxis({ fmt: v => D.cur + F.axis(v), splitNumber: 4 }),
          yAxis: D.catAxis(top.map(x => catName(x.name)), { axisLabel: { color: D.T.ink, fontSize: 12, width: 170, overflow: 'truncate' } }),
          series: [D.bar({ horizontal: true, color: T.s[0], barMaxWidth: 18, data: top.map(x => x.rev),
            label: { show: true, position: 'right', color: T.ink, fontSize: 11.5, fontWeight: 600, fontFamily: T.font, formatter: p => `${F.money(p.value)}  ·  ${F.pct(p.value / ctx.catTotal)}` } })]
        },
        table: { head: ['#', 'Category', 'Items', 'Revenue', 'Share'], rows: ctx.cats.map((x, i) => [String(i + 1), catName(x.name), F.int(x.items), F.money2(x.rev), F.pct(x.rev / ctx.catTotal, 2)]), align: [null, 'left'] }
      };
    }
  });

  D.card({
    tab: 'sales', id: 'pay', span: 5, height: 360, title: 'How customers pay',
    sub: ctx => { const tot = ctx.pay.reduce((a, b) => a + b.n, 0); const cc = ctx.pay[0].n / tot; const i1 = ctx.inst[1], i5 = ctx.inst[5];
      return i1.n && i5.n ? `Credit card on <b>${F.pct(cc, 0)}</b> of orders; 10+ installments = <b>${(i5.pv / i5.n / (i1.pv / i1.n)).toFixed(1)}×</b> the basket` : `Credit card on <b>${F.pct(cc, 0)}</b> of orders`; },
    render(ctx) {
      const T = D.T, tot = ctx.pay.reduce((a, b) => a + b.n, 0);
      const box = D.el('div');
      box.appendChild(D.el('div', 'f-label', 'Main payment method, share of orders'));
      box.appendChild(D.segbar(X.ptypes.map((p, i) => ({ label: PTYPE[p], value: ctx.pay[i].n, color: T.s[i], extra: F.int(ctx.pay[i].n) + ' orders' }))));
      const h = D.el('div', 'f-label', 'Credit card: average payment by number of installments'); h.style.marginTop = '22px'; box.appendChild(h);
      const rows = ctx.inst.slice(1); const max = Math.max(...rows.map(r => (r.n ? r.pv / r.n : 0)));
      const list = D.el('div'); list.style.marginTop = '8px';
      rows.forEach((r, i) => {
        const avg = r.n ? r.pv / r.n : 0;
        const row = D.el('div'); row.style.cssText = 'display:grid;grid-template-columns:76px 1fr 96px;gap:10px;align-items:center;padding:5px 0;font-size:12.5px';
        row.appendChild(D.el('span', null, INST[i + 1])); const track = D.el('div'); track.style.cssText = 'height:14px;display:flex';
        const fill = D.el('div'); fill.style.cssText = `width:${(100 * avg / max).toFixed(1)}%;background:${T.seq[3 + i * 2]};border-radius:0 4px 4px 0`; track.appendChild(fill);
        row.appendChild(track); const v = D.el('span', null, `${F.money2(avg)}`); v.style.cssText = 'text-align:right;font-weight:600;font-variant-numeric:tabular-nums'; row.appendChild(v);
        row.title = `${INST[i + 1]}: ${F.int(r.n)} orders, average ${F.money2(avg)}`; list.appendChild(row);
      });
      box.appendChild(list);
      return {
        html: box,
        table: { head: ['Payment', 'Orders', 'Share', 'Avg payment'], rows: X.ptypes.map((p, i) => [PTYPE[p], F.int(ctx.pay[i].n), F.pct(ctx.pay[i].n / tot), ctx.pay[i].n ? F.money2(ctx.pay[i].pv / ctx.pay[i].n) : '–'])
          .concat(rows.map((r, i) => ['Credit card · ' + INST[i + 1] + (i ? ' installments' : ''), F.int(r.n), F.pct(r.n / tot), r.n ? F.money2(r.pv / r.n) : '–'])) },
        note: 'Main method = the method that paid the largest share of the order.'
      };
    }
  });

  /* ======================= DELIVERY ======================= */
  D.kpis('delivery', ctx => {
    const t = ctx.tot, p = ctx.prev, mo = ctx.monthly;
    return [
      { hero: true, label: 'Late deliveries', value: F.pct(t.lateRate), delta: p && delta(t.lateRate, p.lateRate, false, 'pp'), sub: p ? 'vs same months a year earlier' : `${F.int(t.late)} of ${F.int(t.dlv)} delivered orders`, spark: spk(mo, x => x.lateRate) },
      { label: 'Average delivery time', value: t.avgDays ? F.num(t.avgDays) + ' days' : '–', delta: p && delta(t.avgDays, p.avgDays, false), sub: p ? 'YoY' : 'purchase → doorstep', spark: spk(mo, x => x.avgDays) },
      { label: 'Promised delivery time', value: t.avgEst ? F.num(t.avgEst) + ' days' : '–', sub: t.avgEst ? `${F.num(t.avgEst - t.avgDays)} days of buffer on average` : '', spark: spk(mo, x => x.avgEst) },
      { label: 'Average review', value: t.review ? stars(t.review) : '–', delta: p && delta(t.review, p.review, true, 'abs'), sub: p ? 'YoY' : `${F.int(t.rvn)} reviews`, spark: spk(mo, x => x.review) },
      { label: '1–2 star reviews', value: F.pct(t.lowShare), delta: p && delta(t.lowShare, p.lowShare, false, 'pp'), sub: p ? 'YoY' : 'share of reviewed orders', spark: spk(mo, x => x.lowShare) }
    ];
  });

  D.card({
    tab: 'delivery', id: 'delay', span: 7, height: 320, title: 'Review score by delivery timing',
    sub: ctx => { const t = ctx.tot; return t.lateRv && t.onRv ? `Late orders average <b>${stars(t.lateRs / t.lateRv)}</b> vs <b>${stars(t.onRs / t.onRv)}</b> when early or on time` : 'Not enough reviewed orders in this selection.'; },
    render(ctx) {
      const T = D.T, b = ctx.buckets.slice(1), names = BUCKETS.slice(1);
      const val = x => (x.rvn >= 20 ? +(x.rvs / x.rvn).toFixed(2) : null);
      const mk = (late, color, name) => D.bar({ name, color, stack: 'one', itemStyle: { borderRadius: [4, 4, 0, 0], borderWidth: 0 },
        data: b.map((x, i) => ((i >= 3) === late ? val(x) : null)), label: D.valueLabel(v => F.num(v, 2)) });
      return {
        option: {
          grid: D.grid({ top: 36 }), legend: D.legend({ data: ['Early or on time', 'Late'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const x = b[ps[0].dataIndex];
            return D.tip(names[ps[0].dataIndex], [{ color: ps[0].dataIndex >= 3 ? T.critical : T.s[0], sq: true, value: x.rvn ? stars(x.rvs / x.rvn) : '–', name: 'average review' },
              { value: x.rvn ? F.pct(x.low / x.rvn, 0) : '–', name: 'gave 1–2 stars' }], `${F.int(x.n)} delivered orders`); } }),
          xAxis: D.catAxis(names, { axisLabel: { interval: 0, fontSize: 11 } }),
          yAxis: D.valAxis({ min: 0, max: 5, interval: 1, fmt: v => v + '★' }),
          series: [mk(false, T.s[0], 'Early or on time'), mk(true, T.critical, 'Late')]
        },
        table: { head: ['Delivery timing', 'Orders', 'Share', 'Avg review', '1–2 stars'], rows: ctx.buckets.map((x, i) => [BUCKETS[i], F.int(x.n), F.pct(x.n / ctx.tot.n), x.rvn ? stars(x.rvs / x.rvn) : '–', x.rvn ? F.pct(x.low / x.rvn) : '–']) },
        note: 'Delay = delivery date minus the date promised at checkout. Buckets with fewer than 20 reviews are hidden.'
      };
    }
  });

  D.card({
    tab: 'delivery', id: 'mix', span: 5, height: 320, title: 'Star ratings: on time vs late',
    sub: ctx => { const t = ctx.tot; return t.lateRv ? `<b>${F.pct(t.lateLow / t.lateRv, 0)}</b> of late orders get 1–2 stars, against ${F.pct(t.onLow / t.onRv, 0)} on time` : ''; },
    render(ctx) {
      const T = D.T, t = ctx.tot, rows = [['Late', t.lateSt], ['Early or on time', t.onSt]];
      const series = [0, 1, 2, 3, 4].map(k => D.bar({ name: (k + 1) + '★', stack: 'mix', color: T.div5[k], barMaxWidth: 44, horizontal: true,
        data: rows.map(r => { const s = r[1].reduce((a, b) => a + b, 0); return s ? r[1][k] / s : 0; }),
        label: { show: true, position: 'inside', fontSize: 11.5, fontWeight: 650, fontFamily: T.font, color: D.textOn(T.div5[k]), formatter: p => (p.value >= 0.08 ? F.pct(p.value, 0) : '') } }));
      return {
        option: {
          grid: D.grid({ top: 34, left: 0 }), legend: D.legend({ data: series.map(s => s.name) }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => D.tip(rows[ps[0].dataIndex][0], ps.slice().reverse().map(p => ({ color: p.color, sq: true, value: F.pct(p.value), name: p.seriesName }))) }),
          xAxis: D.valAxis({ max: 1, interval: 0.25, fmt: v => F.pct(v, 0) }),
          yAxis: D.catAxis(rows.map(r => r[0]), { axisLabel: { color: T.ink, fontSize: 12 } }),
          series
        },
        table: { head: ['Delivery', '1★', '2★', '3★', '4★', '5★', 'Reviews'], rows: rows.map(r => { const s = r[1].reduce((a, b) => a + b, 0); return [r[0]].concat(r[1].map(v => F.pct(s ? v / s : 0))).concat([F.int(s)]); }) }
      };
    }
  });

  D.card({
    tab: 'delivery', id: 'latetrend', span: 7, height: 300, title: 'Late-delivery rate by month',
    sub: ctx => { const mo = ctx.monthly.filter(x => x.dlv >= 300).sort((a, b) => b.lateRate - a.lateRate).slice(0, 3);
      return mo.length ? 'Worst months: ' + mo.map(x => `<b>${D.monthShort(M[x.m])}</b> ${F.pct(x.lateRate)}`).join(' · ') : ''; },
    render(ctx) {
      const T = D.T, mo = ctx.monthly, data = mo.map(x => (x.dlv >= 300 ? x.lateRate : null));
      const max = Math.max(...data.filter(v => v != null));
      return {
        option: {
          tooltip: D.tooltip({ formatter: ps => { const x = mo[ps[0].dataIndex]; return D.tip(D.monthLabel(M[x.m]), [{ color: T.critical, value: x.dlv ? F.pct(x.lateRate) : '–', name: 'late' }, { value: x.review ? stars(x.review) : '–', name: 'average review' }], `${F.int(x.dlv)} delivered orders`); } }),
          grid: D.grid({ top: 24, right: 26 }),
          xAxis: D.catAxis(ctx.months.map(m => D.monthShort(M[m])), { boundaryGap: false }),
          yAxis: D.valAxis({ fmt: v => F.pct(v, 0), min: 0 }),
          series: [D.line({ color: T.critical, area: true, data,
            markPoint: data.some(v => v != null) ? { symbol: 'circle', symbolSize: 9, itemStyle: { color: T.critical, borderColor: T.surface, borderWidth: 2 },
              label: { show: true, position: 'top', distance: 8, color: T.ink, fontSize: 11.5, fontWeight: 600, fontFamily: T.font, formatter: () => F.pct(max) },
              data: [{ coord: [data.indexOf(max), max] }] } : undefined })]
        },
        table: { head: ['Month', 'Delivered', 'Late', 'Late %', 'Avg review'], rows: mo.map(x => [D.monthLabel(M[x.m]), F.int(x.dlv), F.int(x.late), x.dlv ? F.pct(x.lateRate) : '–', x.review ? stars(x.review) : '–']) },
        note: 'Months with fewer than 300 delivered orders are left out of the line.'
      };
    }
  });

  const DLV_MAP = {
    days: { label: 'Average delivery days', val: s => s.avgDays, fmt: v => F.num(v) + ' d' },
    late: { label: 'Late rate', val: s => s.lateRate, fmt: v => F.pct(v) },
    frt: { label: 'Freight as % of product value', val: s => s.frtPct, fmt: v => F.pct(v) }
  };
  D.card({
    tab: 'delivery', id: 'dmap', span: 5, height: 300, title: 'Service level by state',
    controls: [{ key: 'metric', value: 'days', options: [['days', 'Days'], ['late', 'Late %'], ['frt', 'Freight %']] }],
    sub: (ctx, c) => { const md = DLV_MAP[c.metric]; const s = ctx.byState.filter(x => x.dlv >= 50 && md.val(x) != null).sort((a, b) => md.val(a) - md.val(b));
      return s.length ? `Best <b>${s[0].code}</b> ${md.fmt(md.val(s[0]))} · worst <b>${s[s.length - 1].code}</b> ${md.fmt(md.val(s[s.length - 1]))} (states with 50+ deliveries)` : ''; },
    render: (ctx, c) => stateMap(ctx, c, DLV_MAP)
  });

  /* ======================= CUSTOMERS & SELLERS (full period) ======================= */
  const ST = X.static;
  const ALL = agg(X.order_cube);
  D.kpis('customers', () => {
    const rep = ST.repeat, cust = rep.reduce((a, r) => a + r[1], 0), rev = rep.reduce((a, r) => a + r[2], 0);
    const repC = cust - rep[0][1], repR = rev - rep[0][2];
    const top1 = ST.seller_lorenz.find(p => p[0] >= 1), c80 = ST.cat_pareto.findIndex(p => p[2] >= 80) + 1;
    return [
      { hero: true, label: 'Unique customers', value: F.int(cust), sub: `${F.int(ALL.n)} orders · ${F.num(ALL.n / cust, 2)} orders per customer` },
      { label: 'Repeat customers', value: F.pct(repC / cust), sub: `${F.int(repC)} came back` },
      { label: 'Revenue from repeat buyers', value: F.pct(repR / rev), sub: 'one-time buyers carry the rest' },
      { label: 'Top 1% of sellers', value: F.pct(top1[1] / 100, 0), sub: `of revenue · ${F.int(ST.n_sellers)} sellers` },
      { label: 'Categories for 80% of revenue', value: `${c80} of ${ST.cat_pareto.length}`, sub: 'a long tail of small categories' }
    ];
  });

  D.card({
    tab: 'customers', id: 'rfm', span: 7, height: 340, title: 'RFM segments: customers vs revenue',
    sub: () => { const r = ST.rfm, c = r.reduce((a, x) => a + x[1], 0), v = r.reduce((a, x) => a + x[2], 0);
      const pick = r.filter(x => x[0] === 'New high-value' || x[0] === 'At risk, high value');
      return `New high-value + at-risk high value: <b>${F.pct(pick.reduce((a, x) => a + x[1], 0) / c, 0)}</b> of customers, <b>${F.pct(pick.reduce((a, x) => a + x[2], 0) / v, 0)}</b> of revenue`; },
    render() {
      const T = D.T, r = ST.rfm.slice().reverse(), c = r.reduce((a, x) => a + x[1], 0), v = r.reduce((a, x) => a + x[2], 0);
      const lab = D.valueLabel(x => F.pct(x, 0), 'right', { fontWeight: 500, color: T.ink2 });
      return {
        option: {
          grid: D.grid({ top: 34, right: 40 }), legend: D.legend({ data: ['Share of customers', 'Share of revenue'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const x = r[ps[0].dataIndex]; return D.tip(x[0], ps.map(p => ({ color: p.color, sq: true, value: F.pct(p.value), name: p.seriesName.toLowerCase() })), `${F.int(x[1])} customers · avg spend ${F.money2(x[3])}`); } }),
          xAxis: D.valAxis({ fmt: v2 => F.pct(v2, 0), splitNumber: 4 }),
          yAxis: D.catAxis(r.map(x => x[0]), { axisLabel: { color: T.ink, fontSize: 12 } }),
          series: [D.bar({ name: 'Share of customers', horizontal: true, color: T.s[0], barMaxWidth: 12, barGap: '25%', data: r.map(x => x[1] / c), label: lab }),
            D.bar({ name: 'Share of revenue', horizontal: true, color: T.s[1], barMaxWidth: 12, data: r.map(x => x[2] / v), label: lab })]
        },
        table: { head: ['Segment', 'Customers', 'Share', 'Revenue', 'Share', 'Avg spend'], rows: ST.rfm.map(x => [x[0], F.int(x[1]), F.pct(x[1] / c), F.money2(x[2]), F.pct(x[2] / v), F.money2(x[3])]) },
        note: 'Recency and monetary scores are quintiles (NTILE 5); frequency is rule-based because 97% of customers bought once.'
      };
    }
  });

  D.card({
    tab: 'customers', id: 'lorenz', span: 5, height: 340, title: 'Seller revenue concentration',
    sub: () => { const p1 = ST.seller_lorenz.find(p => p[0] >= 1), p20 = ST.seller_lorenz.find(p => p[0] >= 20); return `Top 1% of sellers earn <b>${F.pct(p1[1] / 100, 0)}</b> of revenue; the top 20% earn <b>${F.pct(p20[1] / 100, 0)}</b>`; },
    render() {
      const T = D.T, L = ST.seller_lorenz;
      const marks = [1, 20].map(k => L.find(p => p[0] >= k));
      return {
        option: {
          grid: D.grid({ top: 16, right: 20, bottom: 18 }),
          tooltip: D.tooltip({ formatter: ps => { const p = ps.find(x => x.seriesIndex === 0); return p ? D.tip(`Top ${F.num(p.value[0], 1)}% of sellers`, [{ color: T.s[0], value: F.pct(p.value[1] / 100), name: 'of revenue' }]) : ''; } }),
          xAxis: { type: 'value', min: 0, max: 100, name: '% of sellers (largest first)', nameLocation: 'middle', nameGap: 26, nameTextStyle: { color: T.ink2, fontSize: 11 }, axisLine: { lineStyle: { color: T.axis } }, axisTick: { show: false }, splitLine: { show: false }, axisLabel: { color: T.ink2, fontSize: 11, formatter: v => v + '%' } },
          yAxis: D.valAxis({ min: 0, max: 100, interval: 25, fmt: v => v + '%' }),
          series: [D.line({ color: T.s[0], area: true, data: L.map(p => [p[0], p[1]]),
              markPoint: { symbol: 'circle', symbolSize: 9, itemStyle: { color: T.s[0], borderColor: T.surface, borderWidth: 2 },
                label: { show: true, position: 'right', distance: 8, color: T.ink, fontSize: 11.5, fontWeight: 600, fontFamily: T.font, formatter: p => `Top ${Math.round(p.data.coord[0])}% → ${Math.round(p.data.coord[1])}%` },
                data: marks.map(p => ({ coord: [p[0], p[1]] })) } }),
            { type: 'line', data: [[0, 0], [100, 100]], symbol: 'none', silent: true, lineStyle: { color: T.axis, width: 1 }, tooltip: { show: false } }]
        },
        table: { head: ['Top % of sellers', 'Cumulative revenue share'], rows: [1, 5, 10, 20, 50, 100].map(k => { const p = L.find(x => x[0] >= k); return [`Top ${k}%`, F.pct(p[1] / 100)]; }) },
        note: 'The gray diagonal is perfect equality (every seller earns the same).'
      };
    }
  });

  D.card({
    tab: 'customers', id: 'supply', span: 7, height: 360, title: 'Supply vs demand by state',
    sub: () => { const sp = ST.supply_demand.find(x => x[0] === 'SP'); return `São Paulo sellers ship <b>${F.pct(sp[1] / 100, 0)}</b> of sales, while São Paulo customers buy <b>${F.pct(sp[2] / 100, 0)}</b>`; },
    render() {
      const T = D.T, top = ST.supply_demand.slice(0, 12).reverse();
      return {
        option: {
          grid: D.grid({ top: 34, right: 30 }), legend: D.legend({ data: ['Sold by sellers in the state', 'Bought by customers in the state'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const x = top[ps[0].dataIndex]; return D.tip(`${x[0]} · ${UF[x[0]]}`, ps.map(p => ({ color: p.color, sq: true, value: F.pct(p.value / 100), name: p.seriesIndex ? 'bought here' : 'sold from here' })), `${F.int(x[3])} sellers`); } }),
          xAxis: D.valAxis({ fmt: v => v + '%', splitNumber: 4 }),
          yAxis: D.catAxis(top.map(x => x[0]), { axisLabel: { color: T.ink, fontSize: 12 } }),
          series: [D.bar({ name: 'Sold by sellers in the state', horizontal: true, color: T.s[0], barMaxWidth: 10, barGap: '30%', data: top.map(x => x[1]) }),
            D.bar({ name: 'Bought by customers in the state', horizontal: true, color: T.s[1], barMaxWidth: 10, data: top.map(x => x[2]) })]
        },
        table: { head: ['State', 'Sellers', 'Share of sales (supply)', 'Share of purchases (demand)'], rows: ST.supply_demand.map(x => [`${x[0]} · ${UF[x[0]] || ''}`, F.int(x[3]), F.pct(x[1] / 100, 2), F.pct(x[2] / 100, 2)]) },
        note: 'Shares of product revenue (valid sales). Top 12 states shown; the table lists all of them.'
      };
    }
  });

  D.card({
    tab: 'customers', id: 'pareto', span: 5, height: 360, title: 'Category revenue: the 80/20 curve',
    sub: () => { const k = ST.cat_pareto.findIndex(p => p[2] >= 80) + 1; return `<b>${k}</b> of ${ST.cat_pareto.length} categories (${F.pct(k / ST.cat_pareto.length, 0)}) produce 80% of revenue`; },
    render() {
      const T = D.T, P = ST.cat_pareto, k = P.findIndex(p => p[2] >= 80);
      return {
        option: {
          grid: D.grid({ top: 16, right: 20, bottom: 18 }),
          tooltip: D.tooltip({ formatter: ps => { const i = ps[0].dataIndex, p = P[i]; return D.tip(`#${i + 1} ${catName(p[0])}`, [{ color: T.s[0], value: F.pct(p[2] / 100), name: 'cumulative share' }, { value: F.money(p[1]), name: 'category revenue' }]); } }),
          xAxis: { type: 'category', data: P.map((p, i) => i + 1), boundaryGap: false, name: 'Categories ranked by revenue', nameLocation: 'middle', nameGap: 26, nameTextStyle: { color: T.ink2, fontSize: 11 }, axisLine: { lineStyle: { color: T.axis } }, axisTick: { show: false }, axisLabel: { color: T.ink2, fontSize: 11, interval: 9 } },
          yAxis: D.valAxis({ min: 0, max: 100, interval: 20, fmt: v => v + '%' }),
          series: [D.line({ color: T.s[0], area: true, data: P.map(p => p[2]),
            markLine: { silent: true, symbol: 'none', lineStyle: { color: T.axis, type: 'solid', width: 1 }, label: { show: false }, data: [{ yAxis: 80 }] },
            markPoint: { symbol: 'circle', symbolSize: 9, itemStyle: { color: T.s[0], borderColor: T.surface, borderWidth: 2 }, label: { show: true, position: 'right', distance: 8, color: T.ink, fontSize: 11.5, fontWeight: 600, fontFamily: T.font, formatter: `${k + 1} categories → 80%` }, data: [{ coord: [k, P[k][2]] }] } })]
        },
        table: { head: ['#', 'Category', 'Revenue', 'Cumulative share'], rows: P.map((p, i) => [String(i + 1), catName(p[0]), F.money2(p[1]), F.pct(p[2] / 100)]), align: [null, 'left'] }
      };
    }
  });

  D.start();
})();
