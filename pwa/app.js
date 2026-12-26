/* Currency Exchange — web app for iPhone/Android home screens.
 *
 * Built with plain web inputs (not Flutter) because on iPhone Safari the
 * Flutter web build needed two taps to open the keyboard, dropped the
 * keyboard when moving between boxes, and froze after the app was
 * backgrounded. Same charges rules as the desktop app (static/app.js) and
 * lib/calculator.dart, and the same saved-history storage as the old web
 * build, so quotes already on the phone carry over.
 */
"use strict";

/* ================= CHARGES (same as desktop + lib/calculator.dart) ================= */
const CN_LIMIT = 1_000_000;

function computeCnGst(cn) {
  if (!Number.isFinite(cn) || cn <= 0) return 0;          // nothing exchanged, no GST
  if (cn <= 25_000) return 45;
  if (cn <= 100_000) return 45 + (cn - 25_000) * 0.0018;
  return 45 + (100_000 - 25_000) * 0.0018 + (cn - 100_000) * 0.0009;
}

function computeGrandForCn(cn, service, deal, noCharges) {
  if (noCharges) return cn;
  const charges = Math.round(computeCnGst(cn) + service + service * 0.18);
  return deal === "purchase" ? cn - charges : cn + charges;
}

function solveCnTotalForGrand(target, service, deal, noCharges) {
  if (!Number.isFinite(target) || target <= 0) return 0;
  if (noCharges) return target;
  if (deal === "sale" && target <= computeGrandForCn(0, service, deal, false)) return 0;
  let low = 0, high = Math.max(target, 1);
  for (let g = 0; computeGrandForCn(high, service, deal, false) < target && g < 60; g++) high *= 2;
  for (let i = 0; i < 50; i++) {
    const mid = (low + high) / 2;
    if (computeGrandForCn(mid, service, deal, false) >= target) high = mid; else low = mid;
  }
  return high;
}

function computeTotals(cn, service, deal, noCharges) {
  // The ₹10 lakh cap is for the charges table; with no charges there is no cap.
  if (noCharges) return { cn, cnGst: 0, service: 0, serviceGst: 0, charges: 0, grand: cn, overLimit: false };
  if (cn > CN_LIMIT) return { cn, cnGst: 0, service, serviceGst: 0, charges: 0, grand: 0, overLimit: true };
  const cnGst = computeCnGst(cn);
  const serviceGst = service * 0.18;
  const charges = Math.round(cnGst + service + serviceGst);
  return { cn, cnGst, service, serviceGst, charges, grand: deal === "purchase" ? cn - charges : cn + charges, overLimit: false };
}

/* ================= FORMATTING ================= */
const $ = id => document.getElementById(id);
const inr0 = new Intl.NumberFormat("en-IN", { maximumFractionDigits: 0 });
const inr2 = new Intl.NumberFormat("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const qtyFmt = new Intl.NumberFormat("en-IN", { maximumFractionDigits: 6 });
const money = n => inr0.format(Math.round(Number(n) || 0));
const money2 = n => inr2.format(Number(n) || 0);

function formatQty(v) {
  // 6 decimals: low-value currencies (VND, IDR ≈ 0.003–0.005 INR) need them
  return Number.isFinite(v) ? v.toFixed(6).replace(/\.?0+$/, "") : "";
}
function num(text) {
  const n = parseFloat(String(text ?? "").replace(/[,\s₹]/g, ""));
  return Number.isFinite(n) && n > 0 ? n : 0;
}
function esc(t) {
  return String(t ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}
const pad = (n, l = 2) => String(n).padStart(l, "0");
// Stored like the old web build (local time, no zone): 2026-12-26T13:45:00.123
function isoLocal(d) {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}.${pad(d.getMilliseconds(), 3)}`;
}
// Parsed by hand: Safari can't read the 6-digit fractions the old build saved.
function parseIso(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.(\d+))?(Z|[+-]\d{2}:?\d{2})?$/.exec(String(s || ""));
  if (!m) return new Date(0);
  const [, y, mo, d, h, mi, se = "0", frac = "0", zone] = m;
  const ms = Math.round(Number("0." + frac) * 1000);
  if (!zone) return new Date(+y, +mo - 1, +d, +h, +mi, +se, ms);
  let t = Date.UTC(+y, +mo - 1, +d, +h, +mi, +se, ms);
  if (zone !== "Z") {
    const sign = zone[0] === "-" ? -1 : 1, z = zone.slice(1).replace(":", "");
    t -= sign * (+z.slice(0, 2) * 60 + +z.slice(2)) * 60000;
  }
  return new Date(t);
}
function formatDateTime(d) {
  const h = d.getHours() % 12 || 12;
  return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()} ${h}:${pad(d.getMinutes())} ${d.getHours() < 12 ? "am" : "pm"}`;
}

let toastTimer;
function toast(text, bad = false) {
  const el = $("toast");
  el.textContent = text;
  el.classList.toggle("bad", bad);
  el.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove("show"), bad ? 3500 : 2200);
}

const isIOS = /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);

/* ================= STORAGE (same key/format as the old web build) ================= */
const HISTORY_KEY = "exchange_history";
const DRAFT_KEY = "exchange_draft";

function readAll() {
  const raw = localStorage.getItem(HISTORY_KEY);
  if (!raw) return [];
  try {
    const list = JSON.parse(raw);
    return Array.isArray(list) ? list.filter(r => r && typeof r === "object") : [];
  } catch {
    localStorage.setItem(`${HISTORY_KEY}_damaged_${Date.now()}`, raw);   // keep a copy, don't crash
    return [];
  }
}
function writeAll(list) {
  try {
    localStorage.setItem(HISTORY_KEY, JSON.stringify(list));
  } catch {
    throw new Error("Phone storage is full, so the quote was not saved.");
  }
}
const idOf = r => Number(r.id) || 0;

function recordNoCharges(r) {
  // older records have no no_charges: with charges on, GST on the CN is never 0
  if (r.no_charges === undefined || r.no_charges === null) return Number(r.gst_exchange) === 0 && Number(r.cn_total) > 0;
  return r.no_charges === true || r.no_charges === 1;
}

function recordMatches(r, q) {
  q = q.trim().toLowerCase();
  if (!q) return true;
  if ((r.deal_type || "sale") === q) return true;
  if ((r.items || []).some(i => String(i.name || "").toLowerCase().includes(q))) return true;
  const n = parseFloat(q.replace(/[,₹\s#]/g, ""));
  return Number.isFinite(n) && (Math.round(Number(r.grand_total)) === Math.round(n) || idOf(r) === Math.trunc(n));
}

/* ================= QUOTE STATE ================= */
let deal = "sale";
let noCharges = false;
let lines = [];                 // { el, name, qty, rate }
let selected = null;            // line used when the total is typed in (several lines)
let totals = computeTotals(0, 0, "sale", false);
let lastSaved = null;           // { sig, id }
let grandAtFocus = "";

function lineAmount(l) { return num(l.qty.value) * num(l.rate.value); }

/* Numeric boxes: only a plain positive decimal. Pasted "1,000" -> 1000,
   no minus, and the comma key on a decimal-comma keypad types a point. */
function cleanNumber(el, e) {
  let v = el.value;
  let caret = el.selectionStart ?? v.length;
  if (e && e.inputType === "insertText" && e.data === "," && !v.slice(0, caret - 1).includes(".")) {
    v = v.slice(0, caret - 1) + "." + v.slice(caret);
  }
  const before = v.slice(0, caret).replace(/[^\d.]/g, "");
  let out = v.replace(/[^\d.]/g, "");
  const dot = out.indexOf(".");
  if (dot !== -1) out = out.slice(0, dot + 1) + out.slice(dot + 1).replace(/\./g, "");
  if (out !== el.value) {
    el.value = out;
    const c = Math.min(before.length, out.length);
    try { el.setSelectionRange(c, c); } catch { /* not focused */ }
  }
}

function addLine(data = {}, { focus = false, quiet = false } = {}) {
  const el = document.createElement("div");
  el.className = "line";
  el.innerHTML = `
    <div class="line-row">
      <button class="sel" type="button" aria-label="Edit the total for this line"><span></span></button>
      <input class="field name" placeholder="Currency, e.g. USD" enterkeyhint="next" autocapitalize="characters"
        autocomplete="off" autocorrect="off" spellcheck="false" maxlength="100" aria-label="Currency">
      <span class="amt">₹0</span>
      <button class="del" type="button" aria-label="Remove this line">✕</button>
    </div>
    <div class="line-row row2">
      <input class="field qty" inputmode="decimal" placeholder="Qty" enterkeyhint="next" autocomplete="off" aria-label="Quantity">
      <span class="x">×</span>
      <input class="field rate" inputmode="decimal" placeholder="Rate" enterkeyhint="next" autocomplete="off" aria-label="Rate">
    </div>`;
  const line = { el, name: el.querySelector(".name"), qty: el.querySelector(".qty"), rate: el.querySelector(".rate"), amt: el.querySelector(".amt") };
  line.name.value = data.name || "";
  line.qty.value = data.qty === undefined || data.qty === "" ? "" : (typeof data.qty === "number" ? formatQty(data.qty) : data.qty);
  line.rate.value = data.rate === undefined || data.rate === "" ? "" : (typeof data.rate === "number" ? formatQty(data.rate) : data.rate);

  line.name.addEventListener("input", recalc);
  for (const box of [line.qty, line.rate]) {
    box.addEventListener("input", e => { cleanNumber(box, e); recalc(); });
  }
  el.querySelector(".sel").addEventListener("click", () => selectLine(line));
  el.querySelector(".del").addEventListener("click", () => removeLine(line));

  lines.push(line);
  $("lines").appendChild(el);
  if (lines.length > 1) selectLine(line, true);   // the new line is the one being filled in
  if (!quiet) recalc();
  if (focus) line.name.focus();
  return line;
}

function removeLine(line) {
  if (lines.length === 1) {
    line.name.value = line.qty.value = line.rate.value = "";
  } else {
    line.el.remove();
    lines = lines.filter(l => l !== line);
    if (selected === line) selected = lines.length > 1 ? lines[lines.length - 1] : null;
    if (lines.length === 1) selected = null;
    lines.forEach(l => l.el.classList.toggle("selected", l === selected));
  }
  recalc();
}

function selectLine(line, quiet = false) {
  selected = line;
  lines.forEach(l => l.el.classList.toggle("selected", l === line));
  if (!quiet) recalc();
}

function setDeal(d) {
  deal = d === "purchase" ? "purchase" : "sale";
  $("saleBtn").classList.toggle("on", deal === "sale");
  $("purchaseBtn").classList.toggle("on", deal === "purchase");
  recalc();
}

function setNoCharges(on) {
  noCharges = !!on;
  $("noCharges").checked = noCharges;
  $("serviceWrap").hidden = noCharges;
  $("noServiceNote").hidden = !noCharges;
  recalc();
}

// Shadow at the bottom of the lines card while more lines are hidden below.
function updateLinesShadow() {
  const box = $("lines");
  box.classList.toggle("scrolls", box.scrollHeight - box.scrollTop - box.clientHeight > 4);
}

/* Only updates text — never rebuilds an input while someone is typing in it. */
function recalc() {
  let cn = 0;
  for (const l of lines) {
    const a = lineAmount(l);
    cn += a;
    l.amt.textContent = "₹" + money(a);
  }
  totals = computeTotals(cn, num($("service").value), deal, noCharges);

  const multi = lines.length > 1;
  $("lines").classList.toggle("single", !multi);
  $("lineCount").textContent = multi ? `· ${lines.length}` : "";
  updateLinesShadow();
  const grand = $("grand");
  if (document.activeElement !== grand) grand.value = totals.overLimit ? "" : money(totals.grand);
  const editable = !multi || !!selected;
  grand.readOnly = !editable;
  const hint = $("grandHint");
  hint.hidden = !multi;
  if (multi) {
    const i = lines.indexOf(selected);
    hint.textContent = selected
      ? `Editing ${selected.name.value.trim() || `line ${i + 1}`} — other lines stay fixed`
      : "Tap ● next to a line to edit the total directly";
  }

  $("detailsBtn").hidden = noCharges;
  if (noCharges) $("details").hidden = true;
  $("dCn").textContent = "₹" + money2(totals.cn);
  $("dCnGst").textContent = "₹" + money2(totals.cnGst);
  $("dService").textContent = "₹" + money2(totals.service);
  $("dServiceGst").textContent = "₹" + money2(totals.serviceGst);
  $("dCharges").textContent = "₹" + money(totals.charges);
  $("overLimit").hidden = !totals.overLimit;

  saveDraftSoon();
}

function beginGrandEdit() {
  const grand = $("grand");
  if (!grand.readOnly) grand.value = grand.value.replace(/,/g, "");   // plain number while editing
  grandAtFocus = grand.value;
  // iPhone ignores select() during focus; do it right after
  setTimeout(() => { try { $("grand").setSelectionRange(0, $("grand").value.length); } catch { /* */ } }, 0);
}

function endGrandEdit() {
  const grand = $("grand");
  if (grand.readOnly || grand.value.trim() === grandAtFocus.trim()) { recalc(); return; }
  const target = lines.length === 1 ? lines[0] : selected;
  const rate = target ? num(target.rate.value) : 0;
  if (!target || !rate) {
    if (num(grand.value)) toast("Enter the rate first, then the total.", true);
    recalc();
    return;
  }
  const fixed = lines.reduce((s, l) => (l === target ? s : s + lineAmount(l)), 0);
  const service = noCharges ? 0 : num($("service").value);
  const qty = (solveCnTotalForGrand(num(grand.value), service, deal, noCharges) - fixed) / rate;
  target.qty.value = formatQty(qty > 0 && Number.isFinite(qty) ? qty : 0);
  recalc();
}

function currentItems() {
  return lines
    .map(l => ({ name: l.name.value.trim().toUpperCase(), qty: num(l.qty.value), rate: num(l.rate.value) }))
    .filter(i => i.name || i.qty * i.rate);
}
function signature() {
  return JSON.stringify([deal, noCharges, totals.service, currentItems().map(i => [i.name, i.qty, i.rate])]);
}
function saveProblem() {
  if (totals.overLimit) return "CN value exceeds ₹10,00,000.";
  if (!(totals.cn > 0)) return "Enter a currency line with a qty and rate first.";
  return "";
}

function saveQuote({ silent = false } = {}) {
  const problem = saveProblem();
  if (problem) { if (!silent) toast(problem, true); return null; }
  const sig = signature();
  if (lastSaved && lastSaved.sig === sig) {
    if (!silent) toast(`Already saved as quote #${lastSaved.id}`);
    return lastSaved.id;
  }
  try {
    const list = readAll();
    const id = list.reduce((m, r) => Math.max(m, idOf(r)), 0) + 1;
    const items = currentItems();
    list.push({
      id,
      created_at: isoLocal(new Date()),
      deal_type: deal,
      no_charges: noCharges ? 1 : 0,
      cn_total: totals.cn,
      service: totals.service,
      gst_exchange: totals.cnGst,
      gst_service: totals.serviceGst,
      grand_total: totals.grand,
      items: items.map(i => ({ exchange_id: id, name: i.name, qty: i.qty, rate: i.rate, amount: i.qty * i.rate })),
    });
    writeAll(list);
    lastSaved = { sig, id };
    saveDraftSoon();
    if (!silent) toast(`Saved quote #${id}`);
    historyDirty = true;
    return id;
  } catch (err) {
    toast(err.message || "Could not save the quote.", true);
    return null;
  }
}

function clearQuote() {
  $("lines").innerHTML = "";
  lines = [];
  selected = null;
  $("service").value = "";
  setNoCharges(false);
  addLine({}, { quiet: true });
  setDeal("sale");
}

function loadQuote(r) {
  $("lines").innerHTML = "";
  lines = [];
  selected = null;
  const items = Array.isArray(r.items) && r.items.length ? r.items : [{}];
  items.forEach(i => addLine({ name: i.name || "", qty: Number(i.qty) || undefined, rate: Number(i.rate) || undefined }, { quiet: true }));
  selected = null;
  lines.forEach(l => l.el.classList.remove("selected"));
  $("service").value = Number(r.service) ? formatQty(Number(r.service)) : "";
  deal = r.deal_type === "purchase" ? "purchase" : "sale";
  setNoCharges(recordNoCharges(r));
  setDeal(deal);
}

/* ================= DRAFT (iPhone closes home-screen apps in the background) ================= */
let draftTimer;
function saveDraftNow() {
  clearTimeout(draftTimer);
  try {
    localStorage.setItem(DRAFT_KEY, JSON.stringify({
      d: deal, n: noCharges, s: $("service").value, sel: lines.indexOf(selected),
      l: lines.map(l => [l.name.value, l.qty.value, l.rate.value]), saved: lastSaved,
    }));
  } catch { /* storage full: the draft is a nice-to-have */ }
}
function saveDraftSoon() { clearTimeout(draftTimer); draftTimer = setTimeout(saveDraftNow, 300); }

function restoreDraft() {
  let d;
  try { d = JSON.parse(localStorage.getItem(DRAFT_KEY) || "null"); } catch { d = null; }
  if (!d || !Array.isArray(d.l) || !d.l.length) return false;
  d.l.forEach(([name, qty, rate]) => addLine({ name, qty, rate }, { quiet: true }));
  selected = lines.length > 1 && d.sel >= 0 ? lines[d.sel] || null : null;
  lines.forEach(l => l.el.classList.toggle("selected", l === selected));
  $("service").value = d.s || "";
  lastSaved = d.saved || null;
  deal = d.d === "purchase" ? "purchase" : "sale";
  setNoCharges(!!d.n);
  setDeal(deal);
  return true;
}

/* ================= HISTORY ================= */
const PAGE = 50;
let historyLimit = PAGE;
let historyDirty = true;

function renderHistory() {
  const q = $("search").value;
  const all = readAll().sort((a, b) => idOf(b) - idOf(a)).filter(r => recordMatches(r, q));
  const shown = all.slice(0, historyLimit);
  const box = $("hList");
  if (!shown.length) {
    box.innerHTML = `<div class="empty">${q.trim() ? "No quotes match that search." : "No history yet"}</div>`;
    return;
  }
  box.innerHTML = shown.map(r => {
    const d = r.deal_type === "purchase" ? "purchase" : "sale";
    const meta = [`#${idOf(r)}`, formatDateTime(parseIso(r.created_at)), recordNoCharges(r) ? "No charges" : ""].filter(Boolean).join(" · ");
    const items = (r.items || []).map(i => {
      const qty = Number(i.qty) || 0, rate = Number(i.rate) || 0;
      return `<div class="h-item"><b>${esc(i.name || "—")}</b><span>${esc(qtyFmt.format(qty))} × ${esc(formatQty(rate))}</span><span>₹${money(Number(i.amount ?? qty * rate))}</span></div>`;
    }).join("");
    return `
      <div class="h-card">
        <div class="h-top"><span class="h-amt">₹${money(r.grand_total)}</span><span class="tag ${d}">${d}</span></div>
        <div class="h-meta">${esc(meta)}</div>
        ${items ? `<div class="h-items">${items}</div>` : ""}
        <div class="h-actions">
          <button type="button" data-reuse="${idOf(r)}">↻ Reuse</button>
          <button type="button" class="danger" data-del="${idOf(r)}">Delete</button>
        </div>
      </div>`;
  }).join("") + (all.length > shown.length
    ? `<button class="btn btn-outline" type="button" data-more>Show more (${all.length - shown.length} older)</button>` : "");
  historyDirty = false;
}

$("hList").addEventListener("click", e => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.dataset.more !== undefined) { historyLimit += PAGE; renderHistory(); return; }
  const id = Number(b.dataset.reuse || b.dataset.del);
  const r = readAll().find(x => idOf(x) === id);
  if (!r) { renderHistory(); return; }
  if (b.dataset.reuse) {
    loadQuote(r);
    lastSaved = { sig: signature(), id };
    showTab("quote");
    toast(`Loaded quote #${id}`);
  } else if (confirm(`Delete quote #${id}? This can't be undone.`)) {
    try {
      writeAll(readAll().filter(x => idOf(x) !== id));
      if (lastSaved && lastSaved.id === id) lastSaved = null;
      toast(`Deleted quote #${id}`);
    } catch (err) { toast(err.message, true); }
    renderHistory();
  }
});

let searchTimer;
$("search").addEventListener("input", () => {
  clearTimeout(searchTimer);
  searchTimer = setTimeout(() => { historyLimit = PAGE; renderHistory(); }, 200);
});
$("search").addEventListener("keydown", e => { if (e.key === "Enter") e.target.blur(); });

/* Backup / restore: a JSON file, through the share sheet on iPhone (Save to Files). */
async function shareOrDownload(blob, name, type) {
  const file = new File([blob], name, { type });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try { await navigator.share({ files: [file] }); return "shared"; }
    catch (e) { if (e && e.name === "AbortError") return "cancelled"; }
  }
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url; a.download = name; a.style.display = "none";
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10000);
  return "downloaded";
}

$("exportBtn").addEventListener("click", async () => {
  const records = readAll();
  if (!records.length) { toast("No quotes to back up yet.", true); return; }
  const d = new Date();
  const json = JSON.stringify({ app: "currency-exchange", version: 1, exported_at: isoLocal(d), records }, null, 1);
  const res = await shareOrDownload(new Blob([json], { type: "application/json" }),
    `currency-exchange-backup-${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}.json`, "application/json");
  if (res === "downloaded") toast(`Backup of ${records.length} quotes downloaded`);
});

$("importBtn").addEventListener("click", () => $("importFile").click());
$("importFile").addEventListener("change", async e => {
  const file = e.target.files && e.target.files[0];
  e.target.value = "";
  if (!file) return;
  try {
    const data = JSON.parse(await file.text());
    const incoming = (Array.isArray(data) ? data : data.records || []).filter(r => r && r.created_at && Array.isArray(r.items));
    if (!incoming.length) throw new Error("That file has no quotes in it.");
    const list = readAll();
    const seen = new Set(list.map(r => `${r.created_at}|${r.grand_total}`));
    let next = list.reduce((m, r) => Math.max(m, idOf(r)), 0);
    let added = 0;
    for (const r of incoming.sort((a, b) => idOf(a) - idOf(b))) {
      const key = `${r.created_at}|${r.grand_total}`;
      if (seen.has(key)) continue;
      seen.add(key);
      const id = ++next;
      list.push({ ...r, id, items: r.items.map(i => ({ ...i, exchange_id: id })) });
      added++;
    }
    writeAll(list);
    historyLimit = PAGE;
    renderHistory();
    toast(added ? `Restored ${added} quote${added === 1 ? "" : "s"}` : "Those quotes are already here.");
  } catch (err) {
    toast(err instanceof SyntaxError ? "That isn't a backup file." : (err.message || "Could not restore."), true);
  }
});

/* ================= TABS ================= */
function showTab(name) {
  const quote = name === "quote";
  if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
  $("quoteView").hidden = !quote;
  $("historyView").hidden = quote;
  $("actionbar").hidden = !quote;
  $("tabQuote").classList.toggle("on", quote);
  $("tabHistory").classList.toggle("on", !quote);
  if (!quote) renderHistory();
  window.scrollTo(0, 0);
}

/* ================= PREVIEW & PICTURE ================= */
let receiptStyle = localStorage.getItem("receipt_style") === "modern" ? "modern" : "ledger";
let previewData = null;
let pictureBlob = null;
let picturePromise = null;
let h2cPromise = null;

function loadHtml2canvas() {
  if (window.html2canvas) return Promise.resolve();
  h2cPromise = h2cPromise || new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = "vendor/html2canvas.min.js";
    s.onload = resolve;
    s.onerror = () => { h2cPromise = null; reject(new Error("The picture tool didn't load. Check the connection and try again.")); };
    document.head.appendChild(s);
  });
  return h2cPromise;
}

function receiptHtml(p) {
  const items = p.items.filter(i => i.qty * i.rate);
  const hasCharges = !p.noCharges && (p.totals.charges !== 0 || p.totals.cnGst > 0);
  if (receiptStyle === "ledger") {
    return `<div class="rc-ledger"><div class="box">
      ${hasCharges ? `<div class="banner">PAYMENT FROM SAVINGS ACCOUNT ONLY</div>` : ""}
      <table>
        <thead><tr><th>CURRENCY</th><th>CN</th><th>RATE</th><th>RS.</th></tr></thead>
        <tbody>
          ${items.map(i => `<tr><td>${esc(i.name || "—")}</td><td>${esc(qtyFmt.format(i.qty))}</td><td>${esc(formatQty(i.rate))}</td><td>${money(i.qty * i.rate)}</td></tr>`).join("")}
          ${hasCharges ? `<tr class="chg"><td colspan="3">GST &amp; Charges</td><td>${money(p.totals.charges)}</td></tr>` : ""}
          <tr class="tot"><td colspan="3">TOTAL</td><td>${money(p.totals.grand)}</td></tr>
        </tbody>
      </table></div></div>`;
  }
  return `<div class="rc-modern">
    <div class="c"><span class="chip">SYSTEM GENERATED</span>
      <div class="title">Currency Exchange</div>
      <div class="sub">${p.deal === "purchase" ? "Purchase Confirmation" : "Credit Note Confirmation"}</div>
      <div class="when">${esc(formatDateTime(p.when))}</div></div>
    <div class="dash"></div>
    <div class="lbl">EXCHANGE DETAILS</div>
    ${items.map(i => `<div class="it"><b>${esc(i.name || "—")}</b><small>${esc(qtyFmt.format(i.qty))} × ${esc(formatQty(i.rate))}</small><div class="a">₹${money(i.qty * i.rate)}</div></div>`).join("")}
    <div class="dash"></div>
    <div class="row"><span>Exchange Value</span><span>₹${money(p.totals.cn)}</span></div>
    ${hasCharges ? `
      <div class="row m"><span>GST on Exchange</span><span>₹${money2(p.totals.cnGst)}</span></div>
      <div class="row m"><span>Service Charges</span><span>₹${money(p.totals.service)}</span></div>
      <div class="row m"><span>GST on Service</span><span>₹${money2(p.totals.serviceGst)}</span></div>` : ""}
    <div class="dash"></div>
    <div class="tot"><small>TOTAL SETTLEMENT AMOUNT</small><div>₹${money(p.totals.grand)}</div></div>
    <div class="foot">This is a system-generated exchange confirmation.</div>
  </div>`;
}

function layoutPreview() {
  const box = $("scaleBox");
  box.innerHTML = receiptHtml(previewData);
  const rc = box.firstElementChild;
  box.style.transform = "";
  box.style.width = box.style.height = "";
  if (receiptStyle === "ledger") {
    // fixed-width ledger (same picture on every phone), shrunk to fit on screen
    const avail = $("sheetBody").clientWidth - 32;
    const s = Math.min(1, avail / 592);
    box.style.width = 592 * s + "px";
    box.style.height = rc.offsetHeight * s + "px";
    rc.style.transform = `scale(${s})`;
    rc.style.transformOrigin = "top left";
  }
  $("styleModern").classList.toggle("on", receiptStyle === "modern");
  $("styleLedger").classList.toggle("on", receiptStyle === "ledger");
}

/* The picture is made as soon as the preview opens: iPhone only allows the
   share sheet straight from a tap, so it has to be ready before the tap. */
function preparePicture() {
  pictureBlob = null;
  $("shareBtn").disabled = $("saveImgBtn").disabled = true;
  $("shareBtn").textContent = "Preparing…";
  const stage = $("captureStage");
  stage.innerHTML = receiptHtml(previewData);
  const node = stage.firstElementChild;
  if (receiptStyle === "modern") node.style.width = "460px";
  const run = picturePromise = loadHtml2canvas()
    .then(() => window.html2canvas(node, { scale: 2, backgroundColor: "#ffffff", logging: false }))
    .then(canvas => new Promise(res => canvas.toBlob(res, "image/png")))
    .then(blob => {
      if (run !== picturePromise) return;          // style changed meanwhile
      if (!blob) throw new Error("The picture could not be made.");
      pictureBlob = blob;
    })
    .catch(err => { if (run === picturePromise) toast(err.message || "The picture could not be made.", true); })
    .finally(() => {
      if (run !== picturePromise) return;
      stage.innerHTML = "";
      $("shareBtn").textContent = "Share";
      $("shareBtn").disabled = $("saveImgBtn").disabled = !pictureBlob;
    });
}

function pictureName() {
  const d = previewData.when;
  return `quote${previewData.id ? "-" + previewData.id : ""}-${previewData.deal}-${Math.round(previewData.totals.grand)}-${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}.png`;
}

function openPreview() {
  const problem = saveProblem();
  if (problem) { toast(problem, true); return; }
  const id = saveQuote({ silent: true });
  previewData = { id, deal, noCharges, totals: { ...totals }, items: currentItems(), when: new Date() };
  if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
  $("sheet").hidden = false;
  document.body.style.overflow = "hidden";
  layoutPreview();
  preparePicture();
  history.pushState({ sheet: 1 }, "");            // the phone's back gesture closes it
}

function closePreview(fromHistory = false) {
  if ($("sheet").hidden) return;
  $("sheet").hidden = true;
  document.body.style.overflow = "";
  picturePromise = null;
  $("captureStage").innerHTML = "";
  if (!fromHistory && history.state && history.state.sheet) history.back();
}
window.addEventListener("popstate", () => closePreview(true));

function setStyle(s) {
  if (s === receiptStyle) return;
  receiptStyle = s;
  try { localStorage.setItem("receipt_style", s); } catch { /* */ }
  layoutPreview();
  preparePicture();
}

$("shareBtn").addEventListener("click", () => {
  if (!pictureBlob) return;
  const file = new File([pictureBlob], pictureName(), { type: "image/png" });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    navigator.share({ files: [file] }).catch(e => {
      if (e && e.name !== "AbortError") toast("Couldn't open the share sheet.", true);
    });
  } else {
    shareOrDownload(pictureBlob, pictureName(), "image/png").then(r => { if (r === "downloaded") toast("This browser can't share pictures, so it was downloaded."); });
  }
});

$("saveImgBtn").addEventListener("click", () => {
  if (!pictureBlob) return;
  if (isIOS) {
    // iPhone home-screen apps can't download files; press-and-hold saves to Photos
    const url = URL.createObjectURL(pictureBlob);
    $("imgViewImg").src = url;
    $("imgView").hidden = false;
  } else {
    shareOrDownload(pictureBlob, pictureName(), "image/png").then(r => { if (r === "downloaded") toast("Picture downloaded"); });
  }
});
$("imgViewClose").addEventListener("click", () => {
  $("imgView").hidden = true;
  URL.revokeObjectURL($("imgViewImg").src);
  $("imgViewImg").removeAttribute("src");
});

/* ================= WIRING ================= */
$("saleBtn").addEventListener("click", () => setDeal("sale"));
$("purchaseBtn").addEventListener("click", () => setDeal("purchase"));
$("addLineBtn").addEventListener("click", () => {
  // Don't pile up empty lines: if the last one is still blank, go to it instead.
  const last = lines[lines.length - 1];
  if (last && lines.length > 1 && !last.name.value.trim() && !last.qty.value.trim() && !last.rate.value.trim()) {
    last.el.scrollIntoView({ block: "nearest" });
    last.name.focus();
    toast("Fill in this line first.");
    return;
  }
  const line = addLine({}, { focus: true });
  line.el.scrollIntoView({ block: "nearest" });
});
$("noCharges").addEventListener("change", e => setNoCharges(e.target.checked));
$("service").addEventListener("input", e => { cleanNumber(e.target, e); recalc(); });
$("detailsBtn").addEventListener("click", () => {
  const d = $("details");
  d.hidden = !d.hidden;
  $("detailsBtn").textContent = d.hidden ? "Details ▾" : "Hide details ▴";
});
const grandBox = $("grand");
grandBox.addEventListener("focus", beginGrandEdit);
grandBox.addEventListener("blur", endGrandEdit);
grandBox.addEventListener("input", e => cleanNumber(grandBox, e));
$("clearBtn").addEventListener("click", () => { if (confirm("Clear this quote?")) clearQuote(); });
$("saveBtn").addEventListener("click", () => saveQuote());
$("previewBtn").addEventListener("click", openPreview);
$("tabQuote").addEventListener("click", () => showTab("quote"));
$("tabHistory").addEventListener("click", () => showTab("history"));
$("sheetClose").addEventListener("click", () => closePreview());
$("styleModern").addEventListener("click", () => setStyle("modern"));
$("styleLedger").addEventListener("click", () => setStyle("ledger"));
window.addEventListener("resize", () => { if (!$("sheet").hidden) layoutPreview(); updateLinesShadow(); });
$("lines").addEventListener("scroll", updateLinesShadow, { passive: true });

// Return/Next on the keyboard moves to the next box; Done closes it.
document.addEventListener("keydown", e => {
  if (e.key !== "Enter" || !e.target.matches("#quoteView input.field")) return;
  e.preventDefault();
  if (e.target.id === "grand" || e.target.id === "service") { e.target.blur(); return; }
  const boxes = [...document.querySelectorAll("#lines input.field")];
  const next = boxes[boxes.indexOf(e.target) + 1];
  if (next) next.focus(); else e.target.blur();
});

// Hide the bottom bars while the keyboard is up (iPhone shoves fixed bars
// around above the keyboard), but not in the gap between two boxes.
const isTyping = el => el && el.matches && el.matches("input.field, input.search");
document.addEventListener("focusin", e => { if (isTyping(e.target)) document.body.classList.add("typing"); });
document.addEventListener("focusout", () => {
  setTimeout(() => {
    if (!isTyping(document.activeElement)) {
      document.body.classList.remove("typing");
      // iPhone sometimes leaves the page shifted after the keyboard closes
      if (window.visualViewport && window.visualViewport.offsetTop) window.scrollTo(window.scrollX, window.scrollY);
    }
  }, 80);
});

// iPhone keeps the keyboard up when you tap empty space (unlike a computer).
// A tap (not a scroll) anywhere that isn't a box or button closes it.
let tapStart = null;
document.addEventListener("touchstart", e => {
  const t = e.touches[0];
  tapStart = e.touches.length === 1 ? { x: t.clientX, y: t.clientY } : null;
}, { passive: true });
document.addEventListener("touchend", e => {
  const start = tapStart;
  tapStart = null;
  if (!start) return;
  const t = e.changedTouches[0];
  if (Math.abs(t.clientX - start.x) + Math.abs(t.clientY - start.y) > 10) return;   // that was a scroll
  const active = document.activeElement;
  if (!isTyping(active)) return;
  if (e.target.closest && e.target.closest("input, textarea, select, button, label, a")) return;
  active.blur();
}, { passive: true });

// Keep the quote when iPhone puts the app away (it may be closed in the background).
document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") saveDraftNow(); });
window.addEventListener("pagehide", saveDraftNow);
// Another tab/window changed the history
window.addEventListener("storage", e => { if (e.key === HISTORY_KEY && !$("historyView").hidden) renderHistory(); });

/* ================= START ================= */
if (!restoreDraft()) { addLine({}, { quiet: true }); setDeal("sale"); }
recalc();

if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
if ("serviceWorker" in navigator && location.protocol !== "file:") {
  window.addEventListener("load", () => navigator.serviceWorker.register("sw.js").catch(() => {}));
}
