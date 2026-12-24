// Page behaviour for the Goodward console. No build step: this file is served
// as it is. Charts follow the lite design system's ECharts rules.

document.addEventListener('alpine:init', () => {
  Alpine.store('nav', { activePath: window.location.pathname });
});
document.addEventListener('DOMContentLoaded', () => {
  document.body.addEventListener('htmx:afterSettle', syncNav);
  document.body.addEventListener('htmx:responseError', (e) => showToast('The server answered ' + e.detail.xhr.status + '.'));
  document.body.addEventListener('htmx:sendError', () => showToast('The server did not answer. Is it still running?'));
});
function syncNav() {
  if (window.Alpine && Alpine.store('nav')) Alpine.store('nav').activePath = window.location.pathname;
}
window.addEventListener('popstate', syncNav);

function showToast(text) {
  const el = document.createElement('div');
  el.className = 'toast bg-bad-50 text-bad-500 border rounded px-4 py-2 text-sm shadow';
  el.textContent = text;
  document.body.appendChild(el);
  setTimeout(() => el.remove(), 5000);
}

// Cmd/Ctrl+Enter runs the expression being typed.
document.addEventListener('keydown', (e) => {
  if ((e.metaKey || e.ctrlKey) && e.key === 'Enter' && e.target.matches('textarea[name=expr]')) {
    e.preventDefault();
    e.target.form.requestSubmit();
  }
});

// A history entry or an example: put it in the input and run it.
document.addEventListener('click', (e) => {
  const item = e.target.closest('[data-expr]');
  if (!item) return;
  const input = document.querySelector('#expr');
  if (!input) return;
  input.value = item.dataset.expr;
  input.rows = Math.max(3, item.dataset.expr.split('\n').length);
  input.focus();
  if (item.dataset.run !== 'no') input.form.requestSubmit();
});

// Draw the chart described by a JSON blob into an element. Called by the
// inline script of each result fragment, so it runs again on every swap.
function renderChart(elId, dataId) {
  // While htmx swaps content in, a new element briefly carries the old one's
  // attributes, height included. Draw once that has settled, so the chart is
  // sized to its own box.
  setTimeout(() => drawChart(elId, dataId), 60);
}

function drawChart(elId, dataId) {
  const el = document.getElementById(elId);
  const node = document.getElementById(dataId);
  if (!el || !node || !window.echarts) return;
  drawSpec(elId, JSON.parse(node.textContent), false);
}

// Draw, or redraw, a chart from its spec. animate lets a scrub or a played
// step glide between values; a first draw stays still.
function drawSpec(elId, spec, animate) {
  const el = document.getElementById(elId);
  if (!el || !window.echarts) return;
  const existing = echarts.getInstanceByDom(el);
  if (existing && !animate) existing.dispose();
  const chart = existing || echarts.init(el);
  if (!el.dataset.chartInit) {
    window.addEventListener('resize', () => chart.resize());
    el.dataset.chartInit = '1';
  }
  const orange = '#c2410c';
  const quiet = { show: false };
  if (spec.kind === 'heat') {
    // A grid of numbers as shaded cells, row 1 at the top. Small grids show their numbers.
    const rows = spec.rows, cols = rows[0].length, cells = [];
    let lo = Infinity, hi = -Infinity;
    rows.forEach((r, i) => r.forEach((v, j) => { if (v !== null) { cells.push([j, i, v]); lo = Math.min(lo, v); hi = Math.max(hi, v); } }));
    const small = rows.length <= 9 && cols <= 9;
    chart.setOption({
      animation: false,
      grid: { left: 8, right: 16, top: 24, bottom: 8, containLabel: true },
      tooltip: { formatter: (p) => 'row ' + (p.value[1] + 1) + ', column ' + (p.value[0] + 1) + ': ' + (+p.value[2].toFixed(4)) },
      xAxis: { type: 'category', position: 'top', data: Array.from({ length: cols }, (_, j) => j + 1), axisTick: quiet, axisLine: quiet, splitArea: quiet },
      yAxis: { type: 'category', inverse: true, data: rows.map((_, i) => i + 1), axisTick: quiet, axisLine: quiet, splitArea: quiet },
      visualMap: { show: false, min: lo, max: hi === lo ? lo + 1 : hi, inRange: { color: ['#fdf0e7', '#f4a26b', orange] } },
      series: [{ type: 'heatmap', data: cells, label: { show: small, color: '#1f2937', formatter: (p) => +p.value[2].toFixed(3) }, itemStyle: { borderColor: '#fff', borderWidth: 2 } }],
    });
  } else if (spec.kind === 'waves') {
    // Each list drawn as its own wave, one above the next, like the ways a string can vibrate.
    const n = spec.rows.length, each = 100 / n;
    chart.setOption({
      animation: false,
      grid: spec.rows.map((_, i) => ({ left: 36, right: 16, top: (i * each + 2) + '%', height: (each - 4) + '%' })),
      xAxis: spec.rows.map((r, i) => ({ gridIndex: i, type: 'category', data: r.map((_, k) => k), show: false, boundaryGap: false })),
      yAxis: spec.rows.map((_, i) => ({ gridIndex: i, type: 'value', scale: true, show: true, splitLine: quiet, axisLabel: quiet, axisTick: quiet, axisLine: quiet, name: String(i + 1), nameLocation: 'middle', nameRotate: 0, nameGap: 18, nameTextStyle: { color: '#6b7280' } })),
      series: spec.rows.map((r, i) => ({ type: 'line', xAxisIndex: i, yAxisIndex: i, data: r, showSymbol: false, lineStyle: { color: orange, width: 1.5 }, markLine: { silent: true, symbol: 'none', label: quiet, lineStyle: { color: '#d1d5db', type: 'solid', width: 1 }, data: [{ yAxis: 0 }] } })),
    });
  } else if (spec.kind === 'circle') {
    // Numbers from 0 to 1 placed round a circle, 0 at the top, going clockwise: one turn is one octave.
    const pts = spec.values.map((v, i) => ({ value: [1, ((v % 1) + 1) % 1], name: spec.labels[i] || '' }));
    chart.setOption({
      animation: false,
      polar: { radius: '68%' },
      tooltip: { formatter: (p) => (p.name ? p.name + ': ' : '') + (+p.value[1].toFixed(4)) + ' of a turn' },
      angleAxis: { type: 'value', min: 0, max: 1, startAngle: 90, clockwise: true, interval: 1 / 12, axisLabel: quiet, axisTick: { show: true, length: 4 }, axisLine: { lineStyle: { color: '#9ca3af' } }, splitLine: { lineStyle: { color: '#eef1f4' } } },
      radiusAxis: { min: 0, max: 1, show: false },
      series: [{ type: 'scatter', coordinateSystem: 'polar', data: pts, symbolSize: 14, itemStyle: { color: orange }, label: { show: true, formatter: (p) => p.name, position: 'top', distance: 8, color: '#374151' } }],
    });
  } else if (spec.kind === 'ruler') {
    // Numbers from 0 to 1 marked along one line: places along a string.
    chart.setOption({
      animation: false,
      grid: { left: 24, right: 24, top: 56, bottom: 36 },
      tooltip: { formatter: (p) => (p.name ? p.name + ': ' : '') + (+p.value[0].toFixed(4)) },
      xAxis: { type: 'value', min: 0, max: 1, splitLine: quiet, axisLine: { lineStyle: { color: '#374151', width: 2 } }, axisLabel: { color: '#6b7280' } },
      yAxis: { type: 'value', min: 0, max: 1, show: false },
      series: [{ type: 'scatter', data: spec.values.map((v, i) => ({ value: [v, 0], name: spec.labels[i] || '' })), symbol: 'rect', symbolSize: [3, 34], symbolOffset: [0, -17], itemStyle: { color: orange }, label: { show: true, formatter: (p) => p.name, position: 'top', distance: 6, rotate: 30, align: 'left', color: '#374151' } }],
    });
  } else if (spec.kind === 'turtle') {
    // A turtle's path: its points in the order it walked them, square on the
    // page, with nothing in the way of the line.
    const xs = (spec.rows && spec.rows[0]) || [];
    const ys = (spec.rows && spec.rows[1]) || [];
    if (!xs.length) return;
    const data = xs.map((x, i) => [x, ys[i]]);
    const loHi = (arr) => arr.reduce((a, v) => [Math.min(a[0], v), Math.max(a[1], v)], [Infinity, -Infinity]);
    const [xlo, xhi] = loHi(xs), [ylo, yhi] = loHi(ys);
    const span = Math.max(xhi - xlo, yhi - ylo, 0.000001) / 2 * 1.1;
    const cx = (xlo + xhi) / 2, cy = (ylo + yhi) / 2;
    const axis = (mid) => ({ type: 'value', min: mid - span, max: mid + span, show: false });
    chart.setOption({
      animation: false,
      grid: { left: 8, right: 8, top: 8, bottom: 8 },
      xAxis: axis(cx), yAxis: axis(cy),
      series: [{ type: 'line', data, showSymbol: false, lineStyle: { color: orange, width: 1.5 } }],
    });
    // the path appears in the order the turtle walked it
    if (data.length > 2) {
      const per = Math.ceil(data.length / Math.min(60, data.length));
      let shown = 2;
      const reveal = () => {
        shown = Math.min(data.length, shown + per);
        chart.setOption({ series: [{ data: data.slice(0, shown) }] });
        if (shown < data.length) setTimeout(reveal, 40);
      };
      setTimeout(reveal, 80);
    }
  } else {
  const few = spec.values.length <= 12;
  chart.setOption({
    animation: false,
    grid: { left: 8, right: 16, top: 16, bottom: 8, containLabel: true },
    tooltip: { trigger: 'axis' },
    xAxis: {
      type: 'category', data: spec.labels,
      axisTick: { show: false }, axisLine: { lineStyle: { color: '#d1d5db' } },
      axisLabel: { color: '#6b7280', hideOverlap: true },
    },
    yAxis: {
      type: 'value', scale: spec.kind === 'line',
      splitLine: { show: false }, axisLine: { show: false }, axisTick: { show: false },
      axisLabel: { color: '#6b7280' },
    },
    series: [{
      name: spec.name, type: spec.kind, data: spec.values,
      itemStyle: { color: orange }, lineStyle: { color: orange, width: 1.5 },
      showSymbol: false, barMaxWidth: 48,
      label: { show: spec.kind === 'bar' && few, position: 'top', color: '#374151' },
    }],
  });
  }
  if (animate) chart.setOption({ animation: true, animationDuration: 200 });
}

// ---- The live console -----------------------------------------------------

// The console answers as it types: half a second after the typing stops,
// the line runs against a session it cannot change. A half-typed line says
// nothing; the last answer stays until a whole one arrives.
let previewSeq = 0;
let previewTimer = null;
document.addEventListener('input', (e) => {
  if (!e.target.matches('#expr, #guide-expr')) return;
  clearTimeout(previewTimer);
  previewTimer = setTimeout(sendPreview, 350);
});
async function sendPreview() {
  const input = document.querySelector('#expr') || document.querySelector('#guide-expr');
  if (!input) return;
  const seq = ++previewSeq;
  const guide = input.id === 'guide-expr';
  const params = new URLSearchParams({ expr: input.value });
  if (guide && input.form) {
    const l = input.form.querySelector('input[name=lesson]');
    const f = input.form.querySelector('input[name=frame]');
    if (l && f) { params.set('lesson', l.value); params.set('frame', f.value); }
  }
  try {
    const resp = await fetch(guide ? '/guide/preview' : '/preview', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
    const text = await resp.text();
    if (seq !== previewSeq || text.trim() === '') return;
    const panel = document.querySelector('#result') || document.querySelector('#guide-result');
    if (!panel) return;
    panel.innerHTML = text;
    activateScripts(panel);
  } catch (err) { /* the last answer stays until the server answers again */ }
}

// Scripts placed with innerHTML do not run on their own; copy each one so it
// executes, the way htmx does on a swap.
function activateScripts(container) {
  container.querySelectorAll('script').forEach((old) => {
    const s = document.createElement('script');
    if (old.type) s.type = old.type;
    if (old.id) s.id = old.id;
    s.textContent = old.textContent;
    old.parentNode.replaceChild(s, old);
  });
}

// Scrubbing: the numbers of the line are chips under the result. Dragging
// one rewrites the line and answers as it goes; letting go keeps the change
// like any run.
let scrub = null;
document.addEventListener('pointerdown', (e) => {
  const chip = e.target.closest('.scrub');
  const input = document.querySelector('#expr');
  if (!chip || !input) return;
  const tok = chip.dataset.tok;
  const frac = tok.includes('.') ? tok.split('.')[1].length : 0;
  scrub = { chip, input, tok, nth: +chip.dataset.nth, frac, x0: e.clientX, val: parseFloat(tok), orig: input.value };
  chip.setPointerCapture(e.pointerId);
  e.preventDefault();
});
document.addEventListener('pointermove', (e) => {
  if (!scrub) return;
  const step = Math.pow(10, -scrub.frac) * (e.shiftKey ? 0.1 : 1);
  const next = Math.round((scrub.val + (e.clientX - scrub.x0) * step) / step) * step;
  if (next === scrub.last) return;
  scrub.last = next;
  const text = fmtNumber(next, scrub.frac);
  scrub.chip.textContent = text;
  scrub.input.value = replaceNth(scrub.orig, scrub.tok, scrub.nth, text);
  clearTimeout(previewTimer);
  previewTimer = setTimeout(sendPreview, 80);
});
document.addEventListener('pointerup', () => {
  if (!scrub) return;
  if (scrub.last !== undefined) scrub.input.form.requestSubmit();
  scrub = null;
});
function fmtNumber(v, frac) {
  return frac > 0 ? v.toFixed(frac) : String(Math.round(v));
}
function replaceNth(text, tok, nth, sub) {
  let i = -1;
  for (let k = 0; k <= nth; k++) {
    i = text.indexOf(tok, i + 1);
    if (i < 0) return text;
  }
  return text.slice(0, i) + sub + text.slice(i + tok.length);
}

// Play the steps: walk the evaluation the way it happened, lighting each
// application and redrawing the chart from each value along the way.
document.addEventListener('click', (e) => {
  if (!e.target.closest('#play-steps')) return;
  const node = document.getElementById('steps-data');
  const panel = node && node.closest('#result, #guide-result');
  if (!node || !panel) return;
  const steps = JSON.parse(node.textContent);
  const rows = panel.querySelectorAll('.step-row');
  let i = 0;
  const tick = () => {
    rows.forEach((r) => r.classList.remove('step-current'));
    if (i >= steps.length) return;
    if (rows[i]) rows[i].classList.add('step-current');
    if (steps[i].chart && document.getElementById('chart')) drawSpec('chart', steps[i].chart, true);
    i++;
    setTimeout(tick, 400);
  };
  tick();
});
