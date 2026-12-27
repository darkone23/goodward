// Page behaviour for the Goodward console. No build step: this file is served
// as it is. Charts follow the lite design system's ECharts rules.

document.addEventListener('alpine:init', () => {
  Alpine.store('nav', { activePath: window.location.pathname });
});
document.addEventListener('DOMContentLoaded', () => {
  syncNav();
  document.body.addEventListener('htmx:afterSettle', () => {
    syncNav();
    if (!document.querySelector('.result-hud.is-focused')) document.body.classList.remove('result-focus-open');
  });
  document.body.addEventListener('htmx:responseError', (e) => {
    if (retryExperimentDefault(e)) return;
    showToast('The server answered ' + e.detail.xhr.status + '.');
  });
  document.body.addEventListener('htmx:sendError', (e) => {
    if (retryExperimentDefault(e)) return;
    showToast('The server did not answer. Is it still running?');
  });
  document.body.addEventListener('htmx:beforeSwap', (e) => {
    const panel = e.detail && e.detail.target;
    if (!panel || !panel.classList || !panel.classList.contains('experiment-result')) return;
    const card = panel.closest('.experiment');
    if (card && card._knobMoved) {
      e.detail.shouldSwap = false;
      e.detail.isError = false;
    }
  });
  document.body.addEventListener('htmx:configRequest', (e) => {
    if (e.detail && e.detail.path === '/explore/cell') {
      e.detail.parameters.cells = JSON.stringify(sheetCells());
    }
  });
});
function syncNav() {
  const path = window.location.pathname;
  if (window.Alpine && Alpine.store('nav')) Alpine.store('nav').activePath = path;
  document.querySelectorAll('[data-nav-link]').forEach((link) => {
    const base = link.dataset.navBase || '';
    const active = base !== '' && path.startsWith(base);
    link.classList.toggle('is-active', active);
    if (active) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  });
}
window.addEventListener('popstate', syncNav);

function showToast(text) {
  const el = document.createElement('div');
  el.className = 'toast bg-bad-50 text-bad-500 border rounded px-4 py-2 text-sm shadow';
  el.textContent = text;
  document.body.appendChild(el);
  setTimeout(() => el.remove(), 5000);
}

// The result HUD's focus and compact density controls. Both live in the
// HUD header, outside #result, so a swapped answer keeps the reader's
// chosen mode. Escape leaves focus and returns to the Focus button.
function setResultFocus(hud, on, returnFocus) {
  if (!hud) return;
  hud.classList.toggle('is-focused', on);
  const button = hud.querySelector('[data-result-focus]');
  if (button) {
    button.setAttribute('aria-pressed', on ? 'true' : 'false');
    button.textContent = on ? 'Exit focus' : 'Focus';
    button.setAttribute('aria-label', on ? 'Exit result focus' : 'Focus result');
  }
  document.body.classList.toggle('result-focus-open', Boolean(document.querySelector('.result-hud.is-focused')));
  if (!on && returnFocus && button) button.focus();
}
document.addEventListener('click', (e) => {
  const focusButton = e.target.closest('[data-result-focus]');
  if (focusButton) {
    const hud = focusButton.closest('.result-hud');
    if (hud) setResultFocus(hud, !hud.classList.contains('is-focused'));
    return;
  }
  const densityButton = e.target.closest('[data-result-density]');
  if (densityButton) {
    const hud = densityButton.closest('.result-hud');
    if (!hud) return;
    const compact = !hud.classList.contains('is-compact');
    hud.classList.toggle('is-compact', compact);
    densityButton.setAttribute('aria-pressed', compact ? 'true' : 'false');
  }
});
document.addEventListener('keydown', (e) => {
  if (e.key !== 'Escape') return;
  const focused = document.querySelector('.result-hud.is-focused');
  if (!focused) return;
  e.preventDefault();
  setResultFocus(focused, false, true);
});

// Cmd/Ctrl+Enter runs the expression being typed.
document.addEventListener('keydown', (e) => {
  if ((e.metaKey || e.ctrlKey) && e.key === 'Enter' && e.target.matches('textarea[name=expr]')) {
    e.preventDefault();
    e.target.form.requestSubmit();
  }
});

// A history entry or an example: put it in the input and run it. The
// console's input is #expr; the Guide edits #guide-expr and a puzzle
// answers in #answer, and a suggestion should land wherever the reader is.
document.addEventListener('click', (e) => {
  const item = e.target.closest('[data-expr]');
  if (!item) return;
  const input = document.querySelector('#expr') || document.querySelector('#guide-expr') || document.querySelector('#answer');
  if (!input) return;
  input.value = item.dataset.expr;
  input.rows = Math.max(3, item.dataset.expr.split('\n').length);
  input.focus();
  if (item.dataset.run !== 'no') input.form.requestSubmit();
});

// ---- Console examples: one subject and one example at a time --------------
function exampleCatalogue() {
  const node = document.getElementById('examples-data');
  if (!node) return null;
  try {
    return JSON.parse(node.textContent);
  } catch (err) {
    return null;
  }
}
function showExample(box, group, index) {
  const catalogue = exampleCatalogue();
  if (!catalogue || !catalogue[group]) return;
  const [name, entries] = catalogue[group];
  if (!entries.length) return;
  const at = Math.max(0, Math.min(entries.length - 1, index));
  const [label, src] = entries[at];
  box.dataset.exampleGroup = String(group);
  box.dataset.exampleIndex = String(at);
  box.querySelectorAll('[data-example-group-pick]').forEach((chip) => {
    chip.setAttribute('aria-pressed', Number(chip.dataset.exampleGroupPick) === group ? 'true' : 'false');
  });
  const run = box.querySelector('#example-run');
  if (run) {
    run.dataset.expr = src;
    run.title = src;
    run.setAttribute('aria-label', 'Run example: ' + label);
    const labelNode = run.querySelector('.example-label');
    const codeNode = run.querySelector('.example-code');
    if (labelNode) labelNode.textContent = label;
    if (codeNode) codeNode.textContent = src;
  }
  const count = box.querySelector('[data-example-count]');
  if (count) count.textContent = (at + 1) + ' / ' + entries.length;
  const groupLabel = box.querySelector('[data-example-group-label]');
  if (groupLabel) groupLabel.textContent = name;
  box.querySelectorAll('[data-example-step]').forEach((button) => {
    const step = Number(button.dataset.exampleStep);
    button.disabled = step < 0 ? at === 0 : at >= entries.length - 1;
  });
}
document.addEventListener('click', (e) => {
  const pick = e.target.closest('[data-example-group-pick]');
  if (pick) {
    const box = pick.closest('#examples');
    if (box) showExample(box, Number(pick.dataset.exampleGroupPick), 0);
    return;
  }
  const step = e.target.closest('[data-example-step]');
  if (!step) return;
  const box = step.closest('#examples');
  if (!box) return;
  showExample(box, Number(box.dataset.exampleGroup || 0), Number(box.dataset.exampleIndex || 0) + Number(step.dataset.exampleStep || 0));
});

// The word panel beside the console: typing in its filter hides the words
// that do not match, by name, kind, meaning or example.
document.addEventListener('input', (e) => {
  if (!e.target.matches('.word-filter')) return;
  const q = e.target.value.trim().toLowerCase();
  document.querySelectorAll('.word-row').forEach((row) => {
    row.style.display = q === '' || (row.dataset.words || '').includes(q) ? '' : 'none';
  });
});

// Share and keep a line: copy a link that reopens the console with the text
// in the input, or download the text as a script file (one statement a
// line, which is the script format already).
document.addEventListener('click', async (e) => {
  const share = e.target.closest('[data-share]');
  if (share) {
    e.preventDefault();
    const input = document.querySelector('#expr');
    const url = '/console?expr=' + encodeURIComponent(input ? input.value : '');
    const ok = await copyText(url);
    showNote(ok ? 'Link copied. It opens the console with this line.' : 'Could not copy; the link is ' + url);
    return;
  }
  const dl = e.target.closest('[data-download]');
  if (!dl) return;
  const input = document.querySelector('#expr');
  if (!input || input.value.trim() === '') {
    showNote('Nothing to save yet.');
    return;
  }
  const blob = new Blob([input.value], { type: 'text/plain' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'goodward-script.txt';
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
});

async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch (err) {
    // The console is plain http, where there is no clipboard permission to
    // ask for; select-and-copy instead.
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    let ok = false;
    try {
      ok = document.execCommand('copy');
    } catch (e2) {
      ok = false;
    }
    ta.remove();
    return ok;
  }
}

// A quiet note, for good news; the error toast keeps its own colours.
function showNote(text) {
  const el = document.createElement('div');
  el.className = 'toast bg-white text-gray-700 border rounded px-4 py-2 text-sm shadow';
  el.textContent = text;
  document.body.appendChild(el);
  setTimeout(() => el.remove(), 4000);
}

// ---- Explore: the worksheet and the experiments ----------------------------

// The worksheet's cells are kept in the session's sheet on the server: a
// reload resumes their text and order. Each cell still posts its own text
// to the sheet's one shared session; the console sees none of it.
function sheetCells() {
  return [...document.querySelectorAll('#sheet .cell textarea')].map((ta) => ta.value);
}

async function saveSheet() {
  const sheet = document.getElementById('sheet');
  if (!sheet || !sheet.dataset.sheet) return;
  const params = new URLSearchParams({ sheet: sheet.dataset.sheet, cells: JSON.stringify(sheetCells()) });
  try {
    await fetch('/explore/sheet', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
  } catch (err) { /* the previous saved sheet stays until the server answers */ }
}

function saveSheetSoon() {
  clearTimeout(window._sheetSaveTimer);
  window._sheetSaveTimer = setTimeout(saveSheet, 300);
}

document.addEventListener('input', (e) => {
  if (e.target.matches('#sheet .cell textarea')) saveSheetSoon();
});

// Attach the whole sheet's cells to a run so a successful cell saves the
// sheet as it stands; a failed cell saves nothing. The listener itself is
// registered on DOMContentLoaded, above, because this script loads in the
// head before document.body exists.

document.addEventListener('click', (e) => {
  if (e.target.closest('#add-cell')) {
    const sheet = document.getElementById('sheet');
    const tmpl = document.getElementById('cell-template');
    if (!sheet || !tmpl) return;
    const n = (+sheet.dataset.cellCount || 0) + 1;
    sheet.dataset.cellCount = n;
    const node = tmpl.innerHTML.replaceAll('@@CELL@@', 'c' + n);
    sheet.insertAdjacentHTML('beforeend', node);
    const added = sheet.lastElementChild;
    const ta = added && added.querySelector('textarea');
    if (ta) ta.focus();
    saveSheetSoon();
    return;
  }
  const remove = e.target.closest('.cell-remove');
  if (remove) {
    remove.closest('.cell').remove();
    saveSheetSoon();
    return;
  }
  const save = e.target.closest('[data-save-sheet]');
  if (!save) return;
  const lines = sheetCells();
  const text = lines.join('\n').replace(/\n+$/, '\n');
  const blob = new Blob([text], { type: 'text/plain' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'goodward-worksheet.txt';
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
});

// A card's default result arrives from its own /explore/experiment/<id>
// request. A knob move takes over the card: the pending default is aborted
// and any late default swap is dropped. A default that fails while the card
// is still waiting is retried quietly a few times before the error toast.
function retryExperimentDefault(e) {
  const detail = e.detail || {};
  const source = detail.elt || detail.target || e.target;
  const panel = source && source.closest ? source.closest('.experiment-result') : null;
  if (!panel) return false;
  const card = panel.closest('.experiment');
  if (!card || card._knobMoved) return true;
  if (!panel.querySelector('.experiment-waiting')) return true;
  const url = panel.getAttribute('hx-get');
  const tries = +(panel.dataset.loadTries || 0);
  if (!url || tries >= 3) return false;
  panel.dataset.loadTries = String(tries + 1);
  clearTimeout(panel._loadTimer);
  panel._loadTimer = setTimeout(() => {
    if (card._knobMoved || !panel.querySelector('.experiment-waiting')) return;
    if (window.htmx) window.htmx.ajax('GET', url, { target: panel, swap: 'innerHTML' });
  }, 250 * (tries + 1));
  return true;
}

// An experiment's knob: the constant made into a variable. Moving one
// rewrites the line from the card's template and answers as it moves, on a
// short clock, in a fresh session that keeps nothing. A drag streams moves:
// answer at once, then at most every 100 ms, with a trailing run so the
// last position always gets its answer.
document.addEventListener('input', (e) => {
  const knob = e.target.closest('input[data-knob]');
  if (!knob) return;
  const card = knob.closest('.experiment');
  if (!card) return;
  card._knobMoved = true;
  const panel = card.querySelector('.experiment-result');
  if (panel && panel.querySelector('.experiment-waiting') && window.htmx && window.htmx.trigger) {
    window.htmx.trigger(panel, 'htmx:abort');
  }
  const shown = card.querySelector('.knob-value[data-knob="' + knob.dataset.knob + '"]');
  const step = knob.step || '1';
  const decimals = (String(step).split('.')[1] || '').length;
  const text = Number(knob.value).toFixed(decimals);
  if (shown) shown.textContent = text;
  const now = Date.now();
  clearTimeout(card._knobTimer);
  if (now - (card._lastRun || 0) > 100) {
    card._lastRun = now;
    runExperiment(card);
  } else {
    card._knobTimer = setTimeout(() => { card._lastRun = Date.now(); runExperiment(card); }, 120);
  }
});

// The line of an experiment as its knobs stand, and the run of it.
function knobLine(card) {
  const knobs = {};
  card.querySelectorAll('input[data-knob]').forEach((k) => {
    const step = k.step || '1';
    const decimals = (String(step).split('.')[1] || '').length;
    knobs[k.dataset.knob] = Number(k.value).toFixed(decimals);
  });
  return card.dataset.template.replace(/\{\{(\w+)\}\}/g, (m, name) => (name in knobs ? knobs[name] : m));
}

async function runExperiment(card) {
  const expr = knobLine(card);
  const shown = card.querySelector('.experiment-line'); // the line, kept legible beside the knobs
  if (shown) shown.textContent = expr;
  const scope = card.dataset.exp || '';
  card._runSeq = (card._runSeq || 0) + 1;
  const seq = card._runSeq;
  const params = new URLSearchParams({ expr, scope });
  try {
    const resp = await fetch('/explore/run', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
    const text = await resp.text();
    if (seq !== card._runSeq) return; // a newer move has already spoken
    const panel = card.querySelector('.cell-result');
    if (!panel) return;
    swapResult(panel, text);
  } catch (err) { /* the last answer stays until the server answers again */ }
}

// Swap a result fragment into a panel. When the panel already holds the
// same chart, its element is kept alive — a canvas cannot survive an
// innerHTML swap — and the new spec is drawn onto it with animation, so a
// knob drag glides between answers instead of blinking. Everything else in
// the fragment (the value, the time, the steps) is replaced as usual.
function swapResult(panel, text) {
  const frag = document.createElement('div');
  frag.innerHTML = text;
  const newBox = frag.querySelector('.chart-box');
  const oldBox = panel.querySelector('.chart-box');
  if (newBox && oldBox && newBox.id && newBox.id === oldBox.id) {
    const dataScript = frag.querySelector('script[id^="chart-data-"]');
    if (dataScript) {
      const spec = JSON.parse(dataScript.textContent);
      newBox.replaceWith(oldBox); // the living chart moves into the fragment
      // drop the fresh draw script: the living chart is drawn by hand below
      frag.querySelectorAll('script:not([type="application/json"])').forEach((s) => s.remove());
      while (panel.firstChild) panel.removeChild(panel.firstChild);
      Array.from(frag.childNodes).forEach((n) => panel.appendChild(n));
      drawSpec(oldBox.id, spec, true);
      return;
    }
  }
  panel.innerHTML = text;
  activateScripts(panel);
}

// The scrub chips: a number a hand can drag, and now a number a keyboard
// can move too. Arrow keys step it by what its decimals say, with Shift for
// the fine step, the same rule the drag follows. The first keypress pins
// the line the rewrites start from, so every step replaces the same spot;
// leaving the chip forgets the pin.
document.addEventListener('keydown', (e) => {
  const chip = e.target.closest('.scrub');
  if (!chip || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight')) return;
  const input = document.querySelector('#expr');
  if (!input) return;
  e.preventDefault();
  if (chip.dataset.orig === undefined) {
    chip.dataset.orig = input.value;
    chip.dataset.origTok = chip.dataset.tok;
    chip.dataset.val = chip.dataset.tok;
  }
  const frac = chip.dataset.origTok.includes('.') ? chip.dataset.origTok.split('.')[1].length : 0;
  const step = Math.pow(10, -frac) * (e.shiftKey ? 0.1 : 1);
  const dir = e.key === 'ArrowRight' ? 1 : -1;
  const next = Math.round((parseFloat(chip.dataset.val) + dir * step) / step) * step;
  const text = fmtNumber(next, frac);
  const shown = chip.querySelector('.scrub-value');
  if (shown) shown.textContent = text;
  chip.dataset.val = text;
  input.value = replaceNth(chip.dataset.orig, chip.dataset.origTok, +chip.dataset.nth, text);
  clearTimeout(previewTimer);
  previewTimer = setTimeout(sendPreview, 350);
});
document.addEventListener('focusout', (e) => {
  if (e.target.matches && e.target.matches('.scrub')) {
    delete e.target.dataset.orig;
    delete e.target.dataset.origTok;
    delete e.target.dataset.val;
  }
});

// Draw the chart described by a JSON blob into an element. Called by the
// inline script of each result fragment, so it runs again on every swap.
// Wait for ECharts and for the box to have a real size before drawing; a
// chart element swapped in while its panel is still settling would otherwise
// initialize at zero width and stay blank until the next swap.
function renderChart(elId, dataId) {
  const timers = window._chartRenderTimers || (window._chartRenderTimers = {});
  clearTimeout(timers[elId]);
  const attempt = (tries) => {
    const el = document.getElementById(elId);
    const node = document.getElementById(dataId);
    if (!el || !node) return;
    if (!window.echarts || el.clientWidth === 0 || el.clientHeight === 0) {
      if (tries < 100) {
        if (window.requestAnimationFrame) requestAnimationFrame(() => attempt(tries + 1));
        else setTimeout(() => attempt(tries + 1), 50);
      }
      return;
    }
    drawSpec(elId, JSON.parse(node.textContent), false);
  };
  timers[elId] = setTimeout(() => attempt(0), 60);
}

function drawChart(elId, dataId) {
  const el = document.getElementById(elId);
  const node = document.getElementById(dataId);
  if (!el || !node || !window.echarts) return;
  drawSpec(elId, JSON.parse(node.textContent), false);
}

// Draw, or redraw, a chart from its spec. animate lets a scrub or a played
// step glide between values; a first draw stays still. A hand that asks for
// less motion gets none, whatever called. The turtle is its own exception:
// its option stays still and its path reveals itself step by step.
function drawSpec(elId, spec, animate) {
  const el = document.getElementById(elId);
  if (!el) return;
  el._chartSpec = spec;
  if (!window.echarts) {
    // A slow local script can arrive after the first result; keep the spec
    // and try again instead of losing the chart for good.
    if (!el._chartRetry) {
      el._chartRetry = setTimeout(() => {
        el._chartRetry = null;
        if (el._chartSpec) drawSpec(elId, el._chartSpec, false);
      }, 120);
    }
    return;
  }
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) animate = false;
  const existing = echarts.getInstanceByDom(el);
  // Redraw on the living instance, resizing and clearing its options rather
  // than disposing it: dispose tears the canvas out and leaves the old
  // instance object in hand, so a second non-animated draw would blank the
  // chart.
  if (existing && !animate) {
    existing.resize();
    existing.clear();
  }
  const chart = existing || echarts.init(el);
  if (!el.dataset.chartInit) {
    window.addEventListener('resize', () => {
      clearTimeout(el._resizeTimer);
      el._resizeTimer = setTimeout(() => {
        if (el._chartSpec) drawSpec(elId, el._chartSpec, false);
      }, 120);
    });
    el.dataset.chartInit = '1';
  }
  const orange = '#c2410c';
  const quiet = { show: false };
  const axisText = { color: '#6b7280' };
  const axisLine = { lineStyle: { color: '#d1d5db' } };
  const axisSplit = { lineStyle: { color: '#eef1f4' } };
  const boxW = el.clientWidth || 600;
  const boxH = el.clientHeight || 300;
  const finite = (v) => typeof v === 'number' && Number.isFinite(v);
  const number = (v) => (finite(v) ? +v.toFixed(4) : v);
  const extent = (vals) => {
    let lo = Infinity, hi = -Infinity;
    vals.forEach((v) => { if (finite(v)) { lo = Math.min(lo, v); hi = Math.max(hi, v); } });
    if (!Number.isFinite(lo)) return [0, 1];
    if (lo === hi) return [lo - 0.5, hi + 0.5];
    return [lo, hi];
  };
  // A square plot area for a matrix: each cell gets the same width and height,
  // centred in the box, so a Mandelbrot grid is not stretched into a rectangle.
  const squareGrid = (cols, rows, m) => {
    const availW = Math.max(60, boxW - m.l - m.r);
    const availH = Math.max(60, boxH - m.t - m.b);
    const cell = Math.min(availW / cols, availH / rows);
    const w = cell * cols, h = cell * rows;
    return { left: m.l + (availW - w) / 2, top: m.t + (availH - h) / 2, width: w, height: h, containLabel: false };
  };
  // A coordinate path keeps one unit on both axes: x and y get the same
  // pixels per unit, fitted inside the box with a little breathing room.
  const equalGrid = (xlo, xhi, ylo, yhi, m) => {
    const px = (xhi - xlo) * 0.06 || 0.5;
    const py = (yhi - ylo) * 0.06 || 0.5;
    const x0 = xlo - px, x1 = xhi + px, y0 = ylo - py, y1 = yhi + py;
    const availW = Math.max(60, boxW - m.l - m.r);
    const availH = Math.max(60, boxH - m.t - m.b);
    const scale = Math.min(availW / (x1 - x0), availH / (y1 - y0));
    const w = (x1 - x0) * scale, h = (y1 - y0) * scale;
    return {
      x0, x1, y0, y1,
      grid: { left: m.l + (availW - w) / 2, top: m.t + (availH - h) / 2, width: w, height: h, containLabel: false },
    };
  };
  if (spec.kind === 'heat') {
    // A grid of numbers as shaded cells, row 0 at the top matching the
    // language's zero-based indexing; each cell is square, and the colour
    // legend states the numeric range the shading covers.
    const rows = spec.rows || [];
    if (!rows.length || !rows[0].length) return;
    const cols = rows[0].length, cells = [];
    let lo = Infinity, hi = -Infinity;
    rows.forEach((r, i) => r.forEach((v, j) => { if (finite(v)) { cells.push([j, i, v]); lo = Math.min(lo, v); hi = Math.max(hi, v); } }));
    if (!Number.isFinite(lo)) { lo = 0; hi = 1; }
    const small = rows.length <= 9 && cols <= 9;
    const legendMax = hi === lo ? lo + 1 : hi;
    const xl = Array.isArray(spec.labels) && spec.labels.length === cols ? spec.labels : null;
    const yl = Array.isArray(spec.yLabels) && spec.yLabels.length === rows.length ? spec.yLabels : null;
    const xdata = Array.from({ length: cols }, (_, j) => (xl ? xl[j] : j));
    const ydata = rows.map((_, i) => (yl ? yl[i] : i));
    const where = (p) => (xl || yl)
      ? (xl ? 'x ' + xl[p.value[0]] : 'column ' + p.value[0]) + ', ' + (yl ? 'y ' + yl[p.value[1]] : 'row ' + p.value[1])
      : 'row ' + p.value[1] + ', column ' + p.value[0];
    chart.setOption({
      animation: animate, animationDuration: 200,
      grid: squareGrid(cols, rows.length, { l: 64, r: 18, t: 44, b: 34 }),
      tooltip: { formatter: (p) => where(p) + ': ' + (+p.value[2].toFixed(4)) },
      xAxis: { type: 'category', position: 'top', data: xdata, name: spec.xName || '', nameLocation: 'middle', nameGap: 30, nameTextStyle: axisText, axisTick: quiet, axisLine: quiet, splitArea: quiet, axisLabel: { ...axisText, hideOverlap: true } },
      yAxis: { type: 'category', inverse: true, data: ydata, name: spec.yName || '', nameLocation: 'middle', nameGap: 44, nameRotate: 90, nameTextStyle: axisText, axisTick: quiet, axisLine: quiet, splitArea: quiet, axisLabel: { ...axisText, hideOverlap: true } },
      visualMap: { show: true, min: lo, max: legendMax, calculable: false, orient: 'horizontal', left: 'center', bottom: 0, itemWidth: 100, itemHeight: 8, text: [String(number(legendMax)), String(number(lo))], textStyle: { color: '#6b7280', fontSize: 10 }, inRange: { color: ['#fdf0e7', '#f4a26b', orange] } },
      series: [{ type: 'heatmap', data: cells, label: { show: small, color: '#1f2937', formatter: (p) => +p.value[2].toFixed(3) }, itemStyle: { borderColor: '#fff', borderWidth: 1 } }],
    });
  } else if (spec.kind === 'waves') {
    // Each list drawn as its own wave, one above the next, like the ways a string can vibrate.
    const n = spec.rows.length, each = 100 / n;
    chart.setOption({
      animation: animate, animationDuration: 200,
      grid: spec.rows.map((_, i) => ({ left: 36, right: 16, top: (i * each + 2) + '%', height: (each - 4) + '%' })),
      xAxis: spec.rows.map((r, i) => ({ gridIndex: i, type: 'category', data: r.map((_, k) => k), show: false, boundaryGap: false })),
      yAxis: spec.rows.map((_, i) => ({ gridIndex: i, type: 'value', scale: true, show: true, splitLine: quiet, axisLabel: quiet, axisTick: quiet, axisLine: quiet, name: String(i + 1), nameLocation: 'middle', nameRotate: 0, nameGap: 18, nameTextStyle: { color: '#6b7280' } })),
      series: spec.rows.map((r, i) => ({ type: 'line', xAxisIndex: i, yAxisIndex: i, data: r, showSymbol: false, lineStyle: { color: orange, width: 1.5 }, markLine: { silent: true, symbol: 'none', label: quiet, lineStyle: { color: '#d1d5db', type: 'solid', width: 1 }, data: [{ yAxis: 0 }] } })),
    });
  } else if (spec.kind === 'circle') {
    // Numbers from 0 to 1 placed round a circle, 0 at the top, going clockwise: one turn is one octave.
    const pts = spec.values.map((v, i) => ({ value: [1, ((v % 1) + 1) % 1], name: spec.labels[i] || '' }));
    chart.setOption({
      animation: animate, animationDuration: 200,
      polar: { radius: '68%' },
      tooltip: { formatter: (p) => (p.name ? p.name + ': ' : '') + (+p.value[1].toFixed(4)) + ' of a turn' },
      angleAxis: { type: 'value', min: 0, max: 1, startAngle: 90, clockwise: true, interval: 1 / 12, axisLabel: quiet, axisTick: { show: true, length: 4 }, axisLine: { lineStyle: { color: '#9ca3af' } }, splitLine: { lineStyle: { color: '#eef1f4' } } },
      radiusAxis: { min: 0, max: 1, show: false },
      series: [{ type: 'scatter', coordinateSystem: 'polar', data: pts, symbolSize: 14, itemStyle: { color: orange }, label: { show: true, formatter: (p) => p.name, position: 'top', distance: 8, color: '#374151' } }],
    });
  } else if (spec.kind === 'ruler') {
    // Numbers from 0 to 1 marked along one line: places along a string.
    chart.setOption({
      animation: animate, animationDuration: 200,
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
      series: [{
        type: 'line', data, showSymbol: false, lineStyle: { color: orange, width: 1.5 },
        markPoint: {
          silent: true, symbol: 'circle', symbolSize: 7,
          label: { show: true, formatter: '{b}', position: 'top', distance: 5, color: '#6b7280' },
          data: [{ name: 'start', coord: data[0], itemStyle: { color: '#6b7280' } }],
        },
      }],
    });
    // the path appears in the order the turtle walked it — unless a hand
    // has asked for less motion, in which case the whole path arrives at once
    if (data.length > 2 && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      const per = Math.ceil(data.length / Math.min(60, data.length));
      let shown = 2;
      const reveal = () => {
        shown = Math.min(data.length, shown + per);
        chart.setOption({ series: [{ data: data.slice(0, shown) }] });
        if (shown < data.length) setTimeout(reveal, 40);
      };
      setTimeout(reveal, 80);
    }
  } else if (spec.kind === 'path') {
    // A list of points, x against y: a finite walk through observed points,
    // not an infinite line. Both axes carry the same unit (so a square turn
    // looks square and a diagonal walk really is 45 degrees), the axes are
    // named, zero guides mark the origin when it is in view, and the first
    // and last points are marked so the direction is legible.
    const data = spec.values;
    const xs = data.map((p) => p[0]), ys = data.map((p) => p[1]);
    const [xlo, xhi] = extent(xs), [ylo, yhi] = extent(ys);
    const plot = equalGrid(xlo, xhi, ylo, yhi, { l: 60, r: 26, t: 34, b: 48 });
    const end = data[data.length - 1];
    const zero = [];
    if (plot.x0 <= 0 && 0 <= plot.x1) zero.push({ xAxis: 0 });
    if (plot.y0 <= 0 && 0 <= plot.y1) zero.push({ yAxis: 0 });
    chart.setOption({
      animation: animate, animationDuration: 200,
      grid: plot.grid,
      tooltip: { formatter: (p) => 'step ' + p.dataIndex + ' · x ' + number(p.value[0]) + ', y ' + number(p.value[1]) },
      xAxis: {
        type: 'value', min: plot.x0, max: plot.x1, name: spec.xName || 'x', nameLocation: 'middle', nameGap: 26, nameTextStyle: axisText,
        axisLabel: axisText, axisLine, axisTick: { show: true, lineStyle: { color: '#d1d5db' } }, splitLine: axisSplit,
      },
      yAxis: {
        type: 'value', min: plot.y0, max: plot.y1, name: spec.yName || 'y', nameLocation: 'end', nameGap: 10, nameTextStyle: axisText,
        axisLabel: axisText, axisLine, axisTick: { show: true, lineStyle: { color: '#d1d5db' } }, splitLine: axisSplit,
      },
      series: [{
        type: 'line', data, showSymbol: data.length <= 12, symbolSize: 6,
        lineStyle: { color: orange, width: 1.5 }, itemStyle: { color: orange },
        markLine: {
          silent: true, symbol: 'none', label: quiet,
          lineStyle: { color: '#9ca3af', type: 'dashed', width: 1 },
          data: zero,
        },
        markPoint: {
          silent: true, symbol: 'circle', symbolSize: 8,
          label: { show: true, formatter: '{b}', position: 'top', distance: 6, color: '#374151' },
          data: [
            { name: 'start', coord: data[0], itemStyle: { color: '#6b7280' } },
            { name: 'end', coord: end, itemStyle: { color: orange } },
          ],
        },
      }],
    });
  } else {
    const few = spec.values.length <= 12;
    const [lo, hi] = extent(spec.values);
    const crossesZero = spec.kind === 'line' && lo < 0 && hi > 0;
    chart.setOption({
      animation: animate, animationDuration: 200,
      grid: { left: 12, right: 20, top: 34, bottom: 44, containLabel: true },
      tooltip: { trigger: 'axis' },
      xAxis: {
        type: 'category', data: spec.labels,
        name: spec.xName || '', nameLocation: 'middle', nameGap: 28, nameTextStyle: axisText,
        axisTick: { show: false }, axisLine,
        axisLabel: { ...axisText, hideOverlap: true },
      },
      yAxis: {
        type: 'value', scale: spec.kind === 'line',
        name: spec.yName || '', nameLocation: 'end', nameGap: 10, nameTextStyle: axisText,
        splitLine: axisSplit, axisLine: quiet, axisTick: quiet,
        axisLabel: axisText,
      },
      series: [{
        name: spec.name, type: spec.kind, data: spec.values,
        itemStyle: { color: orange }, lineStyle: { color: orange, width: 1.5 },
        showSymbol: spec.kind === 'line' && few, symbolSize: 6, barMaxWidth: 48,
        label: { show: spec.kind === 'bar' && few, position: 'top', color: '#374151' },
        ...(crossesZero ? {
          markLine: {
            silent: true, symbol: 'none', label: quiet,
            lineStyle: { color: '#9ca3af', type: 'dashed', width: 1 },
            data: [{ yAxis: 0 }],
          },
        } : {}),
      }],
    });
  }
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
// Running the line takes over from any pending or in-flight preview: a
// preview answering after a run must not replace the run's result.
document.addEventListener('submit', (e) => {
  const form = e.target;
  if (!form || !form.querySelector || !form.querySelector('#expr, #guide-expr')) return;
  clearTimeout(previewTimer);
  previewSeq++;
}, true);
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
  const shown = scrub.chip.querySelector('.scrub-value');
  if (shown) shown.textContent = text;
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

// Steps that explain themselves: one step at a time, light its row, mark
// the matching subexpression in the source, and redraw the chart from that
// step's value when it has one. The console, a Guide frame, a worksheet
// cell and an experiment each have their own scope box.
function showStep(box, idx, steps) {
  const rows = box.querySelectorAll('.step-row');
  rows.forEach((r, n) => r.classList.toggle('step-current', n === idx));
  const step = steps[idx];
  const pre = box.querySelector('.steps-source');
  if (!pre || !step) return;
  const src = pre.textContent;
  if (!Array.isArray(step.span) || step.span.length !== 2) return;
  const a = Math.max(0, Math.min(src.length, step.span[0]));
  const b = Math.max(a, Math.min(src.length, step.span[1]));
  pre.textContent = '';
  pre.appendChild(document.createTextNode(src.slice(0, a)));
  if (b > a) {
    const mark = document.createElement('mark');
    mark.className = 'step-mark';
    mark.textContent = src.slice(a, b);
    pre.appendChild(mark);
  }
  pre.appendChild(document.createTextNode(src.slice(b)));
}

function stepContext(target) {
  const box = target.closest('[data-scope]');
  const node = box && box.querySelector('script.steps-data');
  if (!box || !node) return null;
  return { box, steps: JSON.parse(node.textContent) };
}

function stopPlaying(box) {
  box._stepSeq = (box._stepSeq || 0) + 1;
  clearTimeout(box._stepTimer);
}

// Clicking a step (or Enter/Space on it) stops any play and explains that
// step: its row, its rule, its source span and its value's chart.
function chooseStep(target) {
  const ctx = stepContext(target);
  if (!ctx) return;
  const idx = +target.dataset.step;
  if (!Number.isFinite(idx)) return;
  stopPlaying(ctx.box);
  showStep(ctx.box, idx, ctx.steps);
  const chartEl = ctx.box.querySelector('.chart-box');
  if (ctx.steps[idx] && ctx.steps[idx].chart && chartEl) drawSpec(chartEl.id, ctx.steps[idx].chart, true);
}

document.addEventListener('click', (e) => {
  const row = e.target.closest('.step-row');
  if (row) {
    chooseStep(row);
    return;
  }
  if (!e.target.closest('.play-steps')) return;
  const ctx = stepContext(e.target);
  if (!ctx) return;
  stopPlaying(ctx.box);
  const token = ctx.box._stepSeq;
  const chartEl = ctx.box.querySelector('.chart-box');
  let i = 0;
  const tick = () => {
    if (ctx.box._stepSeq !== token || i >= ctx.steps.length) return;
    showStep(ctx.box, i, ctx.steps);
    if (ctx.steps[i].chart && chartEl) drawSpec(chartEl.id, ctx.steps[i].chart, true);
    i++;
    ctx.box._stepTimer = setTimeout(tick, 400);
  };
  tick();
});

document.addEventListener('keydown', (e) => {
  if ((e.key !== 'Enter' && e.key !== ' ') || !e.target.matches('.step-row')) return;
  e.preventDefault();
  chooseStep(e.target);
});
