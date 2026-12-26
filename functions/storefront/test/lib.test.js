import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isValidSlug, cleanProduct, priceOrder, canMove, cleanPhone, orderNumber } from '../src/lib.js';

test('slugs', () => {
  assert.equal(isValidSlug('my-shop'), true);
  assert.equal(isValidSlug('My-Shop'), true);
  assert.equal(isValidSlug('a'), false);
  assert.equal(isValidSlug('bad--slug'), false);
  assert.equal(isValidSlug('admin'), false);
  assert.equal(isValidSlug('-x-'), false);
  assert.equal(isValidSlug('ok<script>'), false);
});

test('products are cleaned and bad ones dropped', () => {
  assert.equal(cleanProduct({ key: '1', name: 'Tea', price: 0 }), null);
  assert.equal(cleanProduct({ key: 'a b', name: 'Tea', price: 5 }), null);
  const p = cleanProduct({ key: '12', name: ' Tea\n bag ', price: 5.555, qty: 3.7, image: 'javascript:alert(1)' });
  assert.deepEqual(p, { pkey: '12', name: 'Tea bag', price: 5.56, category: '', qty: 3, unit: '', image: '' });
  assert.equal(cleanProduct({ key: '13', name: 'Svc', price: 5, qty: null }).qty, -1);
});

test('orders take prices from the catalog and respect stock', () => {
  const catalog = [
    { pkey: '1', name: 'Tea', price: 10, qty: 5 },
    { pkey: '2', name: 'Cut', price: 50, qty: -1 },
  ];
  const ok = priceOrder([{ key: '1', qty: 2, price: 0.01 }, { key: '1', qty: 1 }, { key: '2', qty: 1 }], catalog);
  assert.equal(ok.total, 80);
  assert.equal(ok.lines.find((l) => l.key === '1').qty, 3);
  assert.equal(priceOrder([{ key: '1', qty: 6 }], catalog).error, 'OUT_OF_STOCK');
  assert.equal(priceOrder([{ key: '9', qty: 1 }], catalog).error, 'UNKNOWN_PRODUCT');
  assert.equal(priceOrder([{ key: '1', qty: 0 }], catalog).error, 'BAD_LINE');
  assert.equal(priceOrder([{ key: '1', qty: 1.5 }], catalog).error, 'BAD_LINE');
  assert.equal(priceOrder([], catalog).error, 'EMPTY');
});

test('status moves and helpers', () => {
  assert.equal(canMove('new', 'accepted'), true);
  assert.equal(canMove('delivered', 'rejected'), false);
  assert.equal(canMove('new', 'delivered'), false);
  assert.equal(cleanPhone('+20 100-123-4567'), '+201001234567');
  assert.equal(cleanPhone('12'), '');
  assert.match(orderNumber(new Date('2026-12-26T00:00:00Z')), /^W261226-[0-9A-Z]{4}$/);
});
