// Run once on your own computer:  node keygen.js
// It prints three values. Nothing is sent anywhere.
//  - LICENSE_PRIVATE_KEY and CODE_PEPPER: secret. Put them only in the
//    function's variables in the Appwrite console.
//  - LICENSE_PUBLIC_KEY: not secret. It goes into the apps.
import crypto from 'node:crypto';

const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
const priv = privateKey.export({ format: 'der', type: 'pkcs8' }).toString('base64');
const pub = publicKey.export({ format: 'jwk' }).x; // raw 32 bytes, base64url
const pepper = crypto.randomBytes(32).toString('base64url');

console.log('LICENSE_PRIVATE_KEY=' + priv);
console.log('CODE_PEPPER=' + pepper);
console.log('LICENSE_PUBLIC_KEY=' + pub);
