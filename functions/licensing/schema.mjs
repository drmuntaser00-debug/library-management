// Creates the database, tables, columns, indexes and teams from
// appwrite.config.json with the TablesDB API (only adds what is missing).
// Run by the "Appwrite setup" workflow.
import fs from 'node:fs';
import { Client, TablesDB, Teams } from 'node-appwrite';

const client = new Client()
  .setEndpoint(process.env.APPWRITE_ENDPOINT)
  .setProject(process.env.APPWRITE_PROJECT_ID)
  .setKey(process.env.APPWRITE_API_KEY);
const db = new TablesDB(client);
const teams = new Teams(client);
const config = JSON.parse(fs.readFileSync(new URL('../../appwrite.config.json', import.meta.url)));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const notFound = (e) => e && e.code === 404;

for (const d of config.tablesDB || []) {
  try {
    await db.get({ databaseId: d.$id });
  } catch (e) {
    if (!notFound(e)) throw e;
    await db.create({ databaseId: d.$id, name: d.name, enabled: d.enabled !== false });
    console.log(`database ${d.$id} created`);
  }
}

async function createColumn(t, c) {
  const base = { databaseId: t.databaseId, tableId: t.$id, key: c.key, required: !!c.required };
  const def = c.required ? undefined : c.default;
  switch (c.type) {
    case 'varchar':
      return db.createVarcharColumn({ ...base, size: c.size, xdefault: def });
    case 'text':
      return db.createTextColumn({ ...base, xdefault: def });
    case 'mediumtext':
      return db.createMediumtextColumn({ ...base, xdefault: def });
    case 'longtext':
      return db.createLongtextColumn({ ...base, xdefault: def });
    case 'boolean':
      return db.createBooleanColumn({ ...base, xdefault: def });
    case 'datetime':
      return db.createDatetimeColumn({ ...base, xdefault: def });
    case 'float':
      return db.createFloatColumn({ ...base, min: c.min, max: c.max, xdefault: def });
    case 'integer':
      return db.createIntegerColumn({ ...base, min: c.min, max: c.max, xdefault: def });
    default:
      throw new Error(`unsupported column type ${c.type}`);
  }
}

for (const t of config.tables || []) {
  try {
    await db.getTable({ databaseId: t.databaseId, tableId: t.$id });
  } catch (e) {
    if (!notFound(e)) throw e;
    await db.createTable({
      databaseId: t.databaseId,
      tableId: t.$id,
      name: t.name,
      permissions: t.$permissions || [],
      rowSecurity: !!t.rowSecurity,
      enabled: t.enabled !== false,
    });
    console.log(`table ${t.$id} created`);
  }
  const have = new Set((await db.listColumns({ databaseId: t.databaseId, tableId: t.$id })).columns.map((c) => c.key));
  for (const c of t.columns || []) {
    if (have.has(c.key)) continue;
    await createColumn(t, c);
    console.log(`column ${t.$id}.${c.key} created`);
  }
  // Columns are built in the background; indexes need them ready.
  for (let i = 0; i < 60; i++) {
    const cols = (await db.listColumns({ databaseId: t.databaseId, tableId: t.$id })).columns;
    const failed = cols.filter((c) => c.status === 'failed');
    if (failed.length) throw new Error(`columns failed in ${t.$id}: ${failed.map((c) => c.key).join(', ')}`);
    if (cols.every((c) => c.status === 'available')) break;
    await sleep(2000);
  }
  const haveIdx = new Set((await db.listIndexes({ databaseId: t.databaseId, tableId: t.$id })).indexes.map((x) => x.key));
  for (const x of t.indexes || []) {
    if (haveIdx.has(x.key)) continue;
    await db.createIndex({
      databaseId: t.databaseId,
      tableId: t.$id,
      key: x.key,
      type: x.type,
      columns: x.columns,
      orders: x.orders,
    });
    console.log(`index ${t.$id}.${x.key} created`);
  }
}

for (const team of config.teams || []) {
  try {
    await teams.get({ teamId: team.$id });
  } catch (e) {
    if (!notFound(e)) throw e;
    await teams.create({ teamId: team.$id, name: team.name });
    console.log(`team ${team.$id} created`);
  }
}
console.log('schema ready');
