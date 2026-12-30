// Page behaviour for the Goodward console. No build step: this file is served
// as it is. Charts follow the lite design system's ECharts rules.

// View Transitions give view navigation a short crossfade; result swaps opt
// out in the beforeTransition listener below so living charts stay crisp.
if (window.htmx && window.htmx.config) window.htmx.config.globalViewTransitions = true;

document.addEventListener('alpine:init', () => {
  Alpine.store('nav', { activePath: window.location.pathname });
});
document.addEventListener('DOMContentLoaded', () => {
  syncNav();
  initControls(document);
  renderMath(document);
  document.body.addEventListener('htmx:beforeTransition', (e) => {
    const target = e.detail && e.detail.target;
    const declared = e.target && e.target.getAttribute ? e.target.getAttribute('hx-target') : null;
    const id = target === '#view' || declared === '#view' || (target && target.id === 'view');
    if (prefersReducedMotion() || !id) e.preventDefault();
  });
  document.body.addEventListener('htmx:afterSettle', () => {
    syncNav();
    initControls(document);
    syncFocusState();
    renderMath(document);
  });
  document.body.addEventListener('htmx:historyRestore', () => {
    syncNav();
    initControls(document);
    syncFocusState();
    renderMath(document);
  });
  document.body.addEventListener('htmx:beforeRequest', (e) => {
    const detail = e.detail || {};
    const elt = detail.elt || e.target;
    const target = detail.target;
    const declared = elt && elt.getAttribute ? elt.getAttribute('hx-target') : null;
    if (target === '#view' || declared === '#view' || (target && target.id === 'view')) cancelPreview();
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
    if (panel && panel.classList && panel.classList.contains('experiment-result')) {
      const card = panel.closest('.experiment');
      if (card && card._knobMoved) {
        e.detail.shouldSwap = false;
        e.detail.isError = false;
      }
    }
    if (isResultTarget(panel)) panel._gwSwapState = captureResultState(panel);
  });
  document.body.addEventListener('htmx:afterSwap', (e) => {
    const panel = e.detail && e.detail.target;
    if (panel && panel.classList && panel.classList.contains('textbook-result')) {
      panel.querySelectorAll('details.explainer').forEach((d) => { d.open = true; });
    }
    if (!panel || !panel._gwSwapState) {
      if (panel) renderMath(panel);
      return;
    }
    restoreResultState(panel, panel._gwSwapState, true);
    delete panel._gwSwapState;
    initControls(panel);
    renderMath(panel);
  });
  document.body.addEventListener('htmx:configRequest', (e) => {
    if (e.detail && e.detail.path === '/explore/cell') {
      e.detail.parameters.cells = JSON.stringify(sheetCells());
    }
  });
});
function renderMath(root) {
  if (!window.MathJax || typeof MathJax.typesetPromise !== 'function') return;
  const run = () => {
    const targets = root && root.nodeType === 1 ? [root] : null;
    const job = targets ? MathJax.typesetPromise(targets) : MathJax.typesetPromise();
    if (job && typeof job.catch === 'function') job.catch(() => {});
  };
  if (MathJax.startup && MathJax.startup.promise) MathJax.startup.promise.then(run);
  else run();
}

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
window.addEventListener('popstate', () => {
  syncNav();
  cancelPreview();
});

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
function applyFocusInert(on) {
  document.querySelectorAll('body > header, body > footer, .skip-link, #view > :not(.console-grid), #view .side-dock').forEach((el) => {
    if (on) el.setAttribute('inert', '');
    else el.removeAttribute('inert');
  });
}

function syncFocusState() {
  const focused = document.querySelector('.result-hud.is-focused');
  document.body.classList.toggle('result-focus-open', Boolean(focused));
  applyFocusInert(Boolean(focused));
}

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
  applyFocusInert(on);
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
  const focusedHud = document.querySelector('.result-hud.is-focused');
  if (focusedHud && e.key === 'Tab') {
    const focusable = [...focusedHud.querySelectorAll('a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])')]
      .filter((el) => el.getClientRects().length > 0);
    if (focusable.length === 0) { e.preventDefault(); return; }
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    const inside = document.activeElement && focusedHud.contains(document.activeElement);
    if (e.shiftKey && (document.activeElement === first || !inside)) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && (document.activeElement === last || !inside)) {
      e.preventDefault();
      first.focus();
    }
    return;
  }
  if (e.key !== 'Escape') return;
  if (!focusedHud) return;
  if (scrubDrag || document.querySelector('.scrub-widget.is-open')) return;
  e.preventDefault();
  setResultFocus(focusedHud, false, true);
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

// ---- Console examples: every subject visible, every line in the list -------
function exampleCatalogue() {
  const node = document.getElementById('examples-data');
  if (!node) return null;
  try {
    return JSON.parse(node.textContent);
  } catch (err) {
    return null;
  }
}
function showExampleGroup(box, group) {
  const catalogue = exampleCatalogue();
  if (!catalogue || !catalogue[group]) return;
  const [name, entries] = catalogue[group];
  box.dataset.exampleGroup = String(group);
  box.querySelectorAll('[data-example-group-pick]').forEach((chip) => {
    chip.setAttribute('aria-pressed', Number(chip.dataset.exampleGroupPick) === group ? 'true' : 'false');
  });
  const list = box.querySelector('[data-example-list]');
  if (list) {
    list.setAttribute('aria-label', name + ' examples');
    list.textContent = '';
    entries.forEach(([label, src]) => {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'example-item';
      button.dataset.expr = src;
      button.title = src;
      button.setAttribute('aria-label', 'Run example: ' + label);
      const labelNode = document.createElement('span');
      labelNode.className = 'example-label text-sm font-medium text-gray-800';
      labelNode.textContent = label;
      const codeNode = document.createElement('span');
      codeNode.className = 'example-code mono text-xs';
      codeNode.textContent = src;
      button.append(labelNode, codeNode);
      list.appendChild(button);
    });
  }
  const count = box.querySelector('[data-example-count]');
  if (count) count.textContent = entries.length + (entries.length === 1 ? ' example' : ' examples');
}
document.addEventListener('click', (e) => {
  const pick = e.target.closest('[data-example-group-pick]');
  if (!pick) return;
  const box = pick.closest('#examples');
  if (box) showExampleGroup(box, Number(pick.dataset.exampleGroupPick));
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
    const resp = await fetch('/explore/sheet', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
    if (!resp.ok) throw new Error('sheet save failed');
    window._sheetSaveFailed = false;
  } catch (err) {
    if (!window._sheetSaveFailed) {
      window._sheetSaveFailed = true;
      showNote('Could not save the worksheet; the edits are still on screen.');
    }
  }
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
    if (added && window.htmx && window.htmx.process) window.htmx.process(added);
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

// ---- Shared motion, result swapping and numeric controls -------------------

function prefersReducedMotion() {
  return Boolean(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
}

function isResultTarget(el) {
  if (!el || !el.matches) return false;
  if (el.id === 'view') return false;
  return el.matches('#result, #guide-result, #puzzle-result, #practice-result, .experiment-result, .cell-result, [id^="companion-result-"]')
    || Boolean(el.querySelector('[data-gw-result], .chart-box, .scrub-row'));
}

function syncRangeFill(input) {
  if (!input || input.type !== 'range') return;
  const min = Number(input.min || 0);
  const max = Number(input.max || 100);
  const value = Number(input.value);
  const pct = max > min ? ((value - min) / (max - min)) * 100 : 0;
  input.style.setProperty('--gw-fill', Math.max(0, Math.min(100, pct)) + '%');
}

// Every control created by a server swap gets the same initialisation:
// range fills, scrub-widget state and preset pressed states.
function initControls(root) {
  if (!root || !root.querySelectorAll) return;
  root.querySelectorAll('.gw-range').forEach(syncRangeFill);
  root.querySelectorAll('[data-scrub-widget]').forEach(initScrubWidget);
  root.querySelectorAll('input[data-knob]').forEach(syncKnobPresets);
  root.querySelectorAll('.scrub-widget.is-open .scrub-panel').forEach((p) => { p.hidden = false; });
}

function captureNumbers(panel) {
  const numbers = new Map();
  panel.querySelectorAll('[data-gw-num][data-gw-key]').forEach((el) => {
    numbers.set(el.dataset.gwKey, { num: Number(el.dataset.gwNum), text: el.textContent });
  });
  return numbers;
}

function captureResultState(panel) {
  const row = panel.querySelector('.scrub-row');
  const focused = document.activeElement;
  const inRow = Boolean(row && focused && row.contains(focused));
  let keepRow = null;
  if (row) {
    const dragging = scrubDrag && row.contains(scrubDrag.chip);
    if (dragging || inRow) keepRow = row;
  }
  return {
    chart: panel.querySelector('.chart-box'),
    numbers: captureNumbers(panel),
    scrubRow: keepRow,
    focus: inRow ? focused : null,
  };
}

function chartDataSource(container, chartId) {
  if (!container || !chartId) return null;
  const dataId = chartId.replace(/^chart/, 'chart-data');
  const scripts = Array.from(container.querySelectorAll('script[type="application/json"]'));
  return scripts.find((s) => s.id === dataId) || null;
}

function chartSpecFor(container, chartId) {
  const node = chartDataSource(container, chartId);
  if (!node) return null;
  try { return JSON.parse(node.textContent); } catch (err) { return null; }
}

function removeChartScripts(container) {
  container.querySelectorAll('script:not([type="application/json"])').forEach((s) => s.remove());
}

function clearChartTimer(chartId) {
  const timers = window._chartRenderTimers || (window._chartRenderTimers = {});
  clearTimeout(timers[chartId]);
}

function replaceLivingChart(oldBox, newBox) {
  if (newBox.style.height) oldBox.style.height = newBox.style.height;
  const aria = newBox.getAttribute('aria-label');
  if (aria) oldBox.setAttribute('aria-label', aria);
  newBox.replaceWith(oldBox);
  clearChartTimer(oldBox.id);
}

function addCommas(text) {
  const neg = text.startsWith('-') ? '-' : '';
  const body = neg ? text.slice(1) : text;
  return neg + body.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
}

function tweenNumber(el, from, to, finalText, duration) {
  if (!el || prefersReducedMotion() || !Number.isFinite(from) || !Number.isFinite(to) || from === to) return;
  if (!/^-?[\d,]+(?:\.\d+)?$/.test(finalText)) return;
  if (document.hidden) return;
  if (el._gwRaf) cancelAnimationFrame(el._gwRaf);
  const decimals = (finalText.split('.')[1] || '').length;
  const commas = finalText.includes(',');
  const format = (v) => {
    let s = decimals > 0 ? v.toFixed(decimals) : String(Math.round(v));
    if (commas) s = addCommas(s);
    return s;
  };
  const started = performance.now();
  const tickFrame = (now) => {
    const t = Math.min(1, (now - started) / duration);
    const eased = 1 - Math.pow(1 - t, 3);
    el.textContent = format(from + (to - from) * eased);
    if (t < 1) el._gwRaf = requestAnimationFrame(tickFrame);
    else { el.textContent = finalText; el._gwRaf = null; }
  };
  el._gwRaf = requestAnimationFrame(tickFrame);
}

function animateNumericChanges(panel, oldNumbers, animate) {
  if (!animate || prefersReducedMotion() || !oldNumbers || oldNumbers.size === 0) return;
  let tweenBudget = 12;
  panel.querySelectorAll('[data-gw-num][data-gw-key]').forEach((el) => {
    const before = oldNumbers.get(el.dataset.gwKey);
    if (!before) return;
    const after = Number(el.dataset.gwNum);
    if (!Number.isFinite(before.num) || !Number.isFinite(after) || before.num === after) return;
    const finalText = el.textContent;
    el.style.setProperty('--gw-flash', after > before.num ? 'var(--accent-50)' : 'var(--muted-50)');
    const canTween = el.dataset.gwTween === 'true' && tweenBudget > 0;
    if (canTween) tweenBudget--;
    el.classList.add(canTween ? 'gw-num-flash' : 'gw-num-changed');
    if (canTween) tweenNumber(el, before.num, after, finalText, 170);
    clearTimeout(el._gwFlashTimer);
    el._gwFlashTimer = setTimeout(() => {
      el.classList.remove('gw-num-changed', 'gw-num-flash');
      el.style.removeProperty('--gw-flash');
    }, 560);
  });
}

function enterResult(panel, animate) {
  if (!animate || prefersReducedMotion()) return;
  panel.querySelectorAll('[data-gw-result]').forEach((el) => {
    el.classList.remove('gw-result-enter');
    void el.offsetWidth;
    el.classList.add('gw-result-enter');
    clearTimeout(el._gwEnterTimer);
    el._gwEnterTimer = setTimeout(() => el.classList.remove('gw-result-enter'), 260);
  });
}

function restoreResultState(panel, state, animate) {
  if (!state) return;
  const oldBox = state.chart;
  const newBox = panel.querySelector('.chart-box');
  if (oldBox && newBox && oldBox.id && oldBox.id === newBox.id) {
    const spec = chartSpecFor(panel, oldBox.id);
    replaceLivingChart(oldBox, newBox);
    removeChartScripts(panel);
    if (spec) drawSpec(oldBox.id, spec, animate !== false);
  }
  if (state.scrubRow) {
    const newRow = panel.querySelector('.scrub-row');
    if (newRow) newRow.replaceWith(state.scrubRow);
  }
  if (state.focus && state.focus.isConnected) {
    try { state.focus.focus({ preventScroll: true }); } catch (err) { /* focus was not restorable */ }
  }
  animateNumericChanges(panel, state.numbers, animate);
  enterResult(panel, animate);
}

// Swap a result fragment into a panel. A living chart with the same id is
// carried across (a canvas cannot survive innerHTML), an active scrub row
// keeps its pointer/focus, and changed numbers get a short tween or flash.
function swapResult(panel, text, animate) {
  if (!text || !text.trim()) return;
  const state = captureResultState(panel);
  const frag = document.createElement('template');
  frag.innerHTML = text;
  const content = frag.content;
  const oldBox = state.chart;
  const newBox = content.querySelector('.chart-box');
  let kept = false;
  let spec = null;
  if (oldBox && newBox && oldBox.id && oldBox.id === newBox.id) {
    spec = chartSpecFor(content, oldBox.id);
    if (spec) {
      replaceLivingChart(oldBox, newBox);
      removeChartScripts(content);
      kept = true;
    }
  }
  let keepRowLive = false;
  if (state.scrubRow) {
    const newRow = content.querySelector('.scrub-row');
    if (state.scrubRow.parentNode === panel && newRow) {
      newRow.remove();
      keepRowLive = true;
    } else if (newRow) {
      newRow.replaceWith(state.scrubRow);
    }
  }
  if (keepRowLive) {
    Array.from(panel.childNodes).forEach((n) => { if (n !== state.scrubRow) panel.removeChild(n); });
    panel.insertBefore(content, state.scrubRow);
  } else {
    while (panel.firstChild) panel.removeChild(panel.firstChild);
    panel.appendChild(content);
  }
  if (kept && spec) drawSpec(oldBox.id, spec, animate !== false);
  if (!kept) activateScripts(panel);
  animateNumericChanges(panel, state.numbers, animate);
  enterResult(panel, animate);
  initControls(panel);
  renderMath(panel);
}

// ---- Explore knobs: named controls, coalesced requests and animation ------

function knobDecimals(knob) {
  const step = String(knob.step || knob.getAttribute('step') || '1');
  const frac = step.includes('.') ? step.split('.')[1].length : 0;
  return Math.min(12, frac);
}

function knobText(knob) {
  return Number(knob.value).toFixed(knobDecimals(knob));
}

function syncKnobPresets(knob) {
  const card = knob.closest('.experiment');
  if (!card) return;
  card.querySelectorAll('[data-knob-preset="' + knob.dataset.knob + '"]').forEach((button) => {
    const same = Number(button.dataset.value) === Number(knob.value);
    button.setAttribute('aria-pressed', same ? 'true' : 'false');
  });
}

function setKnobReadout(card, knob, animate) {
  const shown = card.querySelector('.knob-value[data-knob="' + knob.dataset.knob + '"]');
  if (!shown) return;
  const text = knobText(knob);
  const from = parseFloat(shown.textContent);
  const to = Number(knob.value);
  shown.textContent = text;
  if (animate && Number.isFinite(from) && from !== to) {
    shown.classList.remove('gw-num-flash');
    void shown.offsetWidth;
    shown.classList.add('gw-num-flash');
    tweenNumber(shown, from, to, text, 150);
    clearTimeout(shown._gwFlashTimer);
    shown._gwFlashTimer = setTimeout(() => shown.classList.remove('gw-num-flash'), 560);
  }
}

function applyKnobChange(knob, animate) {
  const card = knob.closest('.experiment');
  if (!card) return;
  card._knobMoved = true;
  const panel = card.querySelector('.experiment-result');
  if (panel && panel.querySelector('.experiment-waiting') && window.htmx && window.htmx.trigger) {
    window.htmx.trigger(panel, 'htmx:abort');
  }
  setKnobReadout(card, knob, Boolean(animate));
  syncRangeFill(knob);
  syncKnobPresets(knob);
  scheduleKnobRun(card, Boolean(animate));
}

function scheduleKnobRun(card, immediate) {
  const now = Date.now();
  clearTimeout(card._knobTimer);
  if (immediate || now - (card._lastRun || 0) > 100) {
    card._lastRun = now;
    runExperiment(card);
  } else {
    card._knobTimer = setTimeout(() => { card._lastRun = Date.now(); runExperiment(card); }, 120);
  }
}

document.addEventListener('input', (e) => {
  const knob = e.target.closest('input[data-knob]');
  if (!knob) return;
  applyKnobChange(knob, false);
});

// Presets and reset change the value by name rather than by dragging.
function chooseKnobValue(target) {
  const widget = target.closest('.gw-knob');
  if (!widget) return;
  const knob = widget.querySelector('input[data-knob]');
  if (!knob) return;
  const value = target.hasAttribute('data-knob-reset') ? knob.dataset.default : target.dataset.value;
  if (value === undefined) return;
  knob.value = value;
  applyKnobChange(knob, true);
}

// The line of an experiment as its knobs stand, and the run of it.
function knobLine(card) {
  const knobs = {};
  card.querySelectorAll('input[data-knob]').forEach((k) => {
    knobs[k.dataset.knob] = knobText(k);
  });
  return card.dataset.template.replace(/\{\{(\w+)\}\}/g, (m, name) => (name in knobs ? knobs[name] : m));
}

function setExperimentBusy(card, on) {
  card.classList.toggle('is-busy', on);
  const status = card.querySelector('[data-gw-busy]');
  if (status) status.textContent = on ? 'updating…' : '';
  const panel = card.querySelector('.experiment-result');
  if (panel) panel.classList.toggle('is-updating', on);
}

async function runExperiment(card) {
  const expr = knobLine(card);
  const shown = card.querySelector('.experiment-line'); // the line, kept legible beside the knobs
  if (shown) shown.textContent = expr;
  card._pendingRun = { expr, scope: card.dataset.exp || '' };
  if (card._running) return;
  await pumpExperiment(card);
}

// One request in flight per card, latest value queued next: the session
// lock never has a pile of stale knob moves waiting behind it.
async function pumpExperiment(card) {
  if (!card.isConnected) { card._pendingRun = null; card._running = false; return; }
  const next = card._pendingRun;
  if (!next) return;
  card._pendingRun = null;
  card._running = true;
  const busyTimer = setTimeout(() => { if (card._running) setExperimentBusy(card, true); }, 160);
  const params = new URLSearchParams({ expr: next.expr, scope: next.scope });
  try {
    const resp = await fetch('/explore/run', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
    if (!resp.ok) {
      showToast('The server answered ' + resp.status + '.');
    } else {
      const text = await resp.text();
      if (text.trim() !== '') {
        const panel = card.querySelector('.cell-result');
        if (panel) swapResult(panel, text, true);
      }
    }
  } catch (err) {
    showToast('The server did not answer. Is it still running?');
  }
  clearTimeout(busyTimer);
  setExperimentBusy(card, false);
  card._running = false;
  if (!card.isConnected) { card._pendingRun = null; return; }
  if (card._pendingRun) pumpExperiment(card);
}

document.addEventListener('click', (e) => {
  const preset = e.target.closest('[data-knob-preset], [data-knob-reset]');
  if (!preset) return;
  chooseKnobValue(preset);
});

// The scrub controls: a number a hand can drag, a keyboard can step, or a
// touch can open into a native slider, number field, nudge buttons and a
// fine step. Rewrites use source spans so repeated literals stay distinct.
let scrubDrag = null;

function parseNumberLiteral(tok) {
  const m = String(tok).match(/^(-?)(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?$/);
  if (!m) return { value: parseFloat(tok) || 0, decimals: 0, step: 1, scientific: false };
  const frac = (m[3] || '').length;
  const exp = m[4] ? parseInt(m[4], 10) : 0;
  const scientific = /[eE]/.test(String(tok));
  if (scientific) {
    return {
      value: parseFloat(tok),
      decimals: Math.max(0, Math.min(100, frac)),
      step: Math.pow(10, exp - frac),
      scientific: true,
    };
  }
  const decimals = Math.max(0, Math.min(100, frac));
  return { value: parseFloat(tok), decimals, step: Math.pow(10, -decimals), scientific: false };
}

function initScrubWidget(widget) {
  if (!widget || widget._scrub) return widget && widget._scrub;
  const chip = widget.querySelector('.scrub');
  if (!chip) return null;
  const meta = parseNumberLiteral(chip.dataset.tok);
  widget._scrub = {
    chip,
    value: meta.value,
    decimals: meta.decimals,
    step: meta.step,
    scientific: meta.scientific,
    fine: false,
    defaultTok: chip.dataset.tok,
  };
  syncRangeFill(widget.querySelector('[data-scrub-range]'));
  return widget._scrub;
}

function scrubMetrics(st, fineOverride) {
  const fine = fineOverride === undefined ? st.fine : fineOverride;
  return {
    fine,
    decimals: Math.min(100, st.decimals + (fine ? 1 : 0)),
    step: st.step * (fine ? 0.1 : 1),
    scientific: st.scientific,
  };
}

function formatScrubNumber(value, decimals, scientific) {
  const digits = Math.max(0, Math.min(100, decimals));
  if (scientific || Math.abs(value) >= 1e21 || (digits === 0 && Math.abs(value) > 9e18)) {
    return value.toExponential(Math.max(1, digits));
  }
  const text = digits > 0 ? value.toFixed(digits) : String(Math.round(value));
  if (text.includes('e')) return value.toExponential(Math.max(1, digits));
  return text === '-0' ? '0' : text;
}

function rewriteScrubSpan(input, widget, newText) {
  if (!input) return false;
  const chip = widget.querySelector('.scrub');
  const start = Number(chip.dataset.start);
  const end = Number(chip.dataset.end);
  if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || end > input.value.length || start > end) return false;
  if (chip.dataset.tok !== undefined && input.value.slice(start, end) !== chip.dataset.tok) return false;
  input.value = input.value.slice(0, start) + newText + input.value.slice(end);
  const delta = newText.length - (end - start);
  const row = widget.closest('.scrub-row');
  if (row) {
    row.querySelectorAll('[data-scrub-widget]').forEach((other) => {
      const oc = other.querySelector('.scrub');
      if (!oc) return;
      if (other === widget) {
        oc.dataset.start = String(start);
        oc.dataset.end = String(start + newText.length);
        oc.dataset.tok = newText;
      } else if (Number(oc.dataset.start) >= end) {
        oc.dataset.start = String(Number(oc.dataset.start) + delta);
        oc.dataset.end = String(Number(oc.dataset.end) + delta);
      }
    });
  } else {
    chip.dataset.end = String(start + newText.length);
    chip.dataset.tok = newText;
  }
  return true;
}

function updateScrubWidget(widget, value, opts = {}) {
  const st = initScrubWidget(widget);
  if (!st || !Number.isFinite(value)) return;
  const metrics = scrubMetrics(st, opts.fine);
  const text = opts.text !== undefined ? opts.text : formatScrubNumber(value, metrics.decimals, metrics.scientific);
  const beforeText = st.chip.querySelector('.scrub-value') ? st.chip.querySelector('.scrub-value').textContent : '';
  const beforeValue = parseFloat(beforeText);
  st.value = value;
  const shown = st.chip.querySelector('.scrub-value');
  if (shown) shown.textContent = text;
  if (opts.rewrite !== false && opts.input) rewriteScrubSpan(opts.input, widget, text);
  const range = widget.querySelector('[data-scrub-range]');
  if (range) {
    range.step = String(metrics.step);
    if (opts.source !== 'range') {
      const lo = Number(range.min);
      const hi = Number(range.max);
      if (Number.isFinite(lo) && value < lo) range.min = String(value);
      if (Number.isFinite(hi) && value > hi) range.max = String(value);
      range.value = String(value);
    }
    syncRangeFill(range);
  }
  const num = widget.querySelector('[data-scrub-input]');
  if (num) {
    num.step = String(metrics.step);
    if (opts.source !== 'number') num.value = text;
  }
  if (opts.animate && shown && Number.isFinite(beforeValue) && beforeValue !== value) {
    shown.classList.remove('gw-num-flash');
    void shown.offsetWidth;
    shown.classList.add('gw-num-flash');
    tweenNumber(shown, beforeValue, value, text, 150);
    clearTimeout(shown._gwFlashTimer);
    shown._gwFlashTimer = setTimeout(() => shown.classList.remove('gw-num-flash'), 560);
  }
}

function closeScrubPanels(except) {
  document.querySelectorAll('.scrub-widget.is-open').forEach((widget) => {
    if (widget === except) return;
    widget.classList.remove('is-open');
    widget.querySelector('.scrub-toggle').setAttribute('aria-expanded', 'false');
    const panel = widget.querySelector('.scrub-panel');
    if (panel) panel.hidden = true;
  });
}

function scheduleScrubPreview(delay) {
  clearTimeout(previewTimer);
  previewTimer = setTimeout(sendPreview, delay === undefined ? 80 : delay);
}

function requestScrubSubmit() {
  const input = document.querySelector('#expr');
  if (input && input.form) input.form.requestSubmit();
}

document.addEventListener('click', (e) => {
  const toggle = e.target.closest('.scrub-toggle');
  if (toggle) {
    const widget = toggle.closest('[data-scrub-widget]');
    if (!widget) return;
    const open = !widget.classList.contains('is-open');
    closeScrubPanels(widget);
    widget.classList.toggle('is-open', open);
    toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    const panel = widget.querySelector('.scrub-panel');
    if (panel) panel.hidden = !open;
    return;
  }
  const fine = e.target.closest('[data-scrub-fine]');
  if (fine) {
    const widget = fine.closest('[data-scrub-widget]');
    const st = initScrubWidget(widget);
    if (!st) return;
    st.fine = !st.fine;
    fine.setAttribute('aria-pressed', st.fine ? 'true' : 'false');
    const metrics = scrubMetrics(st);
    const range = widget.querySelector('[data-scrub-range]');
    if (range) range.step = String(metrics.step);
    const num = widget.querySelector('[data-scrub-input]');
    if (num) num.step = String(metrics.step);
    return;
  }
  const reset = e.target.closest('[data-scrub-reset]');
  if (reset) {
    const widget = reset.closest('[data-scrub-widget]');
    const st = initScrubWidget(widget);
    if (!st) return;
    const input = document.querySelector('#expr');
    const meta = parseNumberLiteral(st.defaultTok);
    st.value = meta.value;
    st.decimals = meta.decimals;
    st.step = meta.step;
    st.scientific = meta.scientific;
    updateScrubWidget(widget, meta.value, { input, rewrite: true, animate: true, text: st.defaultTok });
    scheduleScrubPreview(0);
    return;
  }
  const nudge = e.target.closest('[data-scrub-nudge]');
  if (nudge) {
    const widget = nudge.closest('[data-scrub-widget]');
    const st = initScrubWidget(widget);
    if (!st) return;
    const dir = Number(nudge.dataset.scrubNudge) || 0;
    const metrics = scrubMetrics(st);
    updateScrubWidget(widget, st.value + dir * metrics.step, { input: document.querySelector('#expr'), rewrite: true });
    scheduleScrubPreview(80);
    return;
  }
  if (!e.target.closest('.scrub-widget')) closeScrubPanels();
});

document.addEventListener('input', (e) => {
  const range = e.target.closest('[data-scrub-range]');
  if (range) {
    const widget = range.closest('[data-scrub-widget]');
    if (!widget) return;
    updateScrubWidget(widget, Number(range.value), { source: 'range', input: document.querySelector('#expr'), rewrite: true });
    scheduleScrubPreview(80);
    return;
  }
  const num = e.target.closest('[data-scrub-input]');
  if (num && num.value !== '' && Number.isFinite(Number(num.value))) {
    const widget = num.closest('[data-scrub-widget]');
    if (!widget) return;
    const raw = num.value;
    const meta = parseNumberLiteral(raw);
    const st = initScrubWidget(widget);
    if (st) {
      st.decimals = meta.decimals;
      st.step = meta.step;
      st.scientific = meta.scientific;
    }
    updateScrubWidget(widget, Number(raw), { source: 'number', input: document.querySelector('#expr'), rewrite: true, text: raw });
    scheduleScrubPreview(120);
  }
});

document.addEventListener('change', (e) => {
  if (e.target.matches && e.target.matches('[data-scrub-range], [data-scrub-input]')) requestScrubSubmit();
});

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') {
    if (scrubDrag) {
      e.preventDefault();
      endScrub(false);
      return;
    }
    if (document.querySelector('.scrub-widget.is-open')) {
      e.preventDefault();
      closeScrubPanels();
      return;
    }
  }
  const chip = e.target.closest('.scrub');
  if (!chip) return;
  const dirs = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1, PageUp: 10, PageDown: -10 };
  if (!(e.key in dirs)) return;
  const input = document.querySelector('#expr');
  if (!input) return;
  e.preventDefault();
  const widget = chip.closest('[data-scrub-widget]');
  const st = initScrubWidget(widget);
  if (!st) return;
  const metrics = scrubMetrics(st, e.shiftKey);
  const next = st.value + dirs[e.key] * metrics.step;
  updateScrubWidget(widget, next, { input, rewrite: true, fine: e.shiftKey });
  scheduleScrubPreview(200);
});

function scrubSpanState(widget) {
  const row = widget.closest('.scrub-row');
  const widgets = row ? [...row.querySelectorAll('[data-scrub-widget]')] : [widget];
  return widgets.map((w) => {
    const c = w.querySelector('.scrub');
    const shown = c && c.querySelector('.scrub-value');
    return {
      widget: w,
      start: c ? c.dataset.start : undefined,
      end: c ? c.dataset.end : undefined,
      tok: c ? c.dataset.tok : undefined,
      shown: shown ? shown.textContent : undefined,
    };
  });
}

function restoreScrubDrag(drag) {
  drag.input.value = drag.originalInput;
  drag.states.forEach((saved) => {
    const chip = saved.widget.querySelector('.scrub');
    if (!chip) return;
    chip.dataset.start = saved.start;
    chip.dataset.end = saved.end;
    chip.dataset.tok = saved.tok;
    const shown = chip.querySelector('.scrub-value');
    if (shown && saved.shown !== undefined) shown.textContent = saved.shown;
  });
  const st = initScrubWidget(drag.widget);
  if (st) {
    st.value = drag.origValue;
    st.decimals = drag.origDecimals;
    st.step = drag.origStep;
    st.scientific = drag.origScientific;
  }
  const range = drag.widget.querySelector('[data-scrub-range]');
  if (range) {
    range.step = String(st ? scrubMetrics(st).step : drag.origStep);
    range.value = String(drag.origValue);
    syncRangeFill(range);
  }
  const num = drag.widget.querySelector('[data-scrub-input]');
  if (num) {
    num.step = String(st ? scrubMetrics(st).step : drag.origStep);
    num.value = drag.origText;
  }
}

document.addEventListener('pointerdown', (e) => {
  const chip = e.target.closest('.scrub');
  const input = document.querySelector('#expr');
  if (!chip || !input || (e.button !== undefined && e.button !== 0) || e.isPrimary === false) return;
  const widget = chip.closest('[data-scrub-widget]');
  const st = initScrubWidget(widget);
  if (!st) return;
  const shown = chip.querySelector('.scrub-value');
  scrubDrag = {
    chip, widget, input, pointerId: e.pointerId,
    x0: e.clientX, value: st.value, step: st.step, decimals: st.decimals,
    fine: st.fine, moved: false, last: undefined,
    originalInput: input.value, states: scrubSpanState(widget),
    origValue: st.value, origDecimals: st.decimals, origStep: st.step, origScientific: st.scientific,
    origText: shown ? shown.textContent : st.defaultTok,
  };
  try { chip.setPointerCapture(e.pointerId); } catch (err) { /* capture is best effort */ }
  if (chip.focus) chip.focus({ preventScroll: true });
  e.preventDefault();
});

document.addEventListener('pointermove', (e) => {
  if (!scrubDrag || e.pointerId !== scrubDrag.pointerId) return;
  const dx = e.clientX - scrubDrag.x0;
  if (!scrubDrag.moved && Math.abs(dx) < 2) return;
  scrubDrag.moved = true;
  const fine = scrubDrag.fine || e.shiftKey;
  const step = scrubDrag.step * (fine ? 0.1 : 1);
  // A full comfortable drag spans about twice the current magnitude, so
  // small and large literals feel alike and touch gets fine control.
  const span = Math.max(scrubDrag.step * 10, Math.abs(scrubDrag.value) * 0.5 || scrubDrag.step * 10);
  const next = Math.round(((scrubDrag.value + (dx / 160) * (2 * span)) / step)) * step;
  if (next === scrubDrag.last) return;
  scrubDrag.last = next;
  updateScrubWidget(scrubDrag.widget, next, { input: scrubDrag.input, rewrite: true, fine });
  scheduleScrubPreview(80);
});

function endScrub(commit) {
  if (!scrubDrag) return;
  const drag = scrubDrag;
  scrubDrag = null;
  try { drag.chip.releasePointerCapture(drag.pointerId); } catch (err) { /* already released */ }
  if (commit) {
    if (drag.moved && drag.last !== undefined) requestScrubSubmit();
    return;
  }
  clearTimeout(previewTimer);
  cancelPreview();
  restoreScrubDrag(drag);
  scheduleScrubPreview(0);
}

document.addEventListener('pointerup', (e) => {
  if (!scrubDrag || e.pointerId !== scrubDrag.pointerId) return;
  endScrub(true);
});
document.addEventListener('pointercancel', (e) => {
  if (!scrubDrag || e.pointerId !== scrubDrag.pointerId) return;
  endScrub(false);
});
document.addEventListener('lostpointercapture', (e) => {
  if (!scrubDrag || e.pointerId !== scrubDrag.pointerId) return;
  endScrub(true);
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
  if (existing && (!animate || el._chartKind !== spec.kind)) {
    existing.resize();
    existing.clear();
  }
  el._chartKind = spec.kind;
  const chart = existing || echarts.init(el);
  if (!el.dataset.chartInit) {
    window.addEventListener('resize', () => {
      clearTimeout(el._resizeTimer);
      el._resizeTimer = setTimeout(() => {
        if (!el.isConnected || document.getElementById(elId) !== el) return;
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
  const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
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
      tooltip: {
        formatter: (p) => (spec.xName || 'x') + ' ' + number(p.value[0]) + ' · ' + (spec.yName || 'y') + ' ' + number(p.value[1]) + ' · point ' + p.dataIndex,
      },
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
      tooltip: {
        trigger: 'axis',
        formatter: (params) => {
          const p = Array.isArray(params) ? params[0] : params;
          if (!p) return '';
          const x = p.name !== undefined && p.name !== '' ? p.name : p.dataIndex;
          const y = Array.isArray(p.value) ? p.value[1] : p.value;
          return esc(spec.xName || 'index') + ' ' + esc(x) + ' · ' + esc(spec.yName || 'value') + ' ' + esc(number(y));
        },
      },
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
let previewInFlight = false;
let previewQueued = false;
let previewController = null;

function cancelPreview() {
  clearTimeout(previewTimer);
  previewQueued = false;
  previewSeq++;
  if (previewController) {
    previewController.abort();
    previewController = null;
  }
  setHudBusy(false);
}

document.addEventListener('input', (e) => {
  if (!e.target.matches('#expr, #guide-expr')) return;
  clearTimeout(previewTimer);
  previewTimer = setTimeout(sendPreview, 350);
});
// Running the line or changing the view takes over from any pending or
// in-flight preview: an older answer must not replace the new surface.
document.addEventListener('submit', (e) => {
  const form = e.target;
  if (!form || !form.querySelector || !form.querySelector('#expr, #guide-expr')) return;
  cancelPreview();
}, true);

function setHudBusy(on) {
  const hud = document.querySelector('.result-hud');
  if (!hud) return;
  clearTimeout(hud._busyTimer);
  if (on) hud._busyTimer = setTimeout(() => hud.classList.add('is-busy'), 160);
  else hud.classList.remove('is-busy');
}

async function sendPreview() {
  const input = document.querySelector('#expr') || document.querySelector('#guide-expr');
  if (!input) return;
  if (previewInFlight) {
    previewQueued = true;
    previewSeq++;
    if (previewController) previewController.abort();
    return;
  }
  const seq = ++previewSeq;
  const guide = input.id === 'guide-expr';
  const params = new URLSearchParams({ expr: input.value });
  if (guide && input.form) {
    const l = input.form.querySelector('input[name=lesson]');
    const f = input.form.querySelector('input[name=frame]');
    if (l && f) { params.set('lesson', l.value); params.set('frame', f.value); }
  }
  const controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
  previewController = controller;
  previewInFlight = true;
  setHudBusy(true);
  let text = '';
  try {
    const resp = await fetch(guide ? '/guide/preview' : '/preview', {
      method: 'POST',
      headers: { 'HX-Request': 'true', 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
      signal: controller ? controller.signal : undefined,
    });
    if (!resp.ok) {
      showToast('The server answered ' + resp.status + '.');
    } else {
      text = await resp.text();
    }
  } catch (err) { /* an aborted or failed preview leaves the last answer */ }
  if (previewController === controller) previewController = null;
  previewInFlight = false;
  if (seq === previewSeq && text.trim() !== '') {
    const panel = document.querySelector('#result') || document.querySelector('#guide-result');
    if (panel) swapResult(panel, text, true);
  }
  if (previewQueued) {
    previewQueued = false;
    sendPreview();
  } else {
    setHudBusy(false);
  }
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

// Steps that explain themselves: one step at a time, light its row, mark
// the matching subexpression in the source, and redraw the chart from that
// step's value when it has one. The console, a Guide frame, a worksheet
// cell and an experiment each have their own scope box.
function highlightSourceSpan(pre, span) {
  const src = pre.textContent;
  if (!Array.isArray(span) || span.length !== 2) return;
  const a = Math.max(0, Math.min(src.length, span[0]));
  const b = Math.max(a, Math.min(src.length, span[1]));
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

function showStep(box, idx, steps) {
  const rows = box.querySelectorAll('.step-row');
  rows.forEach((r, n) => r.classList.toggle('step-current', n === idx));
  const step = steps[idx];
  const pre = box.querySelector('.steps-source');
  if (!pre || !step) return;
  if (!Array.isArray(step.span) || step.span.length !== 2) return;
  highlightSourceSpan(pre, step.span);
}

function chooseExplain(target) {
  const box = target.closest('[data-scope]');
  if (!box) return;
  const pre = box.querySelector('.explain-source');
  let span = null;
  try { span = JSON.parse(target.dataset.explainSpan || 'null'); } catch (err) { /* no span */ }
  box.querySelectorAll('.explain-row').forEach((r) => r.classList.toggle('explain-current', r === target && Boolean(pre)));
  if (pre && span) highlightSourceSpan(pre, span);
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
  const explainRow = e.target.closest('.explain-row');
  if (explainRow) {
    chooseExplain(explainRow);
    return;
  }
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
  if (e.key !== 'Enter' && e.key !== ' ') return;
  if (e.target.matches('.explain-row')) {
    e.preventDefault();
    chooseExplain(e.target);
    return;
  }
  if (!e.target.matches('.step-row')) return;
  e.preventDefault();
  chooseStep(e.target);
});
