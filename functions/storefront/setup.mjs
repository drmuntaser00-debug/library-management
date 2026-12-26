// Run by the "Appwrite setup" workflow.
// - before deploy (STEP=vars): makes the secret salt used to hash customer IPs.
// - after deploy (STEP=domain): finds the store page address and writes it into the apps.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { Client, Functions, Proxy, Query, ID } from 'node-appwrite';

const { APPWRITE_ENDPOINT, APPWRITE_PROJECT_ID, APPWRITE_API_KEY, STEP, CONFIG_FILE } = process.env;
if (!APPWRITE_ENDPOINT || !APPWRITE_PROJECT_ID || !APPWRITE_API_KEY) throw new Error('Appwrite env missing');
const client = new Client().setEndpoint(APPWRITE_ENDPOINT).setProject(APPWRITE_PROJECT_ID).setKey(APPWRITE_API_KEY);
const FN = 'storefront';
const outputs = [];

if (STEP === 'vars') {
  const functions = new Functions(client);
  const vars = await functions.listVariables({ functionId: FN });
  if (!vars.variables.some((v) => v.key === 'STORE_SALT')) {
    const salt = crypto.randomBytes(32).toString('base64url');
    console.log(`::add-mask::${salt}`);
    await functions.createVariable({ functionId: FN, variableId: ID.unique(), key: 'STORE_SALT', value: salt, secret: true });
    console.log('Store salt created.');
  } else {
    console.log('Store salt already set.');
  }
}

if (STEP === 'domain') {
  const proxy = new Proxy(client);
  const rules = await proxy.listRules({ queries: [Query.equal('deploymentResourceId', FN), Query.limit(10)] });
  const rule = rules.rules.find((r) => r.status === 'verified') || rules.rules[0];
  if (!rule) {
    console.log('::warning::The storefront function has no domain yet. Run this workflow again after the first deployment.');
  } else {
    const url = `https://${rule.domain}`;
    const current = fs.existsSync(CONFIG_FILE) ? fs.readFileSync(CONFIG_FILE, 'utf8') : '';
    const next =
      `// يكتبه سير عمل «Appwrite setup» على GitHub تلقائيًا: عنوان صفحة المتجر الأونلاين.\n` +
      `const String kStorefrontUrl = '${url}';\n`;
    if (current !== next) {
      fs.writeFileSync(CONFIG_FILE, next);
      outputs.push('url_changed=true');
      console.log(`Store page address set: ${url}`);
    } else {
      outputs.push('url_changed=false');
      console.log(`Store page address unchanged: ${url}`);
    }
    outputs.push(`url=${url}`);
  }
}

if (process.env.GITHUB_OUTPUT && outputs.length) fs.appendFileSync(process.env.GITHUB_OUTPUT, outputs.join('\n') + '\n');
