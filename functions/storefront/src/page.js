// The public store page. Every value from the shop or the customer is set with
// textContent, never as HTML, and the script runs only with the per-response nonce.
export function renderPage(nonce) {
  return `<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Store</title>
<style>
:root{--bg:#f6f7f9;--card:#fff;--text:#1d2433;--muted:#667085;--accent:#0f766e;--line:#e4e7ec;--danger:#b42318}
@media (prefers-color-scheme:dark){:root{--bg:#0f1218;--card:#181c24;--text:#e8eaef;--muted:#98a2b3;--accent:#2dd4bf;--line:#2a303c;--danger:#f97066}}
*{box-sizing:border-box}body{margin:0;font-family:system-ui,-apple-system,"Segoe UI",Tahoma,sans-serif;background:var(--bg);color:var(--text)}
header{padding:20px 16px 8px;max-width:960px;margin:auto}h1{margin:0 0 4px;font-size:1.5rem}
.muted{color:var(--muted);font-size:.9rem}a{color:var(--accent)}
main{max-width:960px;margin:auto;padding:8px 16px 140px}
.cats{display:flex;gap:8px;overflow-x:auto;padding:8px 0}.cats button{border:1px solid var(--line);background:var(--card);color:var(--text);border-radius:999px;padding:6px 14px;cursor:pointer;white-space:nowrap}
.cats button.on{background:var(--accent);color:#fff;border-color:var(--accent)}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(160px,1fr));gap:12px}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:12px;display:flex;flex-direction:column;gap:6px}
.card img{width:100%;aspect-ratio:1;object-fit:cover;border-radius:10px;background:var(--line)}
.name{font-weight:600}.price{color:var(--accent);font-weight:700}.out{color:var(--danger);font-size:.85rem}
.qty{display:flex;align-items:center;gap:8px;margin-top:auto}.qty button{width:34px;height:34px;border-radius:10px;border:1px solid var(--line);background:var(--bg);color:var(--text);font-size:1.1rem;cursor:pointer}
.bar{position:fixed;inset:auto 0 0 0;background:var(--card);border-top:1px solid var(--line);padding:12px 16px}
.bar .in{max-width:960px;margin:auto;display:flex;align-items:center;gap:12px}
.btn{background:var(--accent);color:#fff;border:0;border-radius:12px;padding:12px 18px;font-size:1rem;cursor:pointer}.btn[disabled]{opacity:.5}
form{display:none;flex-direction:column;gap:10px;max-width:960px;margin:12px auto 0}
input,textarea{width:100%;padding:10px 12px;border-radius:10px;border:1px solid var(--line);background:var(--bg);color:var(--text);font:inherit}
.msg{padding:14px;border-radius:12px;background:var(--card);border:1px solid var(--line);margin:12px 0}.err{color:var(--danger)}
</style>
</head>
<body>
<header><h1 id="title"></h1><div class="muted" id="sub"></div></header>
<main><div id="note"></div><div class="cats" id="cats"></div><div class="grid" id="grid"></div></main>
<div class="bar" id="bar" hidden><div class="in"><div style="flex:1"><div id="count" class="muted"></div><div id="total" class="price"></div></div><button class="btn" id="go"></button></div>
<form id="form"><input id="f_name" autocomplete="name" required><input id="f_phone" type="tel" autocomplete="tel" required><textarea id="f_addr" rows="2"></textarea><textarea id="f_note" rows="2"></textarea><div id="f_err" class="err"></div><button class="btn" id="send" type="submit"></button></form></div>
<script nonce="${nonce}">
(function(){
var en=!/^ar/i.test(navigator.language||'ar');
var T=en?{loading:'Loading…',none:'This store is not available.',all:'All',out:'Out of stock',items:' items',order:'Order now',name:'Your name',phone:'Phone number',addr:'Delivery address',note:'Notes (optional)',send:'Send order',sent:'Your order was sent. Order number: ',wait:'The shop will contact you to confirm.',fail:'Could not send the order. Try again.',call:'Call: '}:
{loading:'جارٍ التحميل…',none:'هذا المتجر غير متاح.',all:'الكل',out:'نفد من المخزون',items:' أصناف',order:'اطلب الآن',name:'الاسم',phone:'رقم الهاتف',addr:'عنوان التوصيل',note:'ملاحظات (اختياري)',send:'إرسال الطلب',sent:'تم إرسال طلبك. رقم الطلب: ',wait:'سيتواصل معك المحل لتأكيد الطلب.',fail:'تعذّر إرسال الطلب. حاول مرة أخرى.',call:'اتصل: '};
if(en){document.documentElement.lang='en';document.documentElement.dir='ltr';}
var slug=(new URLSearchParams(location.search).get('s')||'').toLowerCase();
var $=function(id){return document.getElementById(id)};
var cart={},products=[],cur='',cat='';
function post(b){return fetch(location.pathname,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(b)}).then(function(r){return r.json()})}
function money(v){return (Math.round(v*100)/100).toLocaleString(en?'en':'ar-EG')+(cur?' '+cur:'')}
function el(tag,cls,text){var e=document.createElement(tag);if(cls)e.className=cls;if(text!==undefined)e.textContent=text;return e}
$('note').textContent=T.loading;
['f_name','f_phone','f_addr','f_note'].forEach(function(id,i){$(id).placeholder=[T.name,T.phone,T.addr,T.note][i]});
$('go').textContent=T.order;$('send').textContent=T.send;
post({action:'store',slug:slug}).then(function(d){
 if(!d||!d.store){$('note').textContent=T.none;return}
 $('note').textContent='';document.title=d.store.name;$('title').textContent=d.store.name;cur=d.store.currency||'';
 if(d.store.phone){$('sub').textContent=T.call;var a=el('a','',d.store.phone);a.href='tel:'+d.store.phone;$('sub').appendChild(a)}
 products=d.products||[];drawCats();draw();
}).catch(function(){$('note').textContent=T.none});
function drawCats(){var cats=[];products.forEach(function(p){if(p.category&&cats.indexOf(p.category)<0)cats.push(p.category)});
 var box=$('cats');box.textContent='';if(cats.length<2)return;[''].concat(cats).forEach(function(c){var b=el('button',c===cat?'on':'',c||T.all);b.type='button';b.onclick=function(){cat=c;drawCats();draw()};box.appendChild(b)})}
function draw(){var g=$('grid');g.textContent='';products.forEach(function(p){if(cat&&p.category!==cat)return;
 var c=el('div','card');if(p.image){var im=el('img');im.loading='lazy';im.alt='';im.src=p.image;c.appendChild(im)}
 c.appendChild(el('div','name',p.name));c.appendChild(el('div','price',money(p.price)));
 if(!p.available){c.appendChild(el('div','out',T.out))}else{var q=el('div','qty');var m=el('button','','−'),n=el('span','',String(cart[p.key]||0)),pl=el('button','','+');m.type=pl.type='button';
  m.onclick=function(){cart[p.key]=Math.max(0,(cart[p.key]||0)-1);if(!cart[p.key])delete cart[p.key];n.textContent=String(cart[p.key]||0);sum()};
  pl.onclick=function(){var next=(cart[p.key]||0)+1;if(p.max>=0&&next>p.max)return;cart[p.key]=next;n.textContent=String(next);sum()};
  q.appendChild(m);q.appendChild(n);q.appendChild(pl);c.appendChild(q)}
 g.appendChild(c)})}
function sum(){var n=0,t=0;products.forEach(function(p){var q=cart[p.key]||0;n+=q;t+=q*p.price});$('bar').hidden=n===0;$('count').textContent=n+T.items;$('total').textContent=money(t)}
$('go').onclick=function(){$('form').style.display='flex';$('f_name').focus()};
$('form').onsubmit=function(e){e.preventDefault();$('send').disabled=true;$('f_err').textContent='';
 var items=Object.keys(cart).map(function(k){return{key:k,qty:cart[k]}});
 post({action:'order',slug:slug,items:items,customer:$('f_name').value,phone:$('f_phone').value,address:$('f_addr').value,note:$('f_note').value}).then(function(d){
  if(d&&d.orderNo){document.querySelector('main').textContent='';var m=el('div','msg',T.sent+d.orderNo);m.appendChild(el('div','muted',T.wait));document.querySelector('main').appendChild(m);$('bar').hidden=true}
  else{$('f_err').textContent=(d&&d.message)||T.fail;$('send').disabled=false}
 }).catch(function(){$('f_err').textContent=T.fail;$('send').disabled=false})};
})();
</script>
</body>
</html>`;
}
