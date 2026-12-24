import 'dart:convert';

import '../../l10n/lan_strings.dart';

/// صفحة المنيو المحلية للزبون (HTML/CSS/JS بدون أي اعتماد خارجي أو CDN).
/// تعمل كاملة على شبكة محلية بدون إنترنت، RTL افتراضياً مع تبديل عربي/إنجليزي.
String buildMenuHtml({
  required String storeName,
  required String token,
  int? tableId,
  String? tableName,
}) {
  final safeStore = _escapeHtml(storeName);
  final safeStoreJs = _escapeJs(storeName);
  final safeTableJs = _escapeJs(tableName ?? '');
  final safeToken = _escapeJs(token);
  final tableValue = tableId?.toString() ?? 'null';
  final i18nJson = _escapeScriptJson(jsonEncode(<String, Map<String, String>>{
    'ar': _menuStrings(english: false),
    'en': _menuStrings(english: true),
  }));
  const template = r'''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#0f766e">
<title>__STORE__</title>
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
:root{
  --brand:#0f766e;
  --brand-2:#115e59;
  --brand-soft:#ccfbf1;
  --accent:#f59e0b;
  --accent-soft:#fef3c7;
  --bg:#f5f3ee;
  --card:#ffffff;
  --ink:#1f2937;
  --muted:#6b7280;
  --line:#e7e5e4;
  --radius:18px;
  --shadow:0 6px 20px rgba(15,23,42,.08);
}
html{scroll-behavior:smooth}
body{margin:0;font-family:'Cairo','Segoe UI',Tahoma,Arial,sans-serif;background:var(--bg);color:var(--ink);line-height:1.4}
button{font-family:inherit;cursor:pointer;border:0;background:none;color:inherit}
.hidden{display:none!important}
.no-scroll{overflow:hidden}
.topwrap{position:sticky;top:0;z-index:30}
header.top{background:linear-gradient(135deg,var(--brand),var(--brand-2));color:#fff;padding:12px 14px;display:flex;align-items:center;justify-content:space-between;gap:10px}
.brand{display:flex;align-items:center;gap:10px;min-width:0}
.logo{width:42px;height:42px;border-radius:14px;background:rgba(255,255,255,.18);display:flex;align-items:center;justify-content:center;flex-shrink:0}
.brand-text{min-width:0}
.brand-text h1{margin:0;font-size:17px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sub{margin-top:3px;display:flex;align-items:center;gap:6px;flex-wrap:wrap}
.table-pill{display:inline-block;background:rgba(255,255,255,.2);color:#fff;border-radius:999px;padding:2px 10px;font-size:12px}
.lang-btn{width:40px;height:40px;border-radius:12px;background:rgba(255,255,255,.18);color:#fff;font-weight:700;font-size:13px;flex-shrink:0}
.chips{display:flex;gap:8px;overflow-x:auto;padding:10px 12px;background:#fff;border-bottom:1px solid var(--line);scrollbar-width:none;-webkit-overflow-scrolling:touch}
.chips::-webkit-scrollbar{display:none}
.chip{white-space:nowrap;padding:8px 14px;border-radius:999px;background:#f1f5f9;color:#475569;font-size:13px;font-weight:600;flex-shrink:0}
.chip.active{background:var(--brand);color:#fff;box-shadow:0 4px 12px rgba(15,118,110,.3)}
main{max-width:960px;margin:0 auto;padding:12px 12px 120px}
.state{text-align:center;padding:36px 16px;color:var(--muted);font-size:14px}
.state p{margin:0 0 12px}
.active-order-btn{width:100%;display:flex;align-items:center;gap:8px;background:var(--accent-soft);color:#92400e;border:1px solid #fde68a;border-radius:14px;padding:10px 12px;font-size:13px;font-weight:600;margin-bottom:10px;text-align:start}
.active-order-btn .go{margin-inline-start:auto;color:var(--brand);font-weight:700}
.dot{width:8px;height:8px;border-radius:50%;background:var(--accent);animation:pulse 1.4s infinite;flex-shrink:0}
.cat{margin-top:14px;scroll-margin-top:122px}
.cat-title{margin:0 0 10px;font-size:16px;font-weight:700;color:var(--ink);display:flex;align-items:center;gap:8px}
.cat-title::before{content:'';width:4px;height:18px;border-radius:4px;background:var(--accent)}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(155px,1fr));gap:12px}
.card{background:var(--card);border-radius:var(--radius);overflow:hidden;box-shadow:var(--shadow);display:flex;flex-direction:column;border:1px solid rgba(15,23,42,.04)}
.thumbwrap{position:relative;width:100%;padding-top:68%;background:#eef2f1;overflow:hidden}
.thumb{position:absolute;top:0;left:0;width:100%;height:100%;object-fit:cover;display:block}
.thumbph{position:absolute;top:0;left:0;width:100%;height:100%;display:flex;align-items:center;justify-content:center;font-size:30px;font-weight:700;color:var(--brand);background:linear-gradient(135deg,var(--brand-soft),#f0fdfa)}
.thumbwrap:not(.noimg) .thumbph{display:none}
.cardbody{padding:10px 12px 12px;display:flex;flex-direction:column;flex:1;gap:4px}
.pname{margin:0;font-size:14px;font-weight:700;line-height:1.35;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.pdesc{margin:0;font-size:12px;color:var(--muted);line-height:1.4;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;flex:1}
.prow{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:6px}
.price{font-weight:700;color:var(--brand);font-size:14px;white-space:nowrap}
.price .unit{font-weight:400;color:var(--muted);font-size:11px;margin-inline-start:3px}
.btn-add{background:var(--brand);color:#fff;border-radius:10px;padding:7px 12px;font-size:12px;font-weight:700;white-space:nowrap}
.stepper{display:flex;align-items:center;gap:2px;background:var(--brand-soft);border-radius:999px;padding:2px}
.stepper.small{padding:1px}
.step-btn{width:28px;height:28px;border-radius:50%;background:#fff;color:var(--brand);font-size:16px;font-weight:700;display:flex;align-items:center;justify-content:center;box-shadow:0 1px 3px rgba(0,0,0,.08)}
.stepper.small .step-btn{width:24px;height:24px;font-size:14px}
.step-val{min-width:20px;text-align:center;font-size:13px;font-weight:700;color:var(--brand)}
.cartbar{position:fixed;left:50%;transform:translateX(-50%);width:calc(100% - 24px);max-width:936px;bottom:calc(12px + env(safe-area-inset-bottom,0px));background:var(--brand);color:#fff;border-radius:18px;padding:10px 12px;display:flex;align-items:center;justify-content:space-between;gap:10px;box-shadow:0 12px 30px rgba(15,118,110,.35);z-index:25;animation:slideUp .22s ease}
.cartbar-info{display:flex;align-items:center;gap:10px}
.cart-badge{width:34px;height:34px;border-radius:12px;background:var(--accent);color:#fff;display:flex;align-items:center;justify-content:center;font-weight:700;font-size:14px}
.cartbar-label{font-size:11px;opacity:.85}
.cartbar-total{font-size:15px;font-weight:700}
.cartbar-btn{background:#fff;color:var(--brand);border-radius:12px;padding:10px 16px;font-weight:700;font-size:13px}
@keyframes slideUp{from{transform:translate(-50%,20px);opacity:0}to{transform:translate(-50%,0);opacity:1}}
.modal{position:fixed;top:0;right:0;bottom:0;left:0;z-index:40;display:none}
.modal.open{display:block}
.modal-backdrop{position:absolute;top:0;right:0;bottom:0;left:0;background:rgba(15,23,42,.5)}
.sheet{position:absolute;bottom:0;left:50%;transform:translateX(-50%);width:100%;max-width:680px;max-height:88vh;overflow-y:auto;background:#fff;border-radius:22px 22px 0 0;padding:10px 16px calc(18px + env(safe-area-inset-bottom,0px));box-shadow:0 -10px 40px rgba(0,0,0,.2);animation:sheetUp .25s ease}
@keyframes sheetUp{from{transform:translate(-50%,40px);opacity:.5}to{transform:translate(-50%,0);opacity:1}}
.sheet-handle{width:44px;height:4px;border-radius:4px;background:#e2e8f0;margin:2px auto 10px}
.sheet-head{display:flex;align-items:center;justify-content:space-between;margin-bottom:8px}
.sheet-head h2{margin:0;font-size:17px}
.icon-btn{width:34px;height:34px;border-radius:50%;background:#f1f5f9;display:flex;align-items:center;justify-content:center;font-size:14px;color:#475569}
.cline{display:flex;align-items:center;gap:10px;padding:10px 0;border-bottom:1px dashed var(--line)}
.cline-img{width:46px;height:46px;border-radius:12px;object-fit:cover;flex-shrink:0;background:#eef2f1}
.cline-img.ph{display:flex;align-items:center;justify-content:center;font-weight:700;color:var(--brand);background:var(--brand-soft)}
.cline-info{flex:1;min-width:0}
.cline-name{font-size:13px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.cline-meta{font-size:11px;color:var(--muted);margin-top:2px}
.empty-cart{padding:24px 0;text-align:center;color:var(--muted);font-size:13px}
.field-label{font-size:12px;font-weight:700;color:#475569;margin:14px 0 6px}
.seg{display:flex;gap:6px;background:#f1f5f9;border-radius:12px;padding:4px}
.seg-btn{flex:1;padding:8px 6px;border-radius:9px;font-size:12px;font-weight:700;color:#64748b}
.seg-btn.active{background:#fff;color:var(--brand);box-shadow:0 2px 6px rgba(0,0,0,.08)}
.field{width:100%;padding:11px 12px;border:1px solid var(--line);border-radius:12px;font-family:inherit;font-size:14px;margin-top:8px;background:#fff;color:var(--ink)}
.field:focus{outline:2px solid var(--brand-soft);border-color:var(--brand)}
.sheet-total{display:flex;align-items:center;justify-content:space-between;margin-top:14px;font-size:14px;font-weight:700}
.btn-main{display:block;width:100%;background:var(--brand);color:#fff;border-radius:14px;padding:13px;font-size:15px;font-weight:700;margin-top:12px;text-align:center}
.btn-main:disabled{opacity:.6}
.btn-ghost{background:#f1f5f9;color:#334155;border-radius:14px;padding:12px;font-size:14px;font-weight:700}
.btn-ghost.full{display:block;width:100%;margin-top:10px}
.view{animation:fadeIn .2s ease}
@keyframes fadeIn{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}
.confirm-card,.track-card{background:#fff;border-radius:22px;padding:22px 18px;box-shadow:var(--shadow);max-width:520px;margin:8px auto 0;text-align:center}
.check-circle{width:70px;height:70px;border-radius:50%;background:var(--brand-soft);color:var(--brand);display:flex;align-items:center;justify-content:center;margin:4px auto 12px;animation:pop .35s ease}
@keyframes pop{0%{transform:scale(.5);opacity:0}70%{transform:scale(1.08)}100%{transform:scale(1);opacity:1}}
.confirm-title{margin:0 0 6px;font-size:20px}
.confirm-hint{margin:0;color:var(--muted);font-size:13px}
.order-no{background:var(--bg);border:1px dashed #cbd5e1;border-radius:16px;padding:12px;margin:16px 0}
.mini-title{font-size:11px;color:var(--muted);margin-bottom:2px}
.order-no-val{font-size:20px;font-weight:800;color:var(--brand);letter-spacing:.4px;direction:ltr;word-break:break-all}
.confirm-meta{display:flex;justify-content:space-between;align-items:center;font-size:13px;color:#475569;padding:0 4px;margin-bottom:10px}
.confirm-items{text-align:start;border-top:1px solid var(--line);margin-top:10px;padding-top:10px}
.confirm-item{display:flex;justify-content:space-between;font-size:13px;padding:4px 0;color:#334155}
.track-card{text-align:start}
.track-top{display:flex;align-items:center;justify-content:space-between;margin-bottom:10px}
.track-title{font-size:16px;font-weight:700}
.back-btn{width:34px;height:34px;border-radius:50%;background:#f1f5f9;display:flex;align-items:center;justify-content:center}
html[dir="rtl"] .back-btn svg{transform:scaleX(-1)}
.track-order{text-align:center;background:var(--bg);border-radius:16px;padding:12px;border:1px dashed #cbd5e1}
.track-status-row{display:flex;align-items:center;justify-content:space-between;margin:12px 2px}
.status-badge{padding:4px 12px;border-radius:999px;font-size:12px;font-weight:700;background:#e2e8f0;color:#475569}
.status-badge.new{background:#dbeafe;color:#1d4ed8}
.status-badge.preparing{background:#fef3c7;color:#b45309}
.status-badge.ready{background:#dcfce7;color:#15803d}
.status-badge.served{background:#e2e8f0;color:#475569}
.status-badge.cancelled{background:#fee2e2;color:#b91c1c}
.track-banner{border-radius:12px;padding:10px;font-size:13px;font-weight:600;margin:8px 0;text-align:center}
.track-banner.danger{background:#fee2e2;color:#b91c1c}
.track-banner.success{background:#dcfce7;color:#15803d}
.timeline{margin:16px 4px 6px}
.tl-step{display:flex;align-items:center;gap:12px;position:relative}
.tl-marker{width:30px;height:30px;border-radius:50%;background:#f1f5f9;color:#94a3b8;border:2px solid #e2e8f0;display:flex;align-items:center;justify-content:center;font-size:12px;font-weight:700;flex-shrink:0;z-index:1}
.tl-step.done .tl-marker{background:var(--brand);border-color:var(--brand);color:#fff}
.tl-step.active .tl-marker{background:#fff;border-color:var(--brand);color:var(--brand);box-shadow:0 0 0 4px var(--brand-soft);animation:pulse 1.5s infinite}
.tl-step.cancelled .tl-marker{background:#fee2e2;border-color:#fecaca;color:#b91c1c}
.tl-label{font-size:14px;font-weight:600;color:#94a3b8}
.tl-step.done .tl-label,.tl-step.active .tl-label{color:var(--ink)}
.tl-line{width:2px;height:22px;background:#e2e8f0;margin-inline-start:14px}
.tl-line.done{background:var(--brand)}
.track-note{text-align:center;font-size:12px;color:var(--muted);margin-top:14px}
@keyframes pulse{0%{box-shadow:0 0 0 0 rgba(15,118,110,.35)}70%{box-shadow:0 0 0 8px rgba(15,118,110,0)}100%{box-shadow:0 0 0 0 rgba(15,118,110,0)}}
.toast{position:fixed;left:50%;bottom:90px;transform:translate(-50%,10px);background:#111827;color:#fff;padding:10px 16px;border-radius:12px;font-size:13px;opacity:0;pointer-events:none;transition:all .2s ease;z-index:60;max-width:90%;text-align:center}
.toast.show{opacity:1;transform:translate(-50%,0)}
@media (max-width:420px){
  .grid{grid-template-columns:repeat(auto-fill,minmax(145px,1fr));gap:10px}
  .brand-text h1{font-size:15px}
  main{padding:10px 10px 120px}
}
</style>
</head>
<body>
<div class="topwrap" id="topwrap">
  <header class="top">
    <div class="brand">
      <div class="logo"><svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9l1.5-5h15L21 9"/><path d="M4 9h16v10a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V9z"/><path d="M9 20v-5h6v5"/></svg></div>
      <div class="brand-text">
        <h1>__STORE__</h1>
        <div class="sub"><span class="table-pill hidden" id="tbl"></span></div>
      </div>
    </div>
    <button type="button" class="lang-btn" id="langToggle" aria-label="Language">EN</button>
  </header>
  <nav class="chips hidden" id="chips"></nav>
</div>
<main>
  <section id="menuView">
    <div id="activeOrder" class="hidden"></div>
    <div id="menu" class="menu-area"><div class="state"></div></div>
  </section>
  <section id="confirmView" class="view hidden"></section>
  <section id="trackView" class="view hidden"></section>
</main>
<div class="cartbar hidden" id="cartBar">
  <div class="cartbar-info">
    <span class="cart-badge" id="cartCount">0</span>
    <div>
      <div class="cartbar-label" data-i18n="lan_cart_title"></div>
      <div class="cartbar-total" id="cartTotal">0</div>
    </div>
  </div>
  <button type="button" class="cartbar-btn" id="openCart" data-i18n="lan_view_cart"></button>
</div>
<div class="modal" id="cartModal">
  <div class="modal-backdrop" onclick="closeCart()"></div>
  <div class="sheet">
    <div class="sheet-handle"></div>
    <div class="sheet-head">
      <h2 data-i18n="lan_cart_title"></h2>
      <button type="button" class="icon-btn" onclick="closeCart()" aria-label="close">✕</button>
    </div>
    <div id="cartLines"></div>
    <div id="orderForm">
      <div class="field-label" data-i18n="lan_order_type"></div>
      <div class="seg" id="orderTypeSeg"></div>
      <input id="custName" class="field" type="text" data-i18n-ph="lan_your_name" autocomplete="name">
      <textarea id="orderNotes" class="field" rows="2" data-i18n-ph="lan_notes"></textarea>
      <div class="sheet-total"><span data-i18n="lan_order_total"></span><b id="cartTotal2">0</b></div>
      <button type="button" class="btn-main" id="submitOrder"></button>
    </div>
  </div>
</div>
<div id="toast" class="toast"></div>
<script>
var STORE_NAME = '__STORE_JS__';
var TABLE_NAME = '__TABLENAME_JS__';
var TOKEN = '__TOKEN__';
var TABLE_ID = __TABLE__;
var I18N = __I18N__;

var lang = 'ar';
var cart = {};
var products = {};
var categories = [];
var menuLoaded = false;
var menuError = false;
var orderType = TABLE_ID == null ? 'takeaway' : 'dine_in';
var currentOrder = null;
var lastOrderItems = [];
var currentView = 'menu';
var pollTimer = null;
var submitting = false;
var toastTimer = null;

function t(key){
  var pack = I18N[lang] || I18N.ar || {};
  if (pack[key] != null) return pack[key];
  var fallback = I18N.ar || {};
  return fallback[key] != null ? fallback[key] : key;
}
function $(id){ return document.getElementById(id); }
function esc(s){
  return String(s == null ? '' : s).replace(/[&<>"']/g, function(c){
    return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];
  });
}
function fmt(n){
  var v = Number(n || 0);
  return (isFinite(v) ? v : 0).toFixed(2);
}
function api(url){ return url + (url.indexOf('?') >= 0 ? '&' : '?') + 'k=' + encodeURIComponent(TOKEN); }
function storageGet(key){ try { return window.localStorage.getItem(key); } catch(e){ return null; } }
function storageSet(key, value){
  try {
    if (value == null) window.localStorage.removeItem(key);
    else window.localStorage.setItem(key, value);
  } catch(e){}
}

function toggleLang(){
  lang = lang === 'ar' ? 'en' : 'ar';
  storageSet('lan_menu_lang', lang);
  applyLanguage();
}
function applyLanguage(){
  document.documentElement.lang = lang;
  document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
  document.title = STORE_NAME + ' - ' + t('lan_table_menu');
  var nodes = document.querySelectorAll('[data-i18n]');
  for (var i = 0; i < nodes.length; i++) {
    nodes[i].textContent = t(nodes[i].getAttribute('data-i18n'));
  }
  var phs = document.querySelectorAll('[data-i18n-ph]');
  for (var j = 0; j < phs.length; j++) {
    phs[j].setAttribute('placeholder', t(phs[j].getAttribute('data-i18n-ph')));
  }
  $('langToggle').textContent = lang === 'ar' ? 'EN' : 'ع';
  $('langToggle').setAttribute('aria-label', lang === 'ar' ? 'English' : 'العربية');
  updateTablePill();
  renderChips();
  renderMenu();
  renderOrderType();
  renderCart();
  renderActiveOrder();
  if (currentView === 'confirm') renderConfirm();
  if (currentView === 'track') renderTrack();
}

function updateTablePill(){
  var tbl = $('tbl');
  if (!tbl) return;
  if (TABLE_ID == null) { tbl.classList.add('hidden'); return; }
  var name = TABLE_NAME || String(TABLE_ID);
  if (!name) { tbl.classList.add('hidden'); return; }
  tbl.classList.remove('hidden');
  tbl.textContent = t('lan_table_label') + ' ' + name;
}

function renderChips(){
  var box = $('chips');
  if (!box) return;
  if (!menuLoaded || !categories.length) {
    box.innerHTML = '';
    box.classList.add('hidden');
    return;
  }
  box.classList.remove('hidden');
  var html = '<button type="button" class="chip active" data-cat="0" onclick="scrollToCat(0)">' + esc(t('lan_all_categories')) + '</button>';
  categories.forEach(function(cat, idx){
    html += '<button type="button" class="chip" data-cat="' + (idx + 1) + '" onclick="scrollToCat(' + (idx + 1) + ')">' + esc(cat.name) + '</button>';
  });
  box.innerHTML = html;
}
function scrollToCat(index){
  setActiveChip(index);
  if (index === 0) {
    try { window.scrollTo({top: 0, behavior: 'smooth'}); } catch(e){ window.scrollTo(0, 0); }
    return;
  }
  var el = $('cat-' + (index - 1));
  if (el && el.scrollIntoView) {
    try { el.scrollIntoView({behavior: 'smooth', block: 'start'}); } catch(e){ el.scrollIntoView(); }
  }
}
function setActiveChip(index){
  var chips = document.querySelectorAll('#chips .chip');
  for (var i = 0; i < chips.length; i++) {
    if (i === index) chips[i].classList.add('active');
    else chips[i].classList.remove('active');
  }
}
var scrollTicking = false;
window.addEventListener('scroll', function(){
  if (currentView !== 'menu' || !menuLoaded || !categories.length) return;
  if (scrollTicking) return;
  scrollTicking = true;
  window.setTimeout(function(){
    scrollTicking = false;
    var topwrap = $('topwrap');
    var offset = (topwrap ? topwrap.offsetHeight : 100) + 30;
    var active = 0;
    for (var i = 0; i < categories.length; i++) {
      var el = $('cat-' + i);
      if (el && el.getBoundingClientRect().top <= offset) active = i + 1;
    }
    setActiveChip(active);
  }, 80);
}, false);

function renderMenu(){
  var box = $('menu');
  if (!box) return;
  if (!menuLoaded) {
    if (menuError) {
      box.innerHTML = '<div class="state"><p>' + esc(t('lan_menu_load_failed')) + '</p>' +
        '<button type="button" class="btn-ghost" onclick="loadMenu()">' + esc(t('lan_refresh')) + '</button></div>';
    } else {
      box.innerHTML = '<div class="state">' + esc(t('lan_menu_loading')) + '</div>';
    }
    return;
  }
  if (!categories.length) {
    box.innerHTML = '<div class="state">' + esc(t('lan_menu_empty')) + '</div>';
    return;
  }
  var html = '';
  categories.forEach(function(cat, idx){
    html += '<section class="cat" id="cat-' + idx + '">';
    html += '<h2 class="cat-title">' + esc(cat.name) + '</h2>';
    html += '<div class="grid">';
    (cat.items || []).forEach(function(item){
      var id = String(item.id);
      products[id] = item;
      var img = '';
      if (item.image) {
        img = '<img class="thumb" src="' + esc(item.image) + '" alt="' + esc(item.name) + '" loading="lazy" onerror="this.parentNode.classList.add(\'noimg\');this.style.display=\'none\'">';
      }
      html += '<article class="card">';
      html += '<div class="thumbwrap' + (item.image ? '' : ' noimg') + '">' + img +
        '<span class="thumbph">' + esc(String(item.name || '?').charAt(0)) + '</span></div>';
      html += '<div class="cardbody">';
      html += '<h3 class="pname">' + esc(item.name) + '</h3>';
      if (item.description) html += '<p class="pdesc">' + esc(item.description) + '</p>';
      html += '<div class="prow"><div class="price">' + fmt(item.price) +
        '<span class="unit">' + esc(item.unit || '') + '</span></div>';
      html += '<div class="pact" id="act-' + esc(id) + '"></div></div>';
      html += '</div></article>';
    });
    html += '</div></section>';
  });
  box.innerHTML = html;
  syncAllActions();
}

function loadCart(){
  var raw = storageGet('lan_menu_cart');
  if (!raw) return;
  try {
    var parsed = JSON.parse(raw);
    if (parsed && typeof parsed === 'object') {
      Object.keys(parsed).forEach(function(k){
        var q = parseInt(parsed[k], 10);
        if (q > 0) cart[String(k)] = q;
      });
    }
  } catch(e){}
}
function saveCart(){ storageSet('lan_menu_cart', JSON.stringify(cart)); }
function cartEntries(){
  var entries = [];
  Object.keys(cart).forEach(function(k){
    var p = products[k];
    if (!p) return;
    var q = cart[k] || 0;
    if (q > 0) entries.push({id: k, qty: q, name: p.name, price: Number(p.price) || 0, unit: p.unit || '', image: p.image || ''});
  });
  return entries;
}
function cartTotals(){
  var count = 0, total = 0;
  cartEntries().forEach(function(e){ count += e.qty; total += e.qty * e.price; });
  return {count: count, total: total};
}
function updateAction(id){
  var el = $('act-' + id);
  if (!el) return;
  var nid = parseInt(id, 10);
  if (isNaN(nid)) return;
  var q = cart[String(id)] || 0;
  if (q <= 0) {
    el.innerHTML = '<button type="button" class="btn-add" onclick="addItem(' + nid + ')">' + esc(t('lan_add')) + '</button>';
  } else {
    el.innerHTML = '<div class="stepper"><button type="button" class="step-btn" onclick="changeQty(' + nid + ',-1)">−</button>' +
      '<span class="step-val">' + q + '</span>' +
      '<button type="button" class="step-btn" onclick="changeQty(' + nid + ',1)">+</button></div>';
  }
}
function syncAllActions(){
  Object.keys(products).forEach(function(id){ updateAction(id); });
}
function addItem(id){ cart[String(id)] = (cart[String(id)] || 0) + 1; afterCartChange(String(id)); }
function changeQty(id, delta){
  var key = String(id);
  var next = (cart[key] || 0) + delta;
  if (next <= 0) delete cart[key];
  else cart[key] = next;
  afterCartChange(key);
}
function afterCartChange(id){
  saveCart();
  updateAction(id);
  renderCart();
  renderActiveOrder();
}

function renderOrderType(){
  var seg = $('orderTypeSeg');
  if (!seg) return;
  if (TABLE_ID == null && orderType === 'dine_in') orderType = 'takeaway';
  var types = ['dine_in', 'takeaway', 'delivery'];
  var labels = {dine_in: 'lan_order_dine_in', takeaway: 'lan_order_takeaway', delivery: 'lan_order_delivery'};
  var html = '';
  types.forEach(function(type){
    if (type === 'dine_in' && TABLE_ID == null) return;
    html += '<button type="button" class="seg-btn' + (orderType === type ? ' active' : '') +
      '" onclick="setOrderType(\'' + type + '\')">' + esc(t(labels[type])) + '</button>';
  });
  seg.innerHTML = html;
}
function setOrderType(type){ orderType = type; renderOrderType(); }

function renderCart(){
  var totals = cartTotals();
  var entries = cartEntries();
  $('cartCount').textContent = totals.count;
  $('cartTotal').textContent = fmt(totals.total);
  $('cartTotal2').textContent = fmt(totals.total);
  var bar = $('cartBar');
  if (totals.count > 0 && currentView === 'menu') bar.classList.remove('hidden');
  else bar.classList.add('hidden');
  var lines = $('cartLines');
  var form = $('orderForm');
  if (!lines) return;
  if (!entries.length) {
    lines.innerHTML = '<div class="empty-cart">' + esc(t('lan_cart_empty')) + '</div>';
    if (form) form.classList.add('hidden');
    return;
  }
  if (form) form.classList.remove('hidden');
  var html = '';
  entries.forEach(function(e){
    var thumb = e.image
      ? '<img class="cline-img" src="' + esc(e.image) + '" alt="">'
      : '<div class="cline-img ph">' + esc(String(e.name || '?').charAt(0)) + '</div>';
    var nid = parseInt(e.id, 10);
    html += '<div class="cline">' + thumb +
      '<div class="cline-info"><div class="cline-name">' + esc(e.name) + '</div>' +
      '<div class="cline-meta">' + fmt(e.price) + ' × ' + e.qty + ' = <b>' + fmt(e.price * e.qty) + '</b></div></div>' +
      '<div class="stepper small"><button type="button" class="step-btn" onclick="changeQty(' + nid + ',-1)">−</button>' +
      '<span class="step-val">' + e.qty + '</span>' +
      '<button type="button" class="step-btn" onclick="changeQty(' + nid + ',1)">+</button></div></div>';
  });
  lines.innerHTML = html;
  var submitBtn = $('submitOrder');
  if (submitBtn) {
    submitBtn.disabled = submitting;
    submitBtn.innerHTML = submitting
      ? esc(t('lan_menu_loading'))
      : esc(t('lan_submit_order')) + ' <span class="sep">•</span> ' + fmt(totals.total);
  }
}

function openCart(){
  $('cartModal').classList.add('open');
  document.body.classList.add('no-scroll');
}
function closeCart(){
  $('cartModal').classList.remove('open');
  document.body.classList.remove('no-scroll');
}

function saveCurrentOrder(){
  if (!currentOrder) { storageSet('lan_menu_order', null); return; }
  storageSet('lan_menu_order', JSON.stringify(currentOrder));
}
function loadCurrentOrder(){
  var raw = storageGet('lan_menu_order');
  if (!raw) return null;
  try {
    var parsed = JSON.parse(raw);
    if (parsed && parsed.id != null) return parsed;
  } catch(e){}
  return null;
}

function setView(view){
  currentView = view;
  $('menuView').classList.toggle('hidden', view !== 'menu');
  $('confirmView').classList.toggle('hidden', view !== 'confirm');
  $('trackView').classList.toggle('hidden', view !== 'track');
  var showBar = view === 'menu' && cartTotals().count > 0;
  $('cartBar').classList.toggle('hidden', !showBar);
  if (view !== 'menu') { window.scrollTo(0, 0); }
}

function statusLabel(s){
  var map = {new: 'lan_status_new', preparing: 'lan_status_preparing', ready: 'lan_status_ready', served: 'lan_status_served', cancelled: 'lan_status_cancelled'};
  return t(map[s] || 'lan_status_new');
}

function submitOrder(){
  if (submitting) return;
  var entries = cartEntries();
  if (!entries.length) return;
  var body = {
    tableId: TABLE_ID,
    orderType: orderType,
    customerName: ($('custName') && $('custName').value) || '',
    notes: ($('orderNotes') && $('orderNotes').value) || '',
    items: entries.map(function(e){ return {productId: parseInt(e.id, 10), quantity: e.qty}; })
  };
  submitting = true;
  renderCart();
  var submitBtn = $('submitOrder');
  if (submitBtn) submitBtn.disabled = true;
  fetch(api('/api/orders'), {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(body)})
    .then(function(r){ if (!r.ok) throw new Error('failed'); return r.json(); })
    .then(function(order){
      submitting = false;
      lastOrderItems = entries.map(function(e){ return {name: e.name, qty: e.qty, price: e.price}; });
      currentOrder = {
        id: order.id,
        invoiceNumber: order.invoiceNumber,
        status: order.status || 'new',
        total: order.total != null ? order.total : 0,
        orderType: order.orderType || body.orderType,
        createdAt: order.createdAt || new Date().toISOString(),
        items: lastOrderItems
      };
      saveCurrentOrder();
      cart = {};
      saveCart();
      if ($('custName')) $('custName').value = '';
      if ($('orderNotes')) $('orderNotes').value = '';
      closeCart();
      syncAllActions();
      renderCart();
      showConfirm();
      renderActiveOrder();
    })
    .catch(function(){
      submitting = false;
      renderCart();
      showToast(t('lan_order_submit_failed'));
    });
}

function showConfirm(){
  stopPolling();
  setView('confirm');
  renderConfirm();
}
function renderConfirm(){
  var box = $('confirmView');
  if (!box) return;
  if (!currentOrder) { box.innerHTML = ''; return; }
  var o = currentOrder;
  var typeKey = o.orderType === 'takeaway' ? 'lan_order_takeaway' : (o.orderType === 'delivery' ? 'lan_order_delivery' : 'lan_order_dine_in');
  var items = o.items || lastOrderItems || [];
  var itemsHtml = '';
  if (items.length) {
    itemsHtml = '<div class="confirm-items"><div class="mini-title">' + esc(t('lan_order_items')) + '</div>';
    items.forEach(function(it){
      itemsHtml += '<div class="confirm-item"><span>' + esc(it.name) + ' <b>× ' + it.qty + '</b></span>' +
        '<span>' + fmt((Number(it.price) || 0) * it.qty) + '</span></div>';
    });
    itemsHtml += '</div>';
  }
  box.innerHTML =
    '<div class="confirm-card">' +
      '<div class="check-circle"><svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M20 6L9 17l-5-5"/></svg></div>' +
      '<h2 class="confirm-title">' + esc(t('lan_order_confirmed')) + '</h2>' +
      '<p class="confirm-hint">' + esc(t('lan_order_confirmed_hint')) + '</p>' +
      '<div class="order-no"><div class="mini-title">' + esc(t('lan_order_number')) + '</div>' +
        '<div class="order-no-val">' + esc(o.invoiceNumber) + '</div></div>' +
      '<div class="confirm-meta"><span>' + esc(t('lan_order_total')) + ': <b>' + fmt(o.total) + '</b></span>' +
        '<span>' + esc(t(typeKey)) + '</span></div>' +
      itemsHtml +
      '<button type="button" class="btn-main" onclick="showTrack()">' + esc(t('lan_track_order')) + '</button>' +
      '<button type="button" class="btn-ghost full" onclick="backToMenu()">' + esc(t('lan_back_to_menu')) + '</button>' +
    '</div>';
}

var statusOrder = ['new', 'preparing', 'ready', 'served'];
function showTrack(){
  setView('track');
  renderTrack();
  renderActiveOrder();
  startPolling();
}
function renderTrack(){
  var box = $('trackView');
  if (!box) return;
  if (!currentOrder) { box.innerHTML = ''; return; }
  var o = currentOrder;
  var status = o.status || 'new';
  var idx = statusOrder.indexOf(status);
  var isCancelled = status === 'cancelled';
  var stepsHtml = '<div class="timeline">';
  statusOrder.forEach(function(step, i){
    var cls = 'tl-step';
    if (isCancelled) cls += ' cancelled';
    else if (i < idx) cls += ' done';
    else if (i === idx) cls += ' active';
    var marker = (i < idx && !isCancelled)
      ? '<svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M20 6L9 17l-5-5"/></svg>'
      : String(i + 1);
    stepsHtml += '<div class="' + cls + '"><div class="tl-marker">' + marker + '</div>' +
      '<div class="tl-label">' + esc(statusLabel(step)) + '</div></div>';
    if (i < statusOrder.length - 1) {
      stepsHtml += '<div class="tl-line' + ((i < idx && !isCancelled) ? ' done' : '') + '"></div>';
    }
  });
  stepsHtml += '</div>';
  var hint = '';
  if (isCancelled) hint = '<div class="track-banner danger">' + esc(t('lan_order_cancelled_hint')) + '</div>';
  else if (status === 'served') hint = '<div class="track-banner success">' + esc(t('lan_order_served_hint')) + '</div>';
  box.innerHTML =
    '<div class="track-card">' +
      '<div class="track-top"><button type="button" class="back-btn" onclick="backToMenu()">' +
        '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M15 18l-6-6 6-6"/></svg>' +
      '</button><div class="track-title">' + esc(t('lan_order_status_title')) + '</div><div style="width:34px"></div></div>' +
      '<div class="track-order"><div class="mini-title">' + esc(t('lan_order_number')) + '</div>' +
        '<div class="order-no-val">' + esc(o.invoiceNumber) + '</div></div>' +
      '<div class="track-status-row"><span class="status-badge ' + esc(status) + '">' + esc(statusLabel(status)) + '</span>' +
        '<span class="track-total">' + esc(t('lan_order_total')) + ': <b>' + fmt(o.total) + '</b></span></div>' +
      hint + stepsHtml +
      '<div class="track-note">' + esc(t('lan_order_updates_auto')) + '</div>' +
    '</div>';
}

function startPolling(){
  stopPolling();
  if (!currentOrder || currentOrder.id == null) return;
  if (currentOrder.status === 'served' || currentOrder.status === 'cancelled') return;
  pollOrder();
  pollTimer = window.setInterval(pollOrder, 3000);
}
function stopPolling(){
  if (pollTimer) { window.clearInterval(pollTimer); pollTimer = null; }
}
function pollOrder(){
  if (!currentOrder || currentOrder.id == null) return;
  var wantedId = currentOrder.id;
  fetch(api('/api/orders/' + encodeURIComponent(wantedId)))
    .then(function(r){ if (!r.ok) throw new Error('failed'); return r.json(); })
    .then(function(order){
      if (!order || order.id == null) return;
      if (!currentOrder || currentOrder.id !== wantedId) return;
      currentOrder.status = order.status || currentOrder.status;
      if (order.total != null) currentOrder.total = order.total;
      saveCurrentOrder();
      if (currentView === 'track') renderTrack();
      renderActiveOrder();
      if (currentOrder.status === 'served' || currentOrder.status === 'cancelled') stopPolling();
    })
    .catch(function(){});
}

function renderActiveOrder(){
  var box = $('activeOrder');
  if (!box) return;
  if (!currentOrder || currentOrder.status === 'served' || currentOrder.status === 'cancelled' || currentView !== 'menu') {
    box.classList.add('hidden');
    box.innerHTML = '';
    return;
  }
  box.classList.remove('hidden');
  box.innerHTML = '<button type="button" class="active-order-btn" onclick="showTrack()"><span class="dot"></span>' +
    esc(t('lan_order_number')) + ' ' + esc(currentOrder.invoiceNumber) + ' • ' + esc(statusLabel(currentOrder.status)) +
    '<span class="go">' + esc(t('lan_track_order')) + '</span></button>';
}

function backToMenu(){
  stopPolling();
  setView('menu');
  renderActiveOrder();
  renderCart();
}

function showToast(msg){
  var el = $('toast');
  if (!el) return;
  el.textContent = msg;
  el.classList.add('show');
  if (toastTimer) window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(function(){ el.classList.remove('show'); }, 3200);
}

function loadMenu(){
  menuError = false;
  if (!menuLoaded) renderMenu();
  fetch(api('/api/menu?t=' + (TABLE_ID == null ? '' : TABLE_ID)))
    .then(function(r){ return r.json(); })
    .then(function(data){
      if (data && data.tableName && TABLE_ID != null) {
        TABLE_NAME = data.tableName;
        updateTablePill();
      }
      products = {};
      categories = (data && data.categories) || [];
      categories.forEach(function(cat){
        (cat.items || []).forEach(function(item){ products[String(item.id)] = item; });
      });
      Object.keys(cart).forEach(function(k){ if (!products[k]) delete cart[k]; });
      saveCart();
      menuLoaded = true;
      menuError = false;
      renderChips();
      renderMenu();
      renderCart();
    })
    .catch(function(){
      menuLoaded = false;
      menuError = true;
      renderMenu();
    });
}

function init(){
  var savedLang = storageGet('lan_menu_lang');
  if (savedLang === 'en' || savedLang === 'ar') lang = savedLang;
  loadCart();
  currentOrder = loadCurrentOrder();
  applyLanguage();
  renderOrderType();
  renderMenu();
  loadMenu();
  if (currentOrder && currentOrder.status !== 'served' && currentOrder.status !== 'cancelled') {
    showTrack();
  }
}

$('openCart').onclick = openCart;
$('submitOrder').onclick = submitOrder;
$('langToggle').onclick = toggleLang;
window.addEventListener('keydown', function(e){
  if (e && (e.key === 'Escape' || e.keyCode === 27)) closeCart();
});
init();
</script>
</body>
</html>''';
  return template
      .replaceAll('__STORE__', safeStore)
      .replaceAll('__STORE_JS__', safeStoreJs)
      .replaceAll('__TABLENAME_JS__', safeTableJs)
      .replaceAll('__TOKEN__', safeToken)
      .replaceAll('__TABLE__', tableValue)
      .replaceAll('__I18N__', i18nJson);
}

const List<String> _menuStringKeys = <String>[
  'lan_table_menu',
  'lan_table_label',
  'lan_all_categories',
  'lan_menu_loading',
  'lan_menu_empty',
  'lan_menu_load_failed',
  'lan_refresh',
  'lan_add',
  'lan_cart_title',
  'lan_cart_empty',
  'lan_view_cart',
  'lan_order_type',
  'lan_order_dine_in',
  'lan_order_takeaway',
  'lan_order_delivery',
  'lan_your_name',
  'lan_notes',
  'lan_order_total',
  'lan_submit_order',
  'lan_order_confirmed',
  'lan_order_confirmed_hint',
  'lan_order_number',
  'lan_track_order',
  'lan_back_to_menu',
  'lan_order_status_title',
  'lan_status_new',
  'lan_status_preparing',
  'lan_status_ready',
  'lan_status_served',
  'lan_status_cancelled',
  'lan_order_submit_failed',
  'lan_order_cancelled_hint',
  'lan_order_served_hint',
  'lan_order_updates_auto',
  'lan_order_items',
];

Map<String, String> _menuStrings({required bool english}) {
  final pack = lanStringsPack(english: english);
  return <String, String>{
    for (final key in _menuStringKeys) key: pack[key] ?? '',
  };
}

String _escapeHtml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

String _escapeJs(String value) {
  return value
      .replaceAll('\\', '\\\\')
      .replaceAll("'", "\\'")
      .replaceAll('\r', '')
      .replaceAll('\n', '\\n')
      .replaceAll('</', '<\\/');
}

String _escapeScriptJson(String value) {
  return value.replaceAll('</', '<\\/');
}
