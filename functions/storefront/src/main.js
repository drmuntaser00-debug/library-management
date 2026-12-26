// Appwrite Function "storefront": the public store page and its API.
//   GET  /?s=slug                       -> the store page (HTML)
//   POST {action:'store', slug}          -> public: store profile and products
//   POST {action:'order', slug, ...}     -> public: places an order (prices from the catalog)
//   POST {action:'publish', shop, ...}   -> shop members: store profile and catalog
//   POST {action:'orders', shop, since?} -> shop members: orders
//   POST {action:'set_status', shop, id, status, invoice?} -> shop members
//   POST {action:'stats', shop, from, to}-> shop members: daily page views
// All tables are closed to clients; only this function reads and writes them.
import crypto from 'node:crypto';
import { Client, TablesDB, Teams, Query } from 'node-appwrite';
import {
  LIMITS, normalizeSlug, isValidSlug, cleanText, cleanPhone, isTeamId,
  productRowId, visitRowId, ipHash, cleanProduct, priceOrder, orderNumber, canMove,
} from './lib.js';
import { renderPage } from './page.js';

const DB = 'platform';
const STORES = 'stores';
const PRODUCTS = 'store_products';
const ORDERS = 'store_orders';
const VISITS = 'store_visits';

export default async ({ req, res, error }) => {
  if (req.method === 'GET') {
    const nonce = crypto.randomBytes(16).toString('base64');
    return res.text(renderPage(nonce), 200, {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy':
        `default-src 'none'; script-src 'nonce-${nonce}'; style-src 'unsafe-inline'; img-src https: data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`,
      'x-content-type-options': 'nosniff',
      'referrer-policy': 'no-referrer',
      'cache-control': 'no-store',
    });
  }

  let body = {};
  try {
    body = typeof req.bodyJson === 'object' && req.bodyJson ? req.bodyJson : JSON.parse(req.body || '{}');
  } catch {
    return res.json({ error: 'BAD_REQUEST' }, 400);
  }

  const client = new Client()
    .setEndpoint(process.env.APPWRITE_FUNCTION_API_ENDPOINT)
    .setProject(process.env.APPWRITE_FUNCTION_PROJECT_ID)
    .setKey(req.headers['x-appwrite-key'] ?? '');
  const db = new TablesDB(client);
  const teams = new Teams(client);
  const userId = req.headers['x-appwrite-user-id'] || '';
  const salt = process.env.STORE_SALT || process.env.APPWRITE_FUNCTION_PROJECT_ID || '';

  const isMember = async (shop) => {
    if (!isTeamId(shop) || !userId) return false;
    try {
      const list = await teams.listMemberships({ teamId: shop, queries: [Query.equal('userId', userId)] });
      return list.memberships.some((m) => m.confirm !== false);
    } catch {
      return false;
    }
  };

  const storeBySlug = async (slug) => {
    if (!isValidSlug(slug)) return null;
    const list = await db.listRows({ databaseId: DB, tableId: STORES, queries: [Query.equal('slug', normalizeSlug(slug)), Query.limit(1)] });
    const row = list.rows[0];
    return row && row.enabled ? row : null;
  };

  const catalogOf = async (shop) => {
    const out = [];
    let cursor = null;
    for (let page = 0; page < 30; page++) {
      const queries = [Query.equal('shop', shop), Query.limit(100)];
      if (cursor) queries.push(Query.cursorAfter(cursor));
      const list = await db.listRows({ databaseId: DB, tableId: PRODUCTS, queries });
      out.push(...list.rows);
      if (list.rows.length < 100) break;
      cursor = list.rows[list.rows.length - 1].$id;
    }
    return out;
  };

  try {
    switch (body.action) {
      case 'store': {
        const store = await storeBySlug(body.slug);
        if (!store) return res.json({ error: 'NOT_FOUND' }, 404);
        const day = new Date().toISOString().slice(0, 10);
        const vid = visitRowId(store.shop, day);
        try {
          await db.incrementRowColumn({ databaseId: DB, tableId: VISITS, rowId: vid, column: 'views', value: 1 });
        } catch {
          try {
            await db.createRow({ databaseId: DB, tableId: VISITS, rowId: vid, data: { shop: store.shop, day, views: 1 } });
          } catch {
            // عدّاد الزيارات اختياري.
          }
        }
        const products = (await catalogOf(store.shop))
          .map((p) => ({
            key: p.pkey,
            name: p.name,
            price: p.price,
            category: p.category || '',
            image: p.image || '',
            available: p.qty !== 0,
            max: p.qty,
          }))
          .sort((a, b) => a.category.localeCompare(b.category) || a.name.localeCompare(b.name));
        return res.json({ store: { name: store.name, phone: store.phone || '', currency: store.currency || '' }, products });
      }

      case 'order': {
        const store = await storeBySlug(body.slug);
        if (!store) return res.json({ error: 'NOT_FOUND' }, 404);
        const customer = cleanText(body.customer, 120);
        const phone = cleanPhone(body.phone);
        if (!customer || !phone) return res.json({ error: 'CONTACT_REQUIRED', message: '' }, 400);
        const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
        const who = ipHash(ip, salt);
        const hourAgo = new Date(Date.now() - 3600 * 1000).toISOString();
        const recentIp = await db.listRows({
          databaseId: DB,
          tableId: ORDERS,
          queries: [Query.equal('shop', store.shop), Query.equal('ip_hash', who), Query.greaterThan('$createdAt', hourAgo), Query.limit(LIMITS.ordersPerIpPerHour)],
        });
        if (recentIp.total >= LIMITS.ordersPerIpPerHour) return res.json({ error: 'TOO_MANY' }, 429);
        const recentShop = await db.listRows({
          databaseId: DB,
          tableId: ORDERS,
          queries: [Query.equal('shop', store.shop), Query.greaterThan('$createdAt', hourAgo), Query.limit(1)],
        });
        if (recentShop.total >= LIMITS.ordersPerShopPerHour) return res.json({ error: 'TOO_MANY' }, 429);
        const priced = priceOrder(body.items, await catalogOf(store.shop));
        if (priced.error) return res.json({ error: priced.error }, 400);
        const orderNo = orderNumber();
        await db.createRow({
          databaseId: DB,
          tableId: ORDERS,
          rowId: 'o' + crypto.randomBytes(17).toString('hex'),
          data: {
            shop: store.shop,
            order_no: orderNo,
            customer,
            phone,
            address: cleanText(body.address, 400),
            note: cleanText(body.note, 400),
            items: JSON.stringify(priced.lines),
            total: priced.total,
            status: 'new',
            ip_hash: who,
            invoice: '',
          },
        });
        return res.json({ orderNo, total: priced.total });
      }

      case 'publish': {
        const shop = body.shop;
        if (!(await isMember(shop))) return res.json({ error: 'FORBIDDEN' }, 403);
        const profile = body.profile || {};
        const slug = normalizeSlug(profile.slug);
        if (!isValidSlug(slug)) return res.json({ error: 'BAD_SLUG' }, 400);
        const taken = await db.listRows({ databaseId: DB, tableId: STORES, queries: [Query.equal('slug', slug), Query.limit(1)] });
        if (taken.rows.some((r) => r.shop !== shop)) return res.json({ error: 'SLUG_TAKEN' }, 409);
        const name = cleanText(profile.name, 120);
        if (!name) return res.json({ error: 'NAME_REQUIRED' }, 400);
        const list = Array.isArray(body.products) ? body.products : [];
        if (list.length > LIMITS.products) return res.json({ error: 'TOO_MANY_PRODUCTS' }, 400);
        const batch = crypto.randomBytes(8).toString('hex');
        const rows = [];
        for (const raw of list) {
          const p = cleanProduct(raw);
          if (p) rows.push({ $id: productRowId(shop, p.pkey), shop, batch, ...p });
        }
        for (let i = 0; i < rows.length; i += 100) {
          await db.upsertRows({ databaseId: DB, tableId: PRODUCTS, rows: rows.slice(i, i + 100) });
        }
        await db.deleteRows({ databaseId: DB, tableId: PRODUCTS, queries: [Query.equal('shop', shop), Query.notEqual('batch', batch)] });
        await db.upsertRow({
          databaseId: DB,
          tableId: STORES,
          rowId: shop,
          data: {
            shop,
            slug,
            name,
            phone: cleanPhone(profile.phone),
            currency: cleanText(profile.currency, 8),
            enabled: profile.enabled !== false,
          },
        });
        return res.json({ ok: true, slug, products: rows.length });
      }

      case 'orders': {
        const shop = body.shop;
        if (!(await isMember(shop))) return res.json({ error: 'FORBIDDEN' }, 403);
        const queries = [Query.equal('shop', shop), Query.orderDesc('$createdAt'), Query.limit(100)];
        if (typeof body.since === 'string' && body.since) queries.push(Query.greaterThan('$createdAt', body.since));
        if (typeof body.status === 'string' && body.status) queries.push(Query.equal('status', body.status));
        const list = await db.listRows({ databaseId: DB, tableId: ORDERS, queries });
        return res.json({
          orders: list.rows.map((o) => ({
            id: o.$id,
            orderNo: o.order_no,
            customer: o.customer,
            phone: o.phone,
            address: o.address || '',
            note: o.note || '',
            items: JSON.parse(o.items || '[]'),
            total: o.total,
            status: o.status,
            invoice: o.invoice || '',
            createdAt: o.$createdAt,
          })),
        });
      }

      case 'set_status': {
        const shop = body.shop;
        if (!(await isMember(shop))) return res.json({ error: 'FORBIDDEN' }, 403);
        if (typeof body.id !== 'string' || !/^o[0-9a-f]{34}$/.test(body.id)) return res.json({ error: 'BAD_REQUEST' }, 400);
        let row;
        try {
          row = await db.getRow({ databaseId: DB, tableId: ORDERS, rowId: body.id });
        } catch {
          return res.json({ error: 'NOT_FOUND' }, 404);
        }
        if (row.shop !== shop) return res.json({ error: 'NOT_FOUND' }, 404);
        if (!canMove(row.status, body.status)) return res.json({ error: 'BAD_STATUS', status: row.status }, 409);
        await db.updateRow({
          databaseId: DB,
          tableId: ORDERS,
          rowId: row.$id,
          data: { status: body.status, invoice: cleanText(body.invoice, 40) },
        });
        return res.json({ ok: true });
      }

      case 'stats': {
        const shop = body.shop;
        if (!(await isMember(shop))) return res.json({ error: 'FORBIDDEN' }, 403);
        const from = cleanText(body.from, 10);
        const to = cleanText(body.to, 10);
        const list = await db.listRows({
          databaseId: DB,
          tableId: VISITS,
          queries: [Query.equal('shop', shop), Query.greaterThanEqual('day', from), Query.lessThan('day', to), Query.limit(400)],
        });
        return res.json({ days: list.rows.map((v) => ({ day: v.day, views: v.views })) });
      }

      default:
        return res.json({ error: 'BAD_REQUEST' }, 400);
    }
  } catch (e) {
    error('storefront: ' + (e && e.message));
    return res.json({ error: 'SERVER_ERROR' }, 500);
  }
};
