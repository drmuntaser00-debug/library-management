// Pure helpers for the storefront function (no Appwrite calls), so they can be tested.
import crypto from 'node:crypto';

export const LIMITS = {
  products: 2000,
  linesPerOrder: 50,
  qtyPerLine: 999,
  ordersPerIpPerHour: 5,
  ordersPerShopPerHour: 200,
};

const SLUG = /^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$/;
const RESERVED = new Set(['admin', 'api', 'www', 'store', 'shop', 'appwrite', 'claude', 'test']);

export function normalizeSlug(raw) {
  return String(raw ?? '').trim().toLowerCase();
}

export function isValidSlug(raw) {
  const s = normalizeSlug(raw);
  return SLUG.test(s) && !s.includes('--') && !RESERVED.has(s);
}

/** Plain text, no control characters, trimmed to [max]. */
export function cleanText(raw, max) {
  return String(raw ?? '')
    .replace(/[\u0000-\u001f\u007f]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, max);
}

export function cleanPhone(raw) {
  const p = String(raw ?? '').replace(/[^\d+]/g, '').slice(0, 20);
  return p.replace(/\D/g, '').length >= 7 ? p : '';
}

export function isTeamId(v) {
  return typeof v === 'string' && /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,35}$/.test(v);
}

export function productRowId(shop, key) {
  return 'p' + crypto.createHash('sha1').update(`${shop}|${key}`).digest('hex').slice(0, 35);
}

export function visitRowId(shop, day) {
  return 'v' + crypto.createHash('sha1').update(`${shop}|${day}`).digest('hex').slice(0, 35);
}

export function ipHash(ip, salt) {
  return crypto.createHash('sha256').update(`${salt}|${ip || ''}`).digest('hex');
}

/** One product sent by the shop app, cleaned; null when it can't be listed. */
export function cleanProduct(p) {
  if (!p || typeof p !== 'object') return null;
  const key = cleanText(p.key, 24);
  const name = cleanText(p.name, 160);
  const price = Number(p.price);
  if (!key || !/^[\w-]+$/.test(key) || !name || !Number.isFinite(price) || price <= 0 || price > 1e9) return null;
  const qty = p.qty === null || p.qty === undefined ? null : Number(p.qty);
  const image = typeof p.image === 'string' && /^https:\/\/[^\s"'<>]{1,500}$/.test(p.image) ? p.image : '';
  return {
    pkey: key,
    name,
    price: Math.round(price * 100) / 100,
    category: cleanText(p.category, 80),
    qty: qty === null || !Number.isFinite(qty) ? -1 : Math.max(0, Math.floor(qty)),
    unit: cleanText(p.unit, 30),
    image,
  };
}

/**
 * Checks an order against the shop's catalog. Prices always come from the
 * catalog, never from the customer. Returns {lines, total} or {error}.
 */
export function priceOrder(items, catalog) {
  if (!Array.isArray(items) || items.length === 0) return { error: 'EMPTY' };
  if (items.length > LIMITS.linesPerOrder) return { error: 'TOO_MANY_LINES' };
  const byKey = new Map(catalog.map((p) => [p.pkey, p]));
  const merged = new Map();
  for (const it of items) {
    const key = cleanText(it && it.key, 24);
    const qty = Number(it && it.qty);
    if (!key || !Number.isInteger(qty) || qty < 1 || qty > LIMITS.qtyPerLine) return { error: 'BAD_LINE' };
    merged.set(key, (merged.get(key) || 0) + qty);
  }
  const lines = [];
  let total = 0;
  for (const [key, qty] of merged) {
    const p = byKey.get(key);
    if (!p) return { error: 'UNKNOWN_PRODUCT' };
    if (p.qty >= 0 && qty > p.qty) return { error: 'OUT_OF_STOCK', name: p.name };
    const lineTotal = Math.round(p.price * qty * 100) / 100;
    lines.push({ key, name: p.name, qty, price: p.price, total: lineTotal });
    total += lineTotal;
  }
  return { lines, total: Math.round(total * 100) / 100 };
}

export function orderNumber(now = new Date()) {
  const d = now.toISOString().slice(2, 10).replace(/-/g, '');
  const r = crypto.randomInt(0, 36 ** 4).toString(36).toUpperCase().padStart(4, '0');
  return `W${d}-${r}`;
}

export const ORDER_STATUSES = ['new', 'accepted', 'rejected', 'delivered'];

/** Allowed moves for an order's status, set by the shop. */
export function canMove(from, to) {
  const next = { new: ['accepted', 'rejected'], accepted: ['delivered', 'rejected'] };
  return (next[from] || []).includes(to);
}
