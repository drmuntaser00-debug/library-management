// Appwrite Function "licensing". One entry point, picked by body.action:
//   trial   {device}                      -> signed 14-day trial, once per device
//   redeem  {code, device, tenant?}       -> burns the code, returns a signed license
//   status  {device}                      -> latest valid license for this device + server time
//   issue   {tier, plan, count, note?}    -> platform admins only: new codes (shown once)
//   revoke  {activationId}                -> platform admins only
//   time    {nonce}                       -> signed server time only
// Every reply carries serverTime, and a signed time when the body has a nonce,
// so devices can correct a wrong clock.
import { Client, TablesDB, Teams, Query, ID } from 'node-appwrite';
import {
  PLANS, TIERS, TRIAL_DAYS, TRIAL_TIER,
  generateCode, formatCode, normalizeCode, hashCode, codeRowId, trialRowId,
  isDeviceId, privateKeyFrom, signToken, buildPayload, newExpiry,
} from './lib.js';

const DB = 'platform';
const CODES = 'activation_codes';
const ACTIVATIONS = 'activations';

export default async ({ req, res, log, error }) => {
  const now = new Date();
  let key = null;
  let body = {};
  // serverTime is plain; time is the same moment signed together with the
  // device's nonce, so a device can trust it and a replayed reply won't match.
  const reply = (status, out) => {
    const extra = { serverTime: now.toISOString() };
    if (key && typeof body.nonce === 'string' && body.nonce.length >= 16 && body.nonce.length <= 64) {
      extra.time = signToken({ t: Math.floor(now.getTime() / 1000), nonce: body.nonce }, key);
    }
    return res.json({ ...out, ...extra }, status);
  };

  try {
    body = typeof req.bodyJson === 'object' && req.bodyJson ? req.bodyJson : JSON.parse(req.body || '{}');
  } catch {
    return reply(400, { error: 'BAD_REQUEST' });
  }

  const client = new Client()
    .setEndpoint(process.env.APPWRITE_FUNCTION_API_ENDPOINT)
    .setProject(process.env.APPWRITE_FUNCTION_PROJECT_ID)
    .setKey(req.headers['x-appwrite-key'] ?? '');
  const db = new TablesDB(client);
  const teams = new Teams(client);
  const userId = req.headers['x-appwrite-user-id'] || '';

  const pepper = process.env.CODE_PEPPER;
  try {
    key = privateKeyFrom(process.env.LICENSE_PRIVATE_KEY);
    if (!pepper || pepper.length < 32) throw new Error('CODE_PEPPER');
  } catch (e) {
    error('licensing is not configured: ' + e.message);
    return reply(500, { error: 'NOT_CONFIGURED' });
  }

  const tokenFor = (row) =>
    signToken(
      buildPayload({
        id: row.$id,
        kind: row.kind,
        tier: row.tier,
        plan: row.plan,
        device: row.device,
        tenant: row.tenant,
        issuedAt: new Date(row.issued_at),
        expiresAt: row.expires_at ? new Date(row.expires_at) : null,
      }),
      key,
    );

  const isMember = async (tenant) => {
    if (!tenant || !userId) return false;
    try {
      const list = await teams.listMemberships({ teamId: tenant, queries: [Query.equal('userId', userId)] });
      return list.memberships.some((m) => m.confirm !== false);
    } catch {
      return false;
    }
  };

  const isAdmin = async () => {
    const team = process.env.ADMIN_TEAM_ID || 'platform-admins';
    return userId ? isMember(team) : false;
  };

  const latestPaid = async (device) => {
    const list = await db.listRows({
      databaseId: DB,
      tableId: ACTIVATIONS,
      queries: [
        Query.equal('device', device),
        Query.equal('kind', 'paid'),
        Query.equal('revoked', false),
        Query.orderDesc('issued_at'),
        Query.limit(1),
      ],
    });
    return list.rows[0] || null;
  };

  try {
    switch (body.action) {
      case 'trial': {
        if (!isDeviceId(body.device)) return reply(400, { error: 'BAD_DEVICE' });
        const id = trialRowId(body.device);
        let row;
        try {
          row = await db.getRow({ databaseId: DB, tableId: ACTIVATIONS, rowId: id });
        } catch (e) {
          if (e.code !== 404) throw e;
          row = await db.createRow({
            databaseId: DB,
            tableId: ACTIVATIONS,
            rowId: id,
            data: {
              kind: 'trial',
              tier: TRIAL_TIER,
              plan: 'trial',
              device: body.device,
              tenant: null,
              user_id: userId || null,
              code_ref: null,
              issued_at: now.toISOString(),
              expires_at: new Date(now.getTime() + TRIAL_DAYS * 86400000).toISOString(),
              revoked: false,
            },
          });
        }
        if (row.revoked) return reply(403, { error: 'REVOKED' });
        return reply(200, { token: tokenFor(row) });
      }

      case 'redeem': {
        if (!isDeviceId(body.device)) return reply(400, { error: 'BAD_DEVICE' });
        const code = normalizeCode(body.code);
        if (!code) return reply(400, { error: 'INVALID_CODE' });
        const hash = hashCode(code, pepper);
        const rowId = codeRowId(hash);
        let codeRow;
        try {
          codeRow = await db.getRow({ databaseId: DB, tableId: CODES, rowId });
        } catch (e) {
          if (e.code === 404) return reply(404, { error: 'INVALID_CODE' });
          throw e;
        }
        if (codeRow.code_hash !== hash) return reply(404, { error: 'INVALID_CODE' });
        // Burn first: only one request can delete the row, so a code can't be
        // used twice even if two devices try it at the same moment.
        try {
          await db.deleteRow({ databaseId: DB, tableId: CODES, rowId });
        } catch (e) {
          if (e.code === 404) return reply(404, { error: 'INVALID_CODE' });
          throw e;
        }
        const tenant = typeof body.tenant === 'string' && (await isMember(body.tenant)) ? body.tenant : null;
        const current = await latestPaid(body.device);
        const currentExpiry = current && current.expires_at ? new Date(current.expires_at) : null;
        const days = PLANS[codeRow.plan] ?? 0;
        const lifetimeAlready = current && !current.expires_at;
        const expiresAt = lifetimeAlready ? null : newExpiry({ days, now, currentExpiry });
        const row = await db.createRow({
          databaseId: DB,
          tableId: ACTIVATIONS,
          rowId: ID.unique(),
          data: {
            kind: 'paid',
            tier: codeRow.tier,
            plan: lifetimeAlready ? 'lifetime' : codeRow.plan,
            device: body.device,
            tenant,
            user_id: userId || null,
            code_ref: hash.slice(0, 12),
            issued_at: now.toISOString(),
            expires_at: expiresAt ? expiresAt.toISOString() : null,
            revoked: false,
          },
        });
        log(`redeemed ${codeRow.plan}/${codeRow.tier} for device ${body.device.slice(0, 8)}`);
        return reply(200, { token: tokenFor(row) });
      }

      case 'status': {
        if (!isDeviceId(body.device)) return reply(400, { error: 'BAD_DEVICE' });
        const paid = await latestPaid(body.device);
        if (paid) return reply(200, { token: tokenFor(paid) });
        try {
          const trial = await db.getRow({ databaseId: DB, tableId: ACTIVATIONS, rowId: trialRowId(body.device) });
          if (!trial.revoked) return reply(200, { token: tokenFor(trial) });
        } catch (e) {
          if (e.code !== 404) throw e;
        }
        return reply(200, { token: null });
      }

      case 'issue': {
        if (!(await isAdmin())) return reply(403, { error: 'NOT_ADMIN' });
        const tier = body.tier;
        const plan = body.plan;
        const count = Math.floor(Number(body.count));
        if (!TIERS.includes(tier) || !(plan in PLANS) || !(count >= 1 && count <= 100)) {
          return reply(400, { error: 'BAD_REQUEST' });
        }
        if (plan === 'lifetime') {
          const limit = Number(process.env.LIFETIME_LIMIT || 10);
          const unused = await db.listRows({
            databaseId: DB, tableId: CODES, queries: [Query.equal('plan', 'lifetime'), Query.limit(1)],
          });
          const used = await db.listRows({
            databaseId: DB, tableId: ACTIVATIONS,
            queries: [Query.equal('plan', 'lifetime'), Query.equal('kind', 'paid'), Query.limit(1)],
          });
          const taken = unused.total + used.total;
          if (taken + count > limit) {
            return reply(409, { error: 'LIFETIME_LIMIT', limit, remaining: Math.max(0, limit - taken) });
          }
        }
        const codes = [];
        for (let i = 0; i < count; i++) {
          const code = generateCode();
          const hash = hashCode(code, pepper);
          await db.createRow({
            databaseId: DB,
            tableId: CODES,
            rowId: codeRowId(hash),
            data: {
              code_hash: hash,
              tier,
              plan,
              note: typeof body.note === 'string' ? body.note.slice(0, 200) : null,
              created_by: userId,
            },
          });
          codes.push(formatCode(code));
        }
        return reply(200, { codes, tier, plan });
      }

      case 'time':
        return reply(200, {});

      case 'revoke': {
        if (!(await isAdmin())) return reply(403, { error: 'NOT_ADMIN' });
        if (typeof body.activationId !== 'string') return reply(400, { error: 'BAD_REQUEST' });
        await db.updateRow({ databaseId: DB, tableId: ACTIVATIONS, rowId: body.activationId, data: { revoked: true } });
        return reply(200, { ok: true });
      }

      default:
        return reply(400, { error: 'BAD_REQUEST' });
    }
  } catch (e) {
    error(String(e && e.message ? e.message : e));
    return reply(500, { error: 'SERVER_ERROR' });
  }
};
