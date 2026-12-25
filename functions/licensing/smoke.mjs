// Checks the live licensing function: signed server time and a status read.
// Uses only public calls (no API key) and creates nothing.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { verifyToken } from './src/lib.js';

const endpoint = process.env.APPWRITE_ENDPOINT;
const project = process.env.APPWRITE_PROJECT_ID;
const src = fs.readFileSync(new URL('../../lib/services/licensing/license_public_key.dart', import.meta.url), 'utf8');
const pub = /kCommittedLicensePublicKey = '([^']+)'/.exec(src)?.[1];
if (!pub) throw new Error('public key is not in the app yet');
const publicKey = crypto.createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: pub }, format: 'jwk' });

async function call(body) {
  const res = await fetch(`${endpoint}/functions/licensing/executions`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Appwrite-Project': project },
    body: JSON.stringify({ body: JSON.stringify(body), async: false }),
  });
  const execution = await res.json();
  if (!res.ok) throw new Error(`execution failed: ${res.status} ${execution.message || ''}`);
  return { status: execution.responseStatusCode, body: JSON.parse(execution.responseBody || '{}') };
}

const nonce = crypto.randomBytes(12).toString('hex');
const time = await call({ action: 'time', nonce });
const signed = verifyToken(time.body.time, publicKey);
if (time.status !== 200 || !signed || signed.nonce !== nonce) throw new Error('signed time did not verify with the app key');
console.log('signed server time verified with the key inside the apps');

const status = await call({ action: 'status', device: '0'.repeat(64), nonce });
if (status.status !== 200 || !('token' in status.body)) throw new Error(`status failed: ${status.status} ${status.body.error || ''}`);
console.log('status read works (tables reachable from the function)');

const bad = await call({ action: 'redeem', code: 'AAAAA-AAAAA-AAAAA-AAAAA', device: '0'.repeat(64), nonce });
if (bad.status !== 404 || bad.body.error !== 'INVALID_CODE') throw new Error(`a wrong code was not refused: ${bad.status}`);
console.log('a wrong code is refused');
