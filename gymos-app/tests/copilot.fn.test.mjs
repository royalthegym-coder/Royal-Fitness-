// Runs the real supabase/functions/ai-copilot/index.ts handler in Node with a scripted Supabase client and a scripted model gateway.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { stripTypeScriptTypes } from 'node:module';

let n = 0; const ok = (c, m) => { if (!c) { console.error('FAIL', m); process.exit(1); } n++; };
const dir = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../supabase/functions/ai-copilot');
const libUrl = pathToFileURL(path.join(dir, 'lib.js')).href;
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'copilot-fn-'));
let src = fs.readFileSync(path.join(dir, 'index.ts'), 'utf8');
src = src.replace("import { createClient } from 'npm:@supabase/supabase-js@2';", 'const createClient = (...a) => globalThis.__createClient(...a);').replace("from './lib.js'", `from '${libUrl}'`);
ok(!/npm:/.test(src), 'the npm import was replaced');
const file = path.join(tmp, 'index.mjs'); fs.writeFileSync(file, stripTypeScriptTypes(src));

const M1 = '11111111-1111-4111-8111-111111111111', M2 = '22222222-2222-4222-8222-222222222222', L1 = '55555555-5555-4555-8555-555555555555', GYM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const BEGIN = { ok: true, empty: false, gym_id: GYM, gym_name: 'Royal The Gym', today: '2026-11-26', remaining: 39, limit: 40, open_slots: 30,
  headline: { active_members: 65, expiring_7d: 25, open_leads: 1 },
  candidates: { expiring: [{ member_id: M1, first_name: 'Rahul', days_left: 2 }, { member_id: M2, first_name: 'Neha', days_left: -3 }], dues: [], inactive: [], leads: [{ lead_id: L1, first_name: 'Pooja', stage: 'New', source: 'Instagram', follow_up_on: '2026-11-25', idle_days: 4 }] } };
const GOOD = 'Rahul, aapki membership 2 din me khatam ho rahi hai. Front desk par aakar renew kara lijiye. Dhanyavaad!';

let ver = 0;
/* one scenario: env (gateway configured or not), what the db answers, what the model answers */
async function run({ env = {}, begin = BEGIN, beginErr = null, propose, proposeErr = null, status, statusErr = null, model, method = 'POST', headers = { Authorization: 'Bearer user-jwt' }, body = { action: 'suggest' }, user = { id: 'u1' } } = {}) {
  const calls = { rpc: [], admin: [], clients: [], fetch: [] };
  const vars = { SUPABASE_URL: 'https://x.supabase.co', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service', ...env };
  globalThis.Deno = { env: { get: (k) => vars[k] }, serve: (fn) => { globalThis.__handler = fn; } };
  globalThis.__createClient = (url, key, opts) => {
    calls.clients.push({ url, key, opts });
    const isAdmin = key === 'service';
    return {
      auth: { getUser: async () => ({ data: { user: user } }) },
      rpc: async (name, args) => {
        (isAdmin ? calls.admin : calls.rpc).push({ name, args });
        if (isAdmin) return { data: null, error: null };
        if (name === 'ai_begin') return beginErr ? { data: null, error: beginErr } : { data: begin, error: null };
        if (name === 'ai_propose') return proposeErr ? { data: null, error: proposeErr } : { data: propose || { added: (args.p.items || []).length, skipped: 0, open: (args.p.items || []).length }, error: null };
        if (name === 'ai_status') return statusErr ? { data: null, error: statusErr } : { data: status || { enabled: true, allowed: true, limit: 40, used: 3, open: 2 }, error: null };
        return { data: null, error: { code: 'XX', message: 'unknown rpc' } };
      },
    };
  };
  globalThis.fetch = async (url, init) => {
    calls.fetch.push({ url, init });
    if (!model) throw new Error('no model expected');
    if (model === 'throw') throw new Error('network');
    if (typeof model === 'number') return { ok: false, status: model, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => ({ choices: [{ message: { content: model } }] }) };
  };
  await import(pathToFileURL(file).href + '?v=' + (++ver));
  const res = await globalThis.__handler(new Request('https://f.example/ai-copilot', { method, headers: { 'Content-Type': 'application/json', ...headers }, body: method === 'POST' ? JSON.stringify(body) : undefined }));
  let out = null; try { out = await res.json(); } catch { /* no body */ }
  return { status: res.status, out, calls, res };
}
const CFG = { AI_GATEWAY_API_KEY: 'k', AI_GATEWAY_MODEL: 'm' };
const modelJson = (items, summary = 'Aaj kuch renewals pending hain.') => JSON.stringify({ summary, items });

/* ---- plumbing ---- */
let r = await run({ method: 'OPTIONS' });
ok(r.status === 200 && r.res.headers.get('Access-Control-Allow-Origin') === '*', 'CORS preflight');
r = await run({ method: 'GET' }); ok(r.status === 405, 'GET is refused');
r = await run({ headers: { Authorization: '' } }); ok(r.status === 401 && r.out.error === 'sign_in' && r.calls.rpc.length === 0, 'no token, no work');
r = await run({ user: null }); ok(r.status === 401, 'a token that does not resolve to a user is refused');
r = await run({ body: { action: 'delete_everything' } }); ok(r.status === 400 && r.out.error === 'bad_action' && r.calls.rpc.length === 0, 'unknown action');
r = await run({ body: {} }); ok(r.status === 400, 'no action');
ok(r.calls.clients[0].key === 'anon' && r.calls.clients[0].opts.global.headers.Authorization === 'Bearer user-jwt', 'the database is called as the signed-in user with their own token');
ok(!r.calls.clients.some((c) => c.key === 'service'), 'the service key is not even created unless a refund is needed');

/* ---- status ---- */
r = await run({ body: { action: 'status' } });
ok(r.status === 200 && r.out.enabled === true && r.out.used === 3 && r.out.configured === false && r.calls.rpc.map((c) => c.name).join() === 'ai_status', 'status without a model key says configured:false');
r = await run({ body: { action: 'status' }, env: CFG }); ok(r.out.configured === true, 'status with a model key says configured:true');
r = await run({ body: { action: 'status' }, statusErr: { code: '42501', message: 'not allowed' } }); ok(r.status === 403 && r.out.error === 'not_allowed', 'status for a non-owner is 403');
r = await run({ body: { action: 'status' }, statusErr: { code: 'XX', message: 'boom' } }); ok(r.status === 500 && r.out.error === 'failed' && !JSON.stringify(r.out).includes('boom'), 'a database error is not leaked');

/* ---- ai_begin says no ---- */
for (const [err, st] of [['closed', 403], ['not_allowed', 403], ['disabled', 403], ['full', 409], ['limit', 429]]) {
  r = await run({ env: CFG, begin: { error: err, limit: 40, open: 30 } });
  ok(r.status === st && r.out.error === err && r.calls.fetch.length === 0 && !r.calls.rpc.some((c) => c.name === 'ai_propose'), 'begin error ' + err + ' -> ' + st + ' with no model call and no proposal');
}
r = await run({ env: CFG, beginErr: { code: '42501', message: 'not allowed' } }); ok(r.status === 403 && r.out.error === 'not_allowed' && r.calls.fetch.length === 0, 'a trainer or member is refused');
r = await run({ env: CFG, beginErr: { code: 'XX', message: 'boom' } }); ok(r.status === 500 && r.out.error === 'failed', 'database failure on begin');
r = await run({ env: CFG, begin: null }); ok(r.status === 500, 'empty answer from begin');

/* ---- nothing to do ---- */
r = await run({ env: CFG, begin: { ok: true, empty: true, gym_id: GYM, headline: { active_members: 5 } } });
ok(r.status === 200 && r.out.empty === true && r.out.added === 0 && r.calls.fetch.length === 0 && !r.calls.rpc.some((c) => c.name === 'ai_propose') && r.calls.admin.length === 0, 'no candidates: no model call, no proposal, nothing to refund (the database already did)');

/* ---- no model configured: templates ---- */
r = await run({});
ok(r.status === 200 && r.out.source === 'template' && r.out.note === 'not_configured' && r.calls.fetch.length === 0, 'no gateway key: templates, no network call');
let prop = r.calls.rpc.find((c) => c.name === 'ai_propose');
ok(prop && prop.args.p.items.length === 3 && prop.args.p.items.every((i) => i.kind === 'message' && ('member_id' in i) !== ('lead_id' in i)), 'templates are stored as proposals through ai_propose, one recipient each');
ok(r.out.added === 3 && r.out.open === 3 && r.out.remaining === 39 && /^Aaj: 2 members/.test(r.out.summary), 'reply carries counts and a Hinglish summary');
ok(r.calls.admin.length === 0, 'success needs no refund');

/* ---- model configured ---- */
r = await run({ env: CFG, model: modelJson([{ kind: 'message', ref: 'e1', title: 'Renew Rahul', body: GOOD, reason: 'ends in 2 days', priority: 'High' }, { kind: 'task', title: 'Check the front desk renewals', body: 'Review the list at close.' }]) });
ok(r.status === 200 && r.out.source === 'model' && r.out.note === '' && r.out.summary === 'Aaj kuch renewals pending hain.', 'model answer is used');
prop = r.calls.rpc.find((c) => c.name === 'ai_propose');
ok(prop.args.p.items.length === 2 && prop.args.p.items[0].member_id === M1 && prop.args.p.items[0].body === GOOD && prop.args.p.items[1].kind === 'task', 'validated items go to ai_propose with real ids mapped from handles');
const sent = r.calls.fetch[0];
ok(sent.url === 'https://ai-gateway.vercel.sh/v1/chat/completions' && sent.init.headers.Authorization === 'Bearer k', 'gateway default url and bearer key');
const sentBody = JSON.parse(sent.init.body);
ok(sentBody.model === 'm' && sentBody.messages.length === 2 && sentBody.max_tokens >= 1000, 'model name and messages');
const seen = sentBody.messages.map((m) => m.content).join('\n');
ok(!/[0-9a-f]{8}-[0-9a-f]{4}-4/.test(seen) && !/follow_up_on|member_id|lead_id/.test(seen) && /"id":"e1"/.test(seen) && /Rahul/.test(seen), 'the model sees handles and first names, never a database id');
r = await run({ env: { ...CFG, AI_GATEWAY_BASE_URL: 'https://gw.example/v1///' }, model: modelJson([{ kind: 'message', ref: 'e1', body: GOOD }]) });
ok(r.calls.fetch[0].url === 'https://gw.example/v1/chat/completions', 'custom gateway url, trailing slashes trimmed');
r = await run({ env: CFG, model: '```json\n' + modelJson([{ kind: 'message', ref: 'e1', body: GOOD }]) + '\n```' }); ok(r.out.source === 'model', 'a fenced JSON answer still works');

/* model output that must not get through */
const BAD = [
  { kind: 'message', ref: 'e1', body: GOOD + ' Pay at https://evil.example' },
  { kind: 'message', ref: 'e1', body: GOOD.replace('2 din', '9 din') },
  { kind: 'message', ref: 'ffffffff-ffff-4fff-8fff-ffffffffffff', body: GOOD },
];
r = await run({ env: CFG, model: modelJson(BAD) });
ok(r.out.source === 'template' && r.out.note === 'model_unusable', 'when every model item is rejected the templates are used and the reply says so');
prop = r.calls.rpc.find((c) => c.name === 'ai_propose');
ok(prop.args.p.items.every((i) => !/evil|9 din/.test(i.body)), 'rejected text is never proposed');
r = await run({ env: CFG, model: 'Sorry, I cannot help with that.' }); ok(r.out.source === 'template' && r.out.note === 'model_unusable', 'plain-text refusal -> templates');
r = await run({ env: CFG, model: 500 }); ok(r.out.source === 'template' && r.out.note === 'model_unavailable' && r.status === 200, 'gateway 500 -> templates');
r = await run({ env: CFG, model: 'throw' }); ok(r.out.source === 'template' && r.out.note === 'model_unavailable', 'network error -> templates');
r = await run({ env: CFG, model: '   ' }); ok(r.out.source === 'template' && r.out.note === 'model_unavailable', 'blank model answer -> templates');
ok(r.calls.admin.length === 0, 'a model failure that still produced drafts is not refunded (the owner got what they asked for)');

/* ---- ai_propose fails or nothing at all can be drafted ---- */
r = await run({ env: CFG, model: modelJson([{ kind: 'message', ref: 'e1', body: GOOD }]), proposeErr: { code: 'XX', message: 'insert failed' } });
ok(r.status === 500 && r.out.error === 'failed' && r.calls.admin.length === 1 && r.calls.admin[0].name === 'ai_refund' && r.calls.admin[0].args.p_gym === GYM, 'proposal failure: the unit is given back with the right gym');
ok(r.calls.clients.filter((c) => c.key === 'service').length === 1, 'the service client is created only for the refund');
r = await run({ proposeErr: { code: '42501', message: 'not allowed' } }); ok(r.status === 403 && r.out.error === 'not_allowed' && r.calls.admin.length === 1, 'proposal refused for the role: 403 and refund');
r = await run({ env: CFG, begin: { ...BEGIN, candidates: { expiring: [{ member_id: M1, first_name: '   ', days_left: 1 }], dues: [], inactive: [], leads: [] } }, model: 500 });
ok(r.status === 200 && r.out.empty === true && r.out.note === 'model_unavailable' && r.calls.admin.length === 1 && !r.calls.rpc.some((c) => c.name === 'ai_propose'), 'nothing usable at all: refund, no proposal, no error');
r = await run({ propose: { added: 0, skipped: 3, open: 5 } }); ok(r.status === 200 && r.out.added === 0 && r.out.skipped === 3 && r.out.open === 5 && r.calls.admin.length === 0, 'everything skipped by the database is reported, not hidden');

/* ---- gaps found by mutation testing: the model needs both the key and the model name ---- */
r = await run({ env: { AI_GATEWAY_API_KEY: 'k' } });
ok(r.out.source === 'template' && r.out.note === 'not_configured' && r.calls.fetch.length === 0, 'a key without a model name is not a configured gateway');
r = await run({ env: { AI_GATEWAY_MODEL: 'm' } });
ok(r.out.source === 'template' && r.out.note === 'not_configured' && r.calls.fetch.length === 0, 'a model name without a key is not a configured gateway');
r = await run({ env: { AI_GATEWAY_API_KEY: 'k' }, body: { action: 'status' } });
ok(r.out.configured === false, 'status reports not configured when only the key is set');

console.log('copilot function: ' + n + ' checks passed');
