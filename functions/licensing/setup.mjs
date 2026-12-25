// Run by the "Appwrite setup" GitHub workflow, never by hand on a shared machine.
// - Creates the signing key and code pepper the first time (or when ROTATE=true)
//   and stores them as secret variables of the licensing function. They are
//   never printed; only the public key leaves this script, into a source file.
// - Adds APPWRITE_ADMIN_EMAIL (if given) to the platform-admins team.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { Client, Functions, Teams, Query, ID } from 'node-appwrite';

const endpoint = process.env.APPWRITE_ENDPOINT;
const project = process.env.APPWRITE_PROJECT_ID;
const key = process.env.APPWRITE_API_KEY;
const rotate = process.env.ROTATE === 'true';
const adminEmail = (process.env.APPWRITE_ADMIN_EMAIL || '').trim();
const publicKeyFile = process.env.PUBLIC_KEY_FILE;
if (!endpoint || !project || !key) throw new Error('APPWRITE_ENDPOINT, APPWRITE_PROJECT_ID and APPWRITE_API_KEY are required');

const client = new Client().setEndpoint(endpoint).setProject(project).setKey(key);
const functions = new Functions(client);
const teams = new Teams(client);
const FN = 'licensing';

const existing = await functions.listVariables({ functionId: FN });
const byKey = Object.fromEntries(existing.variables.map((v) => [v.key, v]));
const haveKeys = byKey.LICENSE_PRIVATE_KEY && byKey.CODE_PEPPER;

const outputs = [];
if (!haveKeys || rotate) {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const priv = privateKey.export({ format: 'der', type: 'pkcs8' }).toString('base64');
  const pub = publicKey.export({ format: 'jwk' }).x;
  const pepper = crypto.randomBytes(32).toString('base64url');
  // Mask them in the job log even if something echoes them by mistake.
  console.log(`::add-mask::${priv}`);
  console.log(`::add-mask::${pepper}`);
  for (const [name, value] of [['LICENSE_PRIVATE_KEY', priv], ['CODE_PEPPER', pepper]]) {
    if (byKey[name]) {
      await functions.updateVariable({ functionId: FN, variableId: byKey[name].$id, key: name, value, secret: true });
    } else {
      await functions.createVariable({ functionId: FN, variableId: ID.unique(), key: name, value, secret: true });
    }
  }
  fs.writeFileSync(
    publicKeyFile,
    `// يكتبه سير عمل «Appwrite setup» على GitHub تلقائيًا. المفتاح ده عام ومش سري:\n` +
      `// بيتحقق بيه التطبيق من شهادات الاشتراك. المفتاح الخاص في Appwrite بس.\n` +
      `const String kCommittedLicensePublicKey = '${pub}';\n`,
  );
  outputs.push('keys_changed=true');
  console.log(rotate && haveKeys ? 'Keys rotated.' : 'Keys created.');
} else {
  outputs.push('keys_changed=false');
  console.log('Keys already set, kept as they are.');
}
if (!byKey.LIFETIME_LIMIT) {
  await functions.createVariable({ functionId: FN, variableId: ID.unique(), key: 'LIFETIME_LIMIT', value: '10', secret: false });
}

if (adminEmail) {
  const list = await teams.listMemberships({ teamId: 'platform-admins', queries: [Query.limit(100)] });
  if (!list.memberships.some((m) => (m.userEmail || '').toLowerCase() === adminEmail.toLowerCase())) {
    await teams.createMembership({ teamId: 'platform-admins', roles: ['owner'], email: adminEmail });
    console.log('Platform owner added to platform-admins.');
  } else {
    console.log('Platform owner is already in platform-admins.');
  }
}

if (process.env.GITHUB_OUTPUT) fs.appendFileSync(process.env.GITHUB_OUTPUT, outputs.join('\n') + '\n');
