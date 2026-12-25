// Pure helpers for the licensing function. No network, no Appwrite here, so they
// can be unit-tested and so the security-relevant logic is in one small file.
import crypto from 'node:crypto';

// Crockford base32: no I, L, O, U, so codes are easy to read out and type.
export const CODE_ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
export const CODE_LENGTH = 20; // 20 x 5 bits = 100 bits of randomness.

export const TIERS = ['basic', 'pro', 'enterprise'];

// Plan id -> length in days. 0 means lifetime.
export const PLANS = {
  monthly: 30,
  quarterly: 90,
  semiannual: 180,
  yearly: 365,
  lifetime: 0,
};

export const TRIAL_DAYS = 14;
export const TRIAL_TIER = 'pro';

export function generateCode() {
  // Rejection-free: 256 is a multiple of 32, so every byte maps evenly.
  const bytes = crypto.randomBytes(CODE_LENGTH);
  let out = '';
  for (const b of bytes) out += CODE_ALPHABET[b % 32];
  return out;
}

export function formatCode(code) {
  return code.match(/.{1,5}/g).join('-');
}

// Accepts what a person types: lower case, spaces, dashes, O for 0, I/L for 1.
export function normalizeCode(raw) {
  if (typeof raw !== 'string') return null;
  const s = raw
    .toUpperCase()
    .replace(/[\s-]/g, '')
    .replace(/O/g, '0')
    .replace(/[IL]/g, '1');
  if (s.length !== CODE_LENGTH) return null;
  for (const ch of s) if (!CODE_ALPHABET.includes(ch)) return null;
  return s;
}

// Codes are never stored. Only HMAC-SHA256(pepper, code) is, and the pepper
// lives only in the function's secret variables, so a copy of the database
// alone can't be turned back into codes or brute-forced.
export function hashCode(code, pepper) {
  if (!pepper || pepper.length < 32) throw new Error('CODE_PEPPER missing or too short');
  return crypto.createHmac('sha256', pepper).update(code).digest('hex');
}

// Row ids are limited to 36 chars.
export const codeRowId = (hash) => 'c' + hash.slice(0, 35);
export const trialRowId = (device) => 't' + device.slice(0, 35);

export function isDeviceId(v) {
  return typeof v === 'string' && /^[0-9a-f]{64}$/.test(v);
}

export const b64url = (buf) => Buffer.from(buf).toString('base64url');

export function privateKeyFrom(pkcs8Base64) {
  if (!pkcs8Base64) throw new Error('LICENSE_PRIVATE_KEY missing');
  return crypto.createPrivateKey({
    key: Buffer.from(pkcs8Base64, 'base64'),
    format: 'der',
    type: 'pkcs8',
  });
}

// Token = base64url(JSON payload) + "." + base64url(Ed25519 signature of the
// first part). The app holds only the public key, so it can check a token
// offline but can't make one.
export function signToken(payload, privateKey) {
  const body = b64url(JSON.stringify(payload));
  const sig = crypto.sign(null, Buffer.from(body, 'utf8'), privateKey);
  return body + '.' + b64url(sig);
}

export function verifyToken(token, publicKey) {
  const [body, sig] = String(token).split('.');
  if (!body || !sig) return null;
  const ok = crypto.verify(null, Buffer.from(body, 'utf8'), publicKey, Buffer.from(sig, 'base64url'));
  if (!ok) return null;
  return JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
}

export function buildPayload({ id, kind, tier, plan, device, tenant, issuedAt, expiresAt }) {
  return {
    v: 1,
    id,
    kind, // 'paid' | 'trial'
    tier,
    plan,
    dev: device,
    tenant: tenant || null,
    iat: Math.floor(issuedAt.getTime() / 1000),
    exp: expiresAt ? Math.floor(expiresAt.getTime() / 1000) : null,
  };
}

// When a device renews before its plan ends, the new time is added on top.
export function newExpiry({ days, now, currentExpiry }) {
  if (days === 0) return null;
  const start = currentExpiry && currentExpiry > now ? currentExpiry : now;
  return new Date(start.getTime() + days * 86400000);
}
