// Checks the live store page and API after deployment. STORE_URL comes from setup.mjs.
const url = process.env.STORE_URL;
if (!url) {
  console.log('No store address yet, skipping.');
  process.exit(0);
}
const page = await fetch(url);
const html = await page.text();
if (!page.ok || !html.includes('<html') || !(page.headers.get('content-security-policy') || '').includes('nonce-')) {
  throw new Error(`store page check failed: ${page.status}`);
}
console.log('store page served with its security header');
const api = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ action: 'store', slug: 'no-such-store-xyz' }) });
const data = await api.json();
if (data.error !== 'NOT_FOUND') throw new Error(`store API check failed: ${JSON.stringify(data)}`);
console.log('unknown store is refused');
const order = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ action: 'publish', shop: 'x' }) });
const o = await order.json();
if (o.error !== 'FORBIDDEN') throw new Error(`publish without a shop session should be refused: ${JSON.stringify(o)}`);
console.log('publishing without a shop account is refused');
