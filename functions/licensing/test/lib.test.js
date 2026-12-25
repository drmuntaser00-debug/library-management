import { test } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import {
  generateCode, normalizeCode, formatCode, hashCode, signToken, verifyToken,
  buildPayload, newExpiry, privateKeyFrom, CODE_LENGTH,
} from '../src/lib.js';

test('codes are 20 random symbols and survive typing mistakes', () => {
  const code = generateCode();
  assert.equal(code.length, CODE_LENGTH);
  assert.equal(normalizeCode(formatCode(code).toLowerCase()), code);
  assert.equal(normalizeCode('0o0o0-iiiii-lllll-11111'), '00000111111111111111');
  assert.equal(normalizeCode('short'), null);
  assert.equal(normalizeCode('UUUUU-UUUUU-UUUUU-UUUUU'), null);
  assert.notEqual(generateCode(), generateCode());
});

test('hashing needs the pepper and differs per pepper', () => {
  assert.throws(() => hashCode('A', ''));
  const p1 = 'x'.repeat(32), p2 = 'y'.repeat(32);
  assert.notEqual(hashCode('ABC', p1), hashCode('ABC', p2));
  assert.equal(hashCode('ABC', p1).length, 64);
});

test('tokens verify with the public key and fail when edited', () => {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const key = privateKeyFrom(privateKey.export({ format: 'der', type: 'pkcs8' }).toString('base64'));
  const payload = buildPayload({
    id: 'a1', kind: 'paid', tier: 'pro', plan: 'monthly', device: 'd'.repeat(64),
    tenant: null, issuedAt: new Date(0), expiresAt: new Date(86400000),
  });
  const token = signToken(payload, key);
  assert.deepEqual(verifyToken(token, publicKey), payload);
  const [body, sig] = token.split('.');
  const forged = Buffer.from(JSON.stringify({ ...payload, exp: null })).toString('base64url');
  assert.equal(verifyToken(forged + '.' + sig, publicKey), null);
  assert.equal(verifyToken(body + '.' + sig.slice(0, -2) + 'AA', publicKey), null);
});

test('renewing early adds the new days after the current end', () => {
  const now = new Date('2026-01-01T00:00:00Z');
  const end = new Date('2026-01-11T00:00:00Z');
  assert.equal(newExpiry({ days: 30, now, currentExpiry: end }).toISOString(), '2026-02-10T00:00:00.000Z');
  assert.equal(newExpiry({ days: 30, now, currentExpiry: null }).toISOString(), '2026-01-31T00:00:00.000Z');
  assert.equal(newExpiry({ days: 0, now, currentExpiry: end }), null);
});
