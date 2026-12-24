/// صفحة المنيو المحلية للزبون (HTML/CSS/JS بدون أي اعتماد خارجي أو CDN).
/// تعمل كاملة على شبكة محلية بدون إنترنت، بالعربي RTL.
String buildMenuHtml({
  required String storeName,
  required String token,
  int? tableId,
  String? tableName,
}) {
  final safeStore = _escapeHtml(storeName);
  final safeTable = _escapeHtml(tableName ?? '');
  final safeToken = _escapeJs(token);
  final tableValue = tableId?.toString() ?? 'null';
  const template = r'''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>__STORE__ - الطلب</title>
<style>
*{box-sizing:border-box}
body{margin:0;font-family:'Segoe UI',Tahoma,Arial,sans-serif;background:#f6f4ef;color:#1f2937}
header{background:#0f766e;color:#fff;padding:14px 16px;display:flex;justify-content:space-between;align-items:center;position:sticky;top:0;z-index:5}
header h1{font-size:18px;margin:0}
header .tbl{background:rgba(255,255,255,.18);padding:4px 10px;border-radius:999px;font-size:13px}
main{padding:12px 12px 120px;max-width:900px;margin:auto}
.cat-title{margin:18px 0 8px;font-size:15px;color:#0f766e;font-weight:700;border-bottom:2px solid #ccfbf1;padding-bottom:4px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px}
.card{background:#fff;border:1px solid #e5e7eb;border-radius:14px;padding:10px;display:flex;flex-direction:column;gap:6px}
.card .thumb{width:100%;height:110px;object-fit:cover;border-radius:10px;background:#f3f4f6;display:block}
.card h3{margin:0;font-size:14px}
.card .desc{font-size:12px;color:#6b7280;flex:1}
.card .row{display:flex;justify-content:space-between;align-items:center}
.price{font-weight:700;color:#0f766e}
button{border:0;border-radius:10px;padding:8px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.btn-add{background:#0f766e;color:#fff}
.btn-main{background:#0f766e;color:#fff;width:100%;padding:12px;font-size:15px;font-weight:700}
.btn-ghost{background:#e5e7eb;color:#111827}
.bar{position:fixed;bottom:0;right:0;left:0;background:#fff;border-top:1px solid #e5e7eb;padding:10px 12px;display:flex;gap:10px;align-items:center;z-index:6}
.bar .sum{flex:1;font-size:14px}
.cart-line{display:flex;justify-content:space-between;align-items:center;padding:6px 0;border-bottom:1px dashed #e5e7eb;font-size:13px}
.qty{display:flex;align-items:center;gap:6px}
.qty button{padding:2px 8px;font-size:16px}
input,textarea{width:100%;padding:9px;border:1px solid #d1d5db;border-radius:10px;font-family:inherit;font-size:14px;margin-top:6px}
.muted{color:#6b7280;font-size:12px}
.statusbox{background:#fff;border:1px solid #e5e7eb;border-radius:14px;padding:16px;margin-top:14px;text-align:center}
.steps{display:flex;justify-content:space-between;margin-top:14px;font-size:12px}
.step{flex:1;padding:6px;border-radius:8px;background:#f3f4f6;margin:0 2px;color:#6b7280}
.step.active{background:#0f766e;color:#fff;font-weight:700}
.step.done{background:#ccfbf1;color:#0f766e}
.modal{position:fixed;inset:0;background:rgba(0,0,0,.45);display:none;align-items:flex-end;z-index:10}
.modal.open{display:flex}
.sheet{background:#fff;width:100%;max-height:85vh;overflow:auto;border-radius:18px 18px 0 0;padding:16px;max-width:900px;margin:auto}
</style>
</head>
<body>
<header><h1>__STORE__</h1><div class="tbl" id="tbl">__TABLENAME__</div></header>
<main>
  <div id="menu" class="muted">جاري تحميل المنيو...</div>
  <div id="statusArea"></div>
</main>
<div class="bar">
  <div class="sum">السلة: <b id="cartCount">0</b> • <span id="cartTotal">0</span></div>
  <button class="btn-ghost" id="openCart">عرض السلة</button>
</div>
<div class="modal" id="cartModal">
  <div class="sheet">
    <h3 style="margin-top:0">السلة</h3>
    <div id="cartLines" class="muted">السلة فاضية</div>
    <div id="orderForm">
      <input id="custName" placeholder="اسمك (اختياري)">
      <textarea id="orderNotes" rows="2" placeholder="ملاحظات"></textarea>
      <div style="display:flex;gap:8px;margin-top:10px">
        <button class="btn-ghost" id="closeCart" style="flex:1">إلغاء</button>
        <button class="btn-main" id="submitOrder" style="flex:2">إرسال الطلب</button>
      </div>
    </div>
  </div>
</div>
<script>
var TOKEN = '__TOKEN__';
var TABLE_ID = __TABLE__;
var cart = {};
var products = {};
var currentOrderId = null;
var pollTimer = null;
function api(url){ return url + (url.indexOf('?') >= 0 ? '&' : '?') + 'k=' + encodeURIComponent(TOKEN); }
function fmt(n){ return Number(n).toFixed(2); }
function esc(s){ return String(s == null ? '' : s).replace(/[&<>"']/g, function(c){ return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]; }); }
function loadMenu(){
  fetch(api('/api/menu?t=' + (TABLE_ID == null ? '' : TABLE_ID))).then(function(r){ return r.json(); }).then(function(data){
    if (data.tableName && TABLE_ID != null) { document.getElementById('tbl').textContent = data.tableName; }
    var menu = document.getElementById('menu');
    var cats = data.categories || [];
    if (!cats.length) { menu.innerHTML = '<p class="muted">__EMPTY__</p>'; return; }
    var html = '';
    cats.forEach(function(cat){
      html += '<div class="cat-title">' + esc(cat.name) + '</div><div class="grid">';
      (cat.items || []).forEach(function(item){
        products[String(item.id)] = item;
        var img = item.image ? '<img class="thumb" src="' + esc(item.image) + '" loading="lazy" onerror="this.style.display=\'none\'">' : '';
        html += '<div class="card">' + img + '<h3>' + esc(item.name) + '</h3><div class="desc">' + esc(item.description || '') + '</div>' +
          '<div class="row"><span class="price">' + fmt(item.price) + ' ' + esc(item.unit || '') + '</span>' +
          '<button class="btn-add" onclick="addItem(' + item.id + ')">__ADD__</button></div></div>';
      });
      html += '</div>';
    });
    menu.innerHTML = html;
  }).catch(function(){ document.getElementById('menu').innerHTML = '<p class="muted">تعذر تحميل المنيو</p>'; });
}
function addItem(id){
  var key = String(id);
  cart[key] = (cart[key] || 0) + 1;
  renderCart();
}
function changeQty(id, delta){
  var key = String(id);
  cart[key] = (cart[key] || 0) + delta;
  if (cart[key] <= 0) delete cart[key];
  renderCart();
}
function cartEntries(){ return Object.keys(cart).map(function(k){ var p = products[k] || {name:'?',price:0}; return {id:k, qty:cart[k], name:p.name, price:p.price, unit:p.unit}; }); }
function renderCart(){
  var entries = cartEntries();
  var count = 0, total = 0;
  entries.forEach(function(e){ count += e.qty; total += e.qty * e.price; });
  document.getElementById('cartCount').textContent = count;
  document.getElementById('cartTotal').textContent = fmt(total);
  var lines = document.getElementById('cartLines');
  if (!entries.length) { lines.innerHTML = '<span class="muted">__EMPTYCART__</span>'; return; }
  var html = '';
  entries.forEach(function(e){
    html += '<div class="cart-line"><div><b>' + esc(e.name) + '</b> <span class="muted">' + fmt(e.price) + '</span></div>' +
      '<div class="qty"><button class="btn-ghost" onclick="changeQty(' + e.id + ',-1)">-</button>' + e.qty +
      '<button class="btn-ghost" onclick="changeQty(' + e.id + ',1)">+</button></div></div>';
  });
  lines.innerHTML = html;
}
function statusLabel(s){
  return {new:'__ST_NEW__', preparing:'__ST_PREP__', ready:'__ST_READY__', served:'__ST_SERVED__', cancelled:'__ST_CANCEL__'}[s] || s;
}
function renderStatus(order){
  var steps = ['new','preparing','ready','served'];
  var idx = steps.indexOf(order.status);
  var html = '<div class="statusbox"><div class="muted">__ORDER_NO__</div><h3>' + esc(order.invoiceNumber) + '</h3>' +
    '<div>الحالة: <b>' + esc(statusLabel(order.status)) + '</b></div>' +
    '<div class="steps">';
  steps.forEach(function(s, i){
    var cls = i === idx ? 'step active' : (i < idx ? 'step done' : 'step');
    html += '<div class="' + cls + '">' + esc(statusLabel(s)) + '</div>';
  });
  html += '</div><p class="muted">الإجمالي: ' + fmt(order.total) + '</p></div>';
  document.getElementById('statusArea').innerHTML = html;
}
function pollOrder(){
  if (currentOrderId == null) return;
  fetch(api('/api/orders/' + currentOrderId)).then(function(r){ return r.json(); }).then(function(order){
    if (order && order.id) renderStatus(order);
  }).catch(function(){});
}
function submitOrder(){
  var entries = cartEntries();
  if (!entries.length) { alert('__EMPTYCART__'); return; }
  var body = {
    tableId: TABLE_ID,
    customerName: document.getElementById('custName').value,
    notes: document.getElementById('orderNotes').value,
    items: entries.map(function(e){ return {productId: Number(e.id), quantity: e.qty}; })
  };
  fetch(api('/api/orders'), {method:'POST', headers:{'Content-Type':'application/json'}, body: JSON.stringify(body)})
    .then(function(r){ if (!r.ok) throw new Error('failed'); return r.json(); })
    .then(function(order){
      currentOrderId = order.id;
      cart = {};
      renderCart();
      document.getElementById('cartModal').classList.remove('open');
      renderStatus({id: order.id, invoiceNumber: order.invoiceNumber, status: order.status, total: order.total});
      if (pollTimer) clearInterval(pollTimer);
      pollTimer = setInterval(pollOrder, 3000);
    }).catch(function(){ alert('تعذر إرسال الطلب، حاول تاني'); });
}
document.getElementById('openCart').onclick = function(){ document.getElementById('cartModal').classList.add('open'); };
document.getElementById('closeCart').onclick = function(){ document.getElementById('cartModal').classList.remove('open'); };
document.getElementById('submitOrder').onclick = submitOrder;
loadMenu();
renderCart();
</script>
</body>
</html>''';  
  return template  
      .replaceAll('__STORE__', safeStore)  
      .replaceAll('__TABLENAME__', safeTable.isEmpty ? 'الطلب' : safeTable)  
      .replaceAll('__TOKEN__', safeToken)  
      .replaceAll('__TABLE__', tableValue)  
      .replaceAll('__EMPTY__', 'المنيو فاضي حالياً')  
      .replaceAll('__EMPTYCART__', 'السلة فاضية')  
      .replaceAll('__ADD__', 'إضافة')  
      .replaceAll('__ST_NEW__', 'جديد')  
      .replaceAll('__ST_PREP__', 'قيد التحضير')  
      .replaceAll('__ST_READY__', 'جاهز')  
      .replaceAll('__ST_SERVED__', 'تم التقديم')  
      .replaceAll('__ST_CANCEL__', 'ملغي')  
      .replaceAll('__ORDER_NO__', 'رقم الطلب');
}

String _escapeHtml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}

String _escapeJs(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('</', '<\\/');
}
