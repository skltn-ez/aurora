// Checks schema.sql on a real Postgres in memory.
//   npm i @electric-sql/pglite   (in any folder outside the repo)
//   PGLITE=<that folder> node online/supabase/schema_test.mjs
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import assert from 'node:assert/strict';

const at = `${process.env.PGLITE}/node_modules/@electric-sql/pglite/dist/index.js`;
const { PGlite } = await import(pathToFileURL(at).href);
const db = new PGlite();
// What Supabase brings along.
await db.exec(`
  create role anon; create role authenticated; create schema auth;
  grant usage on schema auth, public to anon, authenticated;
  create table auth.users (id uuid primary key);
  create table auth.sessions (id uuid primary key, user_id uuid not null);
  create function auth.jwt() returns jsonb language sql stable as
    $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
  create function auth.uid() returns uuid language sql stable as
    $$ select (auth.jwt() ->> 'sub')::uuid $$;
  alter default privileges in schema public grant execute on functions to anon, authenticated;
  alter default privileges in schema public grant all on tables to anon, authenticated;
`);
const sql = readFileSync(new URL('./schema.sql', import.meta.url), 'utf8');
await db.exec(sql);
await db.exec(sql); // safe to run again

const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const [A, B] = [id(1), id(2)];
await db.query('insert into auth.users values ($1), ($2)', [A, B]);
const as = async (user, session, q, args = [], role = 'authenticated') => {
  await db.exec(`reset role; select set_config('request.jwt.claims', '${JSON.stringify(user ? { sub: user, session_id: session } : {})}', false); set role ${role}`);
  try { return Object.values((await db.query(q, args)).rows[0] ?? {})[0]; }
  finally { await db.exec('reset role'); }
};
const fails = (p, code) => assert.rejects(p, (e) => (assert.equal(e.code, code, e.message), true));
const call = (u, s, f, ...a) => as(u, s, `select public.aurora_${f}(${a.map((_, i) => '$' + (i + 1)).join(',')})`, a);
const k = (n) => String(n).padStart(43, 'k');
const row = (n, s, b = 'x') => ({ k: k(n), s, b });
const now = Date.now();
const [phone, web, web2, other] = [id(11), id(12), id(13), id(21)];

// Nobody gets in without a sign-in, and never at the tables.
await fails(as(null, null, 'select public.aurora_state()', [], 'anon'), '42501');
await fails(call(null, null, 'state'), 'PT401');
await fails(call(A, phone, 'state'), 'PT403');
for (const t of ['items', 'epochs', 'devices']) await fails(as(A, phone, `select * from aurora.${t}`), '42501');
await fails(as(A, phone, `select aurora.state_of('${B}')`), '42501');
await fails(as(A, phone, 'select aurora.me()'), '42501');

// First upload: not visible before it is complete.
assert.equal((await call(A, phone, 'hello', 'Phone', 'phone')).copy, null);
const e1 = await call(A, phone, 'begin_epoch', { v: 1 }, 'wrap1');
assert.deepEqual(await call(A, phone, 'push', e1, JSON.stringify([row(1, now), row(2, now)])).then((r) => [r.head, r.wrote]), [2, 2]);
await fails(call(A, phone, 'pull', e1, 0), 'PT409');
assert.equal((await call(A, phone, 'state')).copy, null);
let st = await call(A, phone, 'commit_epoch', e1, 0);
assert.deepEqual([st.copy.epoch, st.copy.head, st.copy.wrapped], [e1, 2, 'wrap1']);

// The latest change wins, on both sides of a race.
await call(A, web, 'hello', '', 'browser');
await call(A, web, 'push', e1, JSON.stringify([row(1, now + 5, 'new')]));
assert.equal((await call(A, phone, 'push', e1, JSON.stringify([row(1, now + 4, 'old'), row(2, now, 'same')]))).wrote, 0);
let got = await call(A, phone, 'pull', e1, 2);
assert.deepEqual(got.rows.map((r) => [r.k, r.b, r.n]), [[k(1), 'new', 3]]);
await fails(call(A, web, 'push', e1, JSON.stringify([row(9, now + 3600000)])), 'PT422');
await fails(call(A, web, 'push', e1, JSON.stringify(Array.from({ length: 501 }, (_, i) => row(i, now)))), 'PT413');

// Another login sees nothing of it.
await call(B, other, 'hello', 'Other', 'phone');
assert.equal((await call(B, other, 'state')).copy, null);
await fails(call(B, other, 'pull', e1, 0), 'PT409');
await fails(call(B, other, 'push', e1, JSON.stringify([row(1, now + 9)])), 'PT409');
await fails(call(B, other, 'commit_epoch', e1, 99), 'PT409');
await call(B, other, 'remove', web);
await call(B, other, 'remove', null);
await call(B, other, 'delete_copy');
assert.equal((await call(A, web, 'state')).copy.head, 3);
assert.equal((await call(B, other, 'devices')).length, 1);

// New passphrase: must have read everything, then the old copy is gone.
const e2 = await call(A, phone, 'begin_epoch', { v: 1 }, 'wrap2');
assert.ok(e2 > e1);
await call(A, phone, 'push', e2, JSON.stringify([row(5, now)]));
await fails(call(A, phone, 'commit_epoch', e2, 2), 'PT409');
await call(A, phone, 'commit_epoch', e2, 3);
await fails(call(A, web, 'pull', e1, 0), 'PT409');
assert.equal((await call(A, web, 'pull', e2, 0)).rows.length, 1);
assert.equal((await db.query('select count(*)::int n from aurora.items')).rows[0].n, 1);

// Signing out: at once, and the same sign-in cannot come back.
await call(A, web2, 'hello', 'Safari', 'browser');
await call(A, phone, 'remove', web);
await fails(call(A, web, 'pull', e2, 0), 'PT410');
await fails(call(A, web, 'hello', 'Again', 'browser'), 'PT410');
await call(A, phone, 'remove', null);
await fails(call(A, web2, 'state'), 'PT410');
assert.deepEqual((await call(A, phone, 'devices')).map((d) => [d.name, d.me]), [['Phone', true]]);

// Removing a device ends its sign-in, and only its own login can do that.
const sessions = async () => (await db.query('select id from auth.sessions order by id')).rows.map((r) => r.id);
await db.query('insert into auth.sessions values ($1,$5),($2,$5),($3,$5),($4,$6)', [phone, web, web2, other, A, B]);
await call(B, other, 'remove', web);
await call(B, other, 'remove', null);
assert.deepEqual(await sessions(), [phone, web, web2, other]);
await call(A, phone, 'remove', web);
await call(A, phone, 'remove', web);
assert.deepEqual(await sessions(), [phone, web2, other]);
const silent = id(14); // signed in, but never said hello
await db.query('insert into auth.sessions values ($1,$2)', [silent, A]);
await call(A, phone, 'remove', null);
assert.deepEqual(await sessions(), [phone, other]);

// Big copies come in parts and nothing is skipped.
for (let i = 0; i < 6; i++) await call(A, phone, 'push', e2, JSON.stringify(Array.from({ length: 500 }, (_, j) => row(1000 + i * 500 + j, now, 'y'.repeat(1500)))));
let after = 0, seen = 0, parts = 0;
for (;;) { const p = await call(A, phone, 'pull', e2, after); if (!p.rows.length) break; seen += p.rows.length; after = p.rows.at(-1).n; parts++; }
assert.equal(seen, 3001); assert.ok(parts >= 3 && after === 3001);
await call(A, phone, 'push', e2, JSON.stringify([row(9000, now, 'z'.repeat(399999)), row(9001, now)]));
assert.equal((await call(A, phone, 'pull', e2, 3001)).rows.length, 2);

await call(A, phone, 'delete_copy');
assert.equal((await call(A, phone, 'state')).copy, null);
const e3 = await call(A, phone, 'begin_epoch', { v: 1 }, 'wrap3');
assert.ok(e3 > 1000); // never the number of a deleted copy from another day
await db.query('delete from auth.users where id = $1', [A]);
assert.equal((await db.query('select count(*)::int n from aurora.epochs')).rows[0].n, 0);
console.log('schema: all checks passed');
