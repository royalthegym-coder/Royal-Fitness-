import fs from 'fs';
// The owner's AI copilot page (src/c42-copilot.js), run against a scripted database, function and screen.
const rd = (f) => fs.readFileSync(new URL('../' + f, import.meta.url), 'utf8');
const code = 'const U = {};\n' + ['src/a-lib.js', 'src/b-ui.js', 'src/c1-data.js', 'src/c42-copilot.js'].map(rd).join('\n');
const listeners = []; let ROWS = []; let HIST = [];
const doc = {
  querySelector() { return null; },
  querySelectorAll(s) { return s === '[data-cp]' ? ROWS.map((r) => r.el) : s === '[data-cp-hist]' ? HIST : []; },
  documentElement: {}, addEventListener(t, f) { listeners.push([t, f]); },
};
const footer = `
;let RENDERS = 0; function render() { RENDERS++; }
const TOASTS = []; toast = (m, k) => { TOASTS.push([m, k || 'ok']); };
const MODALS_SEEN = []; let CLOSED = 0; const FAKE = { done: {}, copy: {}, ops: [] };
openModal = (o) => { MODALS_SEEN.push(o); return { el: { querySelector: (s) => (s === '[data-done]' ? FAKE.done : s === '[data-copy]' ? FAKE.copy : s === '#cpLimit' ? FAKE.limit : null), querySelectorAll: (s) => (s === '[data-o]' ? FAKE.ops : []) }, close() { CLOSED++; } }; };
return { setLang: (v) => { LANG = v; }, setSession: (s) => { SESSION = s; }, getSession: () => SESSION, vCopilot, cpStatus, copilotFn, cpErrText, cpMissing, cpDecide, cpRun, cpToggle, cpCopy, copilotGymForm,
  friendlyError, CTX, Q, DB, CFG, bust, U, CP_EDITS, getLast: () => CP_LAST, getRenders: () => RENDERS, TOASTS, MODALS_SEEN, getClosed: () => CLOSED, FAKE, ApiError, CP_BUSY, cacheClear: () => CACHE.clear(), cacheSet: (k, v) => CACHE.set(k, v), cacheHas: (k) => CACHE.has(k) };`;
let C;
try { C = new Function('document', 'window', 'localStorage', code + footer)(doc, { GYMOS_CONFIG: { url: 'https://x.supabase.co', key: 'anon' } }, { getItem() { return null; }, setItem() {}, removeItem() {} }); }
catch (e) { console.error('load', e.message); process.exit(1); }
const { vCopilot, cpStatus, copilotFn, cpErrText, cpMissing, cpDecide, cpRun, cpToggle, cpCopy, copilotGymForm, friendlyError, CTX, Q, DB, CFG, U, CP_EDITS, TOASTS, MODALS_SEEN, FAKE, CP_BUSY } = C;
C.setLang('en');
let n = 0; const ok = (c, m) => { if (!c) { console.error('FAIL', m); process.exit(1); } n++; };
const reset = () => { C.cacheClear(); TOASTS.length = 0; MODALS_SEEN.length = 0; CP_EDITS.clear(); CP_BUSY.clear(); ROWS = []; HIST = []; U.cp.t = 'proposed'; CTX.profile = { role: 'gym_admin', gym_id: 'g1' }; CTX.locked = false; };
const J = (b, status = 200) => ({ ok: status >= 200 && status < 300, status, json: async () => b });
let calls = [];
const setFetch = (f) => { globalThis.fetch = async (url, opts) => { calls.push({ url, opts, body: opts && opts.body ? JSON.parse(opts.body) : null }); return f(url, opts, calls[calls.length - 1].body); }; };
let rpcs = [];
const setRpc = (h) => { DB.rpc = async (name, args) => { rpcs.push([name, args]); return h(name, args); }; };
C.setSession({ access_token: 'tok', refresh_token: 'r', expires_at: Math.floor(Date.now() / 1000) + 3600 });

// ---------- messages for every answer the function can give ----------
['closed', 'not_allowed', 'disabled', 'full', 'limit', 'failed', 'weird'].forEach((k) => { C.setLang('en'); const en = cpErrText({ error: k }); C.setLang('hi'); const hi = cpErrText({ error: k }); C.setLang('en'); ok(en && hi && en !== hi && /[ऀ-ॿ]/.test(hi), 'message in both languages for ' + k); });
ok(/12 drafts/.test(cpErrText({ error: 'full', open: 12 })) && /30 drafts/.test(cpErrText({ error: 'full' })) && /20 runs/.test(cpErrText({ error: 'limit', limit: 20 })) && /40 runs/.test(cpErrText({ error: 'limit' })), 'numbers come from the answer, with a safe default');
ok(/not installed/.test(cpErrText({ error: 'failed', http: 404 })) && /could not run/.test(cpErrText({ error: 'failed', http: 500 })) && /could not run/.test(cpErrText(null)), 'a missing function is told apart from a failure');
ok(cpMissing({ status: 404 }) && cpMissing({ code: 'PGRST202' }) && cpMissing({ code: '42883' }) && !cpMissing({ status: 403 }) && !cpMissing({ status: 500 }) && !cpMissing(null), 'a missing database function is told apart from other errors');

// ---------- the call to the Edge Function ----------
reset(); calls = [];
setFetch(() => J({ enabled: true, allowed: true, limit: 40, used: 2, open: 3, configured: true }));
let r = await copilotFn({ action: 'status' });
ok(calls[0].url === 'https://x.supabase.co/functions/v1/ai-copilot' && calls[0].opts.method === 'POST' && calls[0].opts.headers.Authorization === 'Bearer tok' && calls[0].opts.headers.apikey === 'anon' && calls[0].body.action === 'status', 'posts to ai-copilot with the signed-in token');
ok(r.http === 200 && r.configured === true, 'the answer is returned with its HTTP status');
setFetch(() => J({}, 500)); r = await copilotFn({ action: 'suggest' }); ok(r.error === 'failed' && r.http === 500, 'a failure without a reason becomes "failed"');
setFetch(() => J({ error: 'limit', limit: 5 }, 429)); r = await copilotFn({ action: 'suggest' }); ok(r.error === 'limit' && r.limit === 5, 'the reason from the function is kept');
setFetch(() => ({ ok: false, status: 502, json: async () => { throw new Error('html'); } })); r = await copilotFn({}); ok(r.error === 'failed', 'a non-JSON answer is a failure, not a crash');
setFetch(() => J({ error: 'sign_in' }, 401));
let err = null; try { await copilotFn({ action: 'status' }); } catch (e) { err = e; }
ok(err && err.status === 401 && C.getSession() === null, 'a 401 signs the person out and stops');
C.setSession({ access_token: 'tok', refresh_token: 'r', expires_at: Math.floor(Date.now() / 1000) + 3600 });

// ---------- status: the function first, the database as a fallback ----------
reset(); rpcs = []; setRpc(() => ({ enabled: true, allowed: true, limit: 25, used: 4, open: 2 }));
setFetch(() => J({ enabled: false, allowed: true, limit: 40, used: 0, open: 0, configured: false }));
let st = await cpStatus(); ok(st.configured === false && st.enabled === false && rpcs.length === 0, 'the function answer is used when it is good');
setFetch(() => J({ error: 'failed' }, 404)); st = await cpStatus();
ok(rpcs.length === 1 && rpcs[0][0] === 'ai_status' && JSON.stringify(rpcs[0][1]) === '{}' && st.limit === 25 && st.used === 4 && st.open === 2 && st.configured === null, 'with no function the database answers and the key state is unknown');
setFetch(() => { throw new Error('offline'); }); st = await cpStatus(); ok(st.limit === 25, 'a network failure on the function still falls back');
setRpc(() => { throw new C.ApiError('nope', 404, 'PGRST202'); }); setFetch(() => J({ error: 'failed' }, 404));
err = null; try { await cpStatus(); } catch (e) { err = e; } ok(err && cpMissing(err), 'nothing installed: the error reaches the page');
setRpc(() => ({ enabled: 1 })); setFetch(() => J({ error: 'failed' }, 500)); st = await cpStatus(); ok(st.enabled === true && st.allowed === false && st.limit === 40 && st.used === 0 && st.open === 0, 'gaps in the database answer get safe defaults');

// ---------- the page ----------
const ST_ON = { enabled: true, allowed: true, limit: 40, used: 7, open: 3, configured: true };
const INBOX = [
  { id: 'a1', kind: 'message', status: 'proposed', title: 'Plan ends in 2 days', body: 'Hi Rahul, your plan ends soon.\nCome and renew.', reason: 'Plan ends on 29 Nov', priority: 'High', due_on: null, member_id: 'm1', lead_id: null, name: 'Rahul' },
  { id: 'a2', kind: 'task', status: 'proposed', title: 'Call <b>Priya</b>', body: 'Ask about the trial', reason: '', priority: 'Low', due_on: '2026-11-30', member_id: null, lead_id: 'l1', name: 'Priya' },
  { id: 'a3', kind: 'message', status: 'proposed', title: 'Dues', body: '<script>alert(1)</script>', reason: '"><img src=x onerror=1>', priority: 'Medium', due_on: null, member_id: null, lead_id: 'l2', name: '<img src=x onerror=alert(1)>' },
];
const HISTORY = [
  { id: 'h1', kind: 'message', status: 'approved', title: 'Dues reminder', body: 'draft', final_body: 'Hi Sunil, <b>please</b> pay.', reason: '', priority: 'Medium', decided_at: '2026-11-25T08:00:00Z', created_at: '2026-11-25T07:00:00Z', member_id: 'm9', lead_id: null, name: 'Sunil' },
  { id: 'h2', kind: 'task', status: 'approved', title: 'Call Priya', body: '', final_body: null, reason: '', priority: 'Low', decided_at: '2026-11-25T08:00:00Z', created_at: '2026-11-25T07:00:00Z', member_id: null, lead_id: 'l1', name: 'Priya' },
  { id: 'h3', kind: 'message', status: 'rejected', title: 'Nudge', body: 'x', final_body: null, reason: '', priority: 'Low', decided_at: '2026-11-24T08:00:00Z', created_at: '2026-11-24T07:00:00Z', member_id: 'm2', lead_id: null, name: 'Anil' },
  { id: 'h4', kind: 'message', status: 'expired', title: 'Old', body: 'x', final_body: null, reason: '', priority: 'Low', decided_at: '2026-11-20T08:00:00Z', created_at: '2026-11-13T07:00:00Z', member_id: null, lead_id: 'l3', name: 'Kiran' },
];
const page = async ({ status = ST_ON, inbox = INBOX, hist = HISTORY, fn = true } = {}) => {
  C.cacheClear();
  setFetch(() => (fn ? J(status) : J({ error: 'failed' }, 404)));
  setRpc((name, a) => (name === 'ai_status' ? status : name === 'ai_inbox' ? (a.p_which === 'history' ? hist : inbox) : null));
  return vCopilot();
};
reset();
let html = await page({ status: { enabled: false, allowed: false, limit: 40, used: 0, open: 0, configured: true } });
ok(/Not available for your gym yet/.test(html) && !/data-act="cpRun"/.test(html) && !/data-act="cpOn"/.test(html), 'not allowed by the platform admin: a clear message, nothing to press');
html = await page({ status: { enabled: false, allowed: true, limit: 40, used: 0, open: 0, configured: true } });
ok(/data-act="cpOn"/.test(html) && !/data-act="cpRun"/.test(html) && /never phone numbers/.test(html) && /press send in WhatsApp yourself/.test(html), 'allowed but off: explains what it does and offers Turn on');
html = await page();
ok(/data-act="cpRun"/.test(html) && /data-act="cpOff"/.test(html) && /7 \/ 40/.test(html) && /AI model/.test(html) && /Drafts waiting/.test(html), 'on: Suggest and Switch off, drafts waiting, runs used of the limit, writes with the AI model');
ok(/Ready-made templates/.test(await page({ status: { ...ST_ON, configured: false } })) && /No AI key saved yet/.test(await page({ status: { ...ST_ON, configured: false } })), 'no key saved: the page says drafts come from templates');
ok(!/Ready-made templates|AI model/.test((await page({ fn: false })).replace(/Suggest follow-ups/, '')) || /—/.test(await page({ fn: false })), 'key state unknown when only the database answered');
html = await page();
ok((html.match(/data-cp="/g) || []).length === 3 && (html.match(/data-act="cpApprove"/g) || []).length === 3 && (html.match(/data-act="cpReject"/g) || []).length === 3, 'one row per draft, each with Approve and Reject');
ok(/<textarea[^>]*data-cp-body="a1"[^>]*>Hi Rahul, your plan ends soon\.\nCome and renew\.<\/textarea>/.test(html), 'a message draft is an editable box holding the draft');
ok(!/data-cp-body="a2"/.test(html) && /class="cpmsg">Ask about the trial/.test(html) && /Add to Tasks/.test(html) && /due 30 Nov/.test(html), 'a to-do shows its note, its due date and "Add to Tasks", no edit box');
ok(!/<script|<img|<b>Priya/.test(html) && /&lt;img src=x onerror=alert\(1\)&gt;/.test(html) && /&lt;script&gt;alert\(1\)&lt;\/script&gt;/.test(html) && /&quot;&gt;&lt;img/.test(html), 'names, titles, reasons and drafts from the model or the database are escaped');
ok(/data-act="openMember" data-id="m1"/.test(html) && (html.match(/href="#leads"/g) || []).length === 2 && !/data-act="openMember" data-id="null"/.test(html), 'Open member for a member, a Leads link for a lead');
ok(/Plan ends on 29 Nov/.test(html) && /High/.test(html) && /WhatsApp message/.test(html) && /To-do/.test(html), 'reason, priority and kind are shown');
ok(!/\b9[0-9]{9}\b/.test(html) && !/wa\.me/.test(html), 'the page lists no phone number and no WhatsApp link before approval');
html = await page({ inbox: [] }); ok(/No drafts to review/.test(html) && /Suggest follow-ups/.test(html), 'empty inbox invites a run');
CTX.locked = true; html = await page();
ok((html.match(/data-act="cp(Approve|Reject|Run|Off)"[^>]*disabled/g) || []).length === 8, 'a locked gym cannot approve, reject, run or switch off'); CTX.locked = false;
U.cp.t = 'history'; html = await page();
ok((html.match(/data-cp-hist="/g) || []).length === 4 && !/<textarea/.test(html) && !/data-act="cpApprove"/.test(html) && /Approved/.test(html) && /Rejected/.test(html) && /Expired/.test(html), 'history lists decided drafts with no edit box and no approve button');
ok(/class="cpmsg">Hi Sunil, &lt;b&gt;please&lt;\/b&gt; pay\./.test(html) && (html.match(/data-act="cpCopy"/g) || []).length === 1 && /data-act="cpCopy" data-id="h1"/.test(html), 'only an approved message shows its final text, with a Copy button');
html = await page({ hist: [] }); ok(/Nothing decided yet/.test(html), 'empty history');
U.cp.t = 'proposed';
// a missing database function is "being set up"; any other error reaches the page's error card
C.cacheClear(); setFetch(() => J({ error: 'failed' }, 404)); setRpc(() => { throw new C.ApiError('x', 404, 'PGRST202'); });
html = await vCopilot(); ok(/Being set up/.test(html) && !/data-act="cpRun"/.test(html), 'not installed: "Being set up"');
setRpc(() => { throw new C.ApiError('boom', 500, 'XX000'); }); err = null; try { await vCopilot(); } catch (e) { err = e; } ok(err && err.status === 500, 'a real failure is not hidden as "being set up"');
C.setLang('hi'); html = await page(); ok(/AI कोपायलट/.test(html) && /फ़ॉलो-अप सुझाएँ/.test(html) && /मंज़ूर करें/.test(html) && /नामंज़ूर/.test(html), 'the page reads in Hindi'); C.setLang('en');

// ---------- text the owner already changed survives a refresh ----------
reset(); const onInput = listeners.filter(([t]) => t === 'input').map(([, f]) => f);
ok(onInput.length === 1, 'one input listener keeps edits');
onInput[0]({ target: { dataset: { cpBody: 'a1' }, value: 'My own words' } }); onInput[0]({ target: { dataset: {}, value: 'x' } }); onInput[0]({ target: null });
html = await page(); ok(/data-cp-body="a1"[^>]*>My own words<\/textarea>/.test(html) && /data-cp-body="a3"[^>]*>&lt;script/.test(html), 'an edited draft keeps the owner text, others keep the draft');
onInput[0]({ target: { dataset: { cpBody: 'gone' }, value: 'old' } }); html = await page(); ok(!CP_EDITS.has('gone') && CP_EDITS.has('a1'), 'edits for drafts that are no longer open are dropped');

// ---------- approve and reject ----------
const mkRow = (id, text) => { const ta = text === null ? null : { value: text, dataset: { cpBody: id } };  // null: a to-do has no edit box
   const btns = [{ disabled: false }, { disabled: false }, { disabled: false }]; return { ta, btns, el: { dataset: { cp: id }, querySelector: (s) => (s === '[data-cp-body]' ? ta : null), querySelectorAll: (s) => (s === 'button' ? btns : []) } }; };
reset(); rpcs = []; let R0 = C.getRenders();
ROWS = [mkRow('a1', 'Edited text here')];
setRpc(() => ({ ok: true, status: 'approved', kind: 'message', text: 'Edited text here', phone: '919785300123', name: 'Rahul <b>', member_id: 'm1', lead_id: null }));
CP_EDITS.set('a1', 'Edited text here');
await cpDecide('a1', 'approve');
ok(rpcs.length === 1 && rpcs[0][0] === 'ai_decide' && rpcs[0][1].p_id === 'a1' && rpcs[0][1].p_decision === 'approve' && rpcs[0][1].p_body === 'Edited text here', 'approve sends the id, the decision and the text as edited');
ok(ROWS[0].btns.every((b) => b.disabled) && !CP_EDITS.has('a1') && CP_BUSY.size === 0 && C.getRenders() === R0 + 1, 'buttons lock while it runs, the saved edit is forgotten, the list refreshes');
const md = MODALS_SEEN[0];
ok(md && /Approved/.test(md.title) && /Nothing has been sent yet/.test(md.body) && /Edited text here/.test(md.body) && /Rahul &lt;b&gt;/.test(md.body), 'a message approval opens the send step, with the final text and an escaped name');
ok(/href="https:\/\/wa\.me\/919785300123\?text=Edited%20text%20here"/.test(md.footer) && /target="_blank" rel="noopener"/.test(md.footer) && />WhatsApp</.test(md.footer), 'the send step is a real WhatsApp link to the approved number and text, opened in a new tab');
FAKE.done.onclick(); ok(C.getClosed() === 1, 'Done closes the send step');
let copied = null; Object.defineProperty(globalThis, 'navigator', { value: { clipboard: { writeText: async (t) => { copied = t; } } }, configurable: true });
await FAKE.copy.onclick(); ok(copied === 'Edited text here' && /Copied/.test(TOASTS[TOASTS.length - 1][0]), 'Copy text copies the approved text');
Object.defineProperty(globalThis, 'navigator', { value: { clipboard: { writeText: async () => { throw new Error('denied'); } } }, configurable: true });
await FAKE.copy.onclick(); ok(TOASTS[TOASTS.length - 1][1] === 'bad', 'a refused copy says so');

reset(); rpcs = []; ROWS = [mkRow('a2', null)]; setRpc(() => ({ ok: true, status: 'approved', kind: 'task', task_id: 't1' }));
await cpDecide('a2', 'approve');
ok(!('p_body' in rpcs[0][1]) && MODALS_SEEN.length === 0 && /Added to Tasks/.test(TOASTS[0][0]), 'a to-do sends no text, opens no WhatsApp step, and says it went to Tasks');

reset(); rpcs = []; ROWS = [mkRow('a1', 'x')]; setRpc(() => ({ ok: true, status: 'rejected', kind: 'message' }));
await cpDecide('a1', 'reject');
ok(rpcs[0][1].p_decision === 'reject' && !('p_body' in rpcs[0][1]) && MODALS_SEEN.length === 0 && /Rejected/.test(TOASTS[0][0]), 'reject sends no text and opens nothing');

reset(); rpcs = []; ROWS = [mkRow('a1', '   \n ')]; setRpc(() => ({}));
await cpDecide('a1', 'approve'); ok(rpcs.length === 0 && TOASTS[0][1] === 'bad' && /message is empty/i.test(TOASTS[0][0]) && CP_BUSY.size === 0 && !ROWS[0].btns.some((b) => b.disabled), 'an empty message is stopped on the page: no call, buttons stay usable');
await cpDecide('a1', 'reject'); ok(rpcs.length === 1, 'an empty draft can still be rejected');

// a second tap while the first is running does nothing; a refusal refreshes the list and unlocks the row
reset(); rpcs = []; ROWS = [mkRow('a1', 'hello')]; let release; setRpc(() => new Promise((res) => { release = res; }));
const p1 = cpDecide('a1', 'approve'); const p2 = cpDecide('a1', 'approve'); await Promise.resolve();
release({ ok: true, status: 'approved', kind: 'message', text: 'hello', phone: '919785300123', name: 'R' }); await Promise.all([p1, p2]);
ok(rpcs.length === 1 && MODALS_SEEN.length === 1, 'a double tap decides once and opens one send step');
for (const [msg, re] of [['action already decided', /already handled/], ['member has opted out of WhatsApp', /opted out/], ['phone number is not valid', /not valid/], ['message is empty', /empty/], ['member not found', /no longer/]]) {
  reset(); rpcs = []; ROWS = [mkRow('a1', 'hello')]; R0 = C.getRenders(); setRpc(() => { throw new C.ApiError(msg, 400, 'P0001'); });
  await cpDecide('a1', 'approve');
  ok(TOASTS[0][1] === 'bad' && re.test(TOASTS[0][0]) && MODALS_SEEN.length === 0 && C.getRenders() === R0 + 1 && CP_BUSY.size === 0, 'refusal "' + msg + '" is explained, nothing opens, the list refreshes');
}
reset(); rpcs = []; setRpc(() => ({})); await cpDecide('', 'approve'); await cpDecide(undefined, 'reject'); ok(rpcs.length === 0, 'no id, no call');
reset(); rpcs = []; ROWS = []; setRpc(() => ({ ok: true, status: 'rejected', kind: 'task' })); await cpDecide('zz', 'reject'); ok(rpcs.length === 1, 'a row that left the screen can still be decided');

// copy from the history
reset(); copied = null; Object.defineProperty(globalThis, 'navigator', { value: { clipboard: { writeText: async (t) => { copied = t; } } }, configurable: true });
HIST = [{ dataset: { cpHist: 'h1' }, querySelector: (s) => (s === '.cpmsg' ? { textContent: 'Hi Sunil, pay.' } : null) }, { dataset: { cpHist: 'h2' }, querySelector: () => null }];
cpCopy('h1'); await Promise.resolve(); await Promise.resolve(); ok(copied === 'Hi Sunil, pay.', 'Copy text in the history copies the approved text'); copied = null; cpCopy('h2'); cpCopy('nope'); await Promise.resolve(); ok(copied === null, 'no text, nothing copied');

// ---------- run ----------
reset(); calls = [];
setFetch(() => J({ ok: true, source: 'model', added: 3, skipped: 1, open: 3, summary: 'Three people need a call.' })); R0 = C.getRenders(); U.cp.t = 'history';
await cpRun();
ok(calls.length === 1 && calls[0].body.action === 'suggest' && /3 new drafts to review, 1 skipped/.test(TOASTS[0][0]) && C.getLast().summary === 'Three people need a call.' && C.getLast().source === 'model' && U.cp.t === 'proposed' && C.getRenders() === R0 + 1, 'a run shows how many drafts came, remembers the summary, switches to the review tab and refreshes');
html = await page(); ok(/Last run/.test(html) && /Three people need a call\./.test(html) && !/written from templates/.test(html), 'the last run summary is shown');
reset(); setFetch(() => J({ ok: true, source: 'template', added: 1, skipped: 0, summary: 'One call.' })); await cpRun(); ok(/1 new draft to review$/.test(TOASTS[0][0]), 'singular'); html = await page(); ok(/written from templates/.test(html), 'a template run says so');
reset(); setFetch(() => J({ ok: true, empty: true, source: 'none', added: 0, skipped: 0, summary: '' })); R0 = C.getRenders(); await cpRun(); ok(/Nobody needs a follow-up/.test(TOASTS[0][0]) && TOASTS[0][1] === 'ok', 'nobody to follow up: said calmly, not as an error');
for (const [body, status, re] of [[{ error: 'limit', limit: 12 }, 429, /12 runs/], [{ error: 'full', open: 30 }, 409, /30 drafts/], [{ error: 'disabled' }, 403, /Turn the copilot on/], [{ error: 'not_allowed' }, 403, /not allowed/], [{ error: 'closed' }, 403, /Renew/], [{}, 404, /not installed/], [{}, 500, /could not run/]]) {
  reset(); setFetch(() => J(body, status)); R0 = C.getRenders(); await cpRun();
  ok(TOASTS.length === 1 && TOASTS[0][1] === 'bad' && re.test(TOASTS[0][0]) && C.getRenders() === R0, 'run refusal ' + JSON.stringify(body) + '/' + status + ' is explained and changes nothing');
}
reset(); setFetch(() => { throw new Error('offline'); }); await cpRun(); ok(TOASTS.length === 1 && TOASTS[0][1] === 'bad', 'no connection is explained');
reset(); calls = []; let finish; setFetch(() => new Promise((res) => { finish = () => res(J({ ok: true, source: 'model', added: 1, skipped: 0, summary: '' })); }));
const r1 = cpRun(); const r2 = cpRun(); await Promise.resolve(); await Promise.resolve(); finish(); await Promise.all([r1, r2]); ok(calls.length === 1, 'a double tap on Suggest starts one run');
// while it runs the button is locked and a "Working" line shows; afterwards both are back, even after a failure
const BTN = { disabled: false, attrs: {}, setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute(k) { delete this.attrs[k]; } }, WORK = { hidden: true };
doc.querySelector = (q) => (q === '#cpRun' ? BTN : q === '#cpWork' ? WORK : null);
for (const failing of [false, true]) {
  reset(); calls = []; let during = null;
  setFetch(() => { during = [BTN.disabled, WORK.hidden, BTN.attrs['aria-busy']]; if (failing) throw new Error('offline'); return J({ ok: true, source: 'model', added: 1, skipped: 0, summary: '' }); });
  await cpRun();
  ok(during[0] === true && during[1] === false && during[2] === 'true' && BTN.disabled === false && WORK.hidden === true && !('aria-busy' in BTN.attrs) && calls.length === 1, 'the run button locks while it works and is usable again' + (failing ? ' after a failure' : ''));
}
doc.querySelector = () => null;
html = await page(); ok(/id="cpWork"[^>]*hidden/.test(html), 'the Working line is on the page, hidden until a run');

// ---------- switch on and off ----------
reset(); rpcs = []; setRpc(() => null); globalThis.confirm = () => true;
R0 = C.getRenders(); await cpToggle(true); ok(rpcs[0][0] === 'ai_set_settings' && rpcs[0][1].p_enabled === true && C.getRenders() === R0 + 1 && /on/i.test(TOASTS[0][0]), 'Turn on');
globalThis.confirm = () => false; rpcs = []; await cpToggle(false); ok(rpcs.length === 0, 'Switch off asks first, and a No changes nothing');
globalThis.confirm = () => true; await cpToggle(false); ok(rpcs[0][1].p_enabled === false, 'Switch off');
setRpc(() => { throw new C.ApiError('gym is locked', 403, '42501'); }); TOASTS.length = 0; R0 = C.getRenders(); await cpToggle(true); ok(TOASTS[0][1] === 'bad' && /renew/i.test(TOASTS[0][0]) && C.getRenders() === R0, 'a locked gym is told to renew, the page does not pretend it worked');

// ---------- platform admin ----------
reset(); rpcs = []; Q.overview = async () => [{ gym_id: 'g1', name: 'Royal <i>Gym</i>' }];
setRpc((name) => (name === 'ai_status' ? { enabled: false, allowed: false, limit: 40, used: 0, open: 0 } : null));
FAKE.ops = [{ dataset: { o: '1' }, disabled: false }, { dataset: { o: '0' }, disabled: false }]; FAKE.limit = { value: '60' };   // the buttons exist when the form opens
await copilotGymForm('g1');
let mo = MODALS_SEEN[0];
ok(mo.title.startsWith('Royal <i>Gym</i>') && /<h2>\$\{esc\(title\)\}<\/h2>/.test(rd('src/b-ui.js')) && /NOT allowed/.test(mo.body) && /value="40"/.test(mo.body) && /Allow AI/.test(mo.footer) && /data-o="0" disabled/.test(mo.footer) && /never sent by the server/.test(mo.body), 'a gym with AI off: shows the limit, offers Allow AI, Stop AI is disabled, explains nothing is sent by the server');
rpcs = []; setRpc(() => null);
await FAKE.ops[0].onclick();
ok(rpcs.length === 1 && rpcs[0][0] === 'ai_super_set' && JSON.stringify(rpcs[0][1]) === JSON.stringify({ p_gym: 'g1', p_allowed: true, p_limit: 60 }) && C.getClosed() >= 1, 'Allow AI sends the gym, true and the limit, then closes');
for (const bad of ['0', '501', 'abc', '']) { rpcs = []; FAKE.limit = { value: bad }; FAKE.ops[0].disabled = false; await FAKE.ops[0].onclick(); ok(rpcs.length === 0 && TOASTS[TOASTS.length - 1][1] === 'bad' && !FAKE.ops[0].disabled, 'limit "' + bad + '" is refused on the page'); }
rpcs = []; FAKE.limit = { value: '9999' }; await FAKE.ops[1].onclick(); ok(JSON.stringify(rpcs[0][1]) === JSON.stringify({ p_gym: 'g1', p_allowed: false, p_limit: null }), 'Stop AI sends false and no limit, whatever the box says');
FAKE.limit = { value: '500' }; rpcs = []; FAKE.ops[0].disabled = false; await FAKE.ops[0].onclick(); ok(rpcs[0][1].p_limit === 500, '500 is the top of the range');
FAKE.limit = { value: '1' }; rpcs = []; FAKE.ops[0].disabled = false; await FAKE.ops[0].onclick(); ok(rpcs[0][1].p_limit === 1, '1 is the bottom of the range');
setRpc(() => { throw new C.ApiError('not allowed', 403, '42501'); }); FAKE.limit = { value: '40' }; FAKE.ops[0].disabled = false; await FAKE.ops[0].onclick(); ok(FAKE.ops[0].disabled === false, 'after a refusal the button can be pressed again');
MODALS_SEEN.length = 0; setRpc(() => ({ enabled: true, allowed: true, limit: 80, used: 3, open: 1 })); await copilotGymForm('g1'); mo = MODALS_SEEN[0];
ok(/ALLOWED/.test(mo.body) && /turned it on/.test(mo.body) && /value="80"/.test(mo.body) && /Save limit/.test(mo.footer) && !/data-o="0" disabled/.test(mo.footer), 'a gym with AI on: Save limit and Stop AI');
MODALS_SEEN.length = 0; TOASTS.length = 0; setRpc(() => { throw new C.ApiError('x', 404, 'PGRST202'); }); await copilotGymForm('g1'); ok(MODALS_SEEN.length === 0 && /not installed/i.test(TOASTS[0][0]), 'not installed: a message, no empty form');
MODALS_SEEN.length = 0; await copilotGymForm('nope'); ok(MODALS_SEEN.length === 0, 'an unknown gym opens nothing');

// ---------- friendly errors for what the database raises ----------
const sql = rd('supabase/migrations/20261126_ai_gate.sql');
const raised = [...sql.matchAll(/raise exception '([^']+)'/g)].map((m) => m[1]);
const generic = /Could not complete this|यह नहीं हो सका/;
['action already decided', 'action not found', 'AI is off', 'message is empty', 'member has opted out of WhatsApp', 'phone number is not valid', 'member not found', 'lead not found', 'limit must be 1 to 500', 'gym is locked'].forEach((m) => {
  ok(raised.includes(m), 'the migration really raises "' + m + '"');
  C.setLang('en'); const en = friendlyError({ message: m, code: 'P0001' }); C.setLang('hi'); const hi = friendlyError({ message: m, code: 'P0001' }); C.setLang('en');
  ok(!generic.test(en) && !generic.test(hi) && en !== hi, '"' + m + '" has its own message in both languages');
});
ok(/That item was already handled/.test(friendlyError({ message: 'action not found or already decided' })) && /That draft was already handled/.test(friendlyError({ message: 'action already decided' })), 'the AI operator message is not taken over by the copilot ones');
ok(/permission/.test(friendlyError({ message: 'not allowed', code: '42501' })), 'a plain "not allowed" is still a permission message');

// ---------- wired into the app ----------
const boot = rd('src/d-boot.js'), sup = rd('src/c2-super.js'), build = rd('build.sh'), css = rd('public/style.css'), page42 = rd('src/c42-copilot.js');
const acts = [...new Set([...page42.matchAll(/data-act="(\w+)"/g)].map((m) => m[1]))].filter((a) => !['openMember'].includes(a));
acts.forEach((a) => ok(new RegExp('\\b' + a + ': ').test(boot), 'ACTIONS has ' + a));
ok(/copilotGym: \(d\) => copilotGymForm\(d\.id\)/.test(boot) && /data-act="copilotGym"/.test(sup), 'the platform admin has the copilot button and its handler');
ok(/cpT: \(v\) =>/.test(boot) && /chipsHtml\('cpT'/.test(page42), 'the tabs have a handler');
ok(/src\/c41-operator\.js src\/c42-copilot\.js src\/c43-profile\.js/.test(build), 'the file is built, after the operator and before the profile');
const navGym = boot.split('\n').find((l) => /\['operator', 'pulse'/.test(l)) || '';
ok(/\['copilot', 'pulse', 'AI copilot', 'AI कोपायलट', vCopilot, 'insights'\]/.test(navGym) && (boot.match(/vCopilot/g) || []).length === 1, 'the page is in the gym admin menu only');
['.cpi', '.cpmain', '.cpmsg', '.cpact'].forEach((c) => ok(css.includes(c), 'style for ' + c));
ok(!/[^\x00-\x7F]/.test(page42.replace(/[\u0900-\u097F\u2026\u00b7\u2014\u2192]/g, '')), 'only Hindi and a few typographic marks beyond ASCII');
ok(!/innerHTML\s*=|insertAdjacentHTML|eval\(|new Function|document\.write/.test(page42), 'the page builds strings for the shared renderer and never writes the DOM itself');
// ---------- gaps found by mutation testing ----------
reset(); C.cacheClear(); setRpc(() => ({ not: 'a list' }));
{ const nl = await Q.aiInbox('proposed'); ok(Array.isArray(nl) && nl.length === 0, 'an inbox answer that is not a list is shown as an empty list'); }
html = await page({ status: { ...ST_ON, configured: null } });
ok(!/No AI key saved yet/.test(html) && !/Ready-made templates/.test(html), 'when the function cannot say whether a key is saved the page does not claim there is none');
ok(!/No AI key saved yet/.test(await page({ status: { ...ST_ON, configured: true } })), 'a saved key shows no warning');
{ reset(); let inboxReads = 0;
  setFetch((url, o, b) => (b && b.action === 'suggest' ? J({ ok: true, added: 1, skipped: 0, source: 'model', summary: 'x', remaining: 30 }) : J(ST_ON)));
  setRpc((name) => { if (name === 'ai_inbox') { inboxReads++; return INBOX; } return name === 'ai_status' ? ST_ON : null; });
  await vCopilot(); const before = inboxReads; await vCopilot(); ok(inboxReads === before, 'the list is cached between two visits');
  await cpRun(); await vCopilot(); ok(inboxReads === before + 1, 'after a run the list is read again from the database'); }
html = await page({ inbox: [{ ...INBOX[0], name: null }] }); ok(/Unknown/.test(html), 'a draft whose person has no name still shows a label');
U.cp.t = 'history'; html = await page({ hist: [{ ...HISTORY[2], final_body: 'LEAKED-TEXT' }] });
ok(!/LEAKED-TEXT/.test(html) && !/data-act="cpCopy"/.test(html), 'a rejected draft never shows or offers to copy a text'); U.cp.t = 'proposed';
{ reset(); Q.overview = async () => [{ gym_id: 'g1', name: 'Royal Gym' }];
  setRpc((name) => (name === 'ai_status' ? { enabled: true, allowed: true, limit: 40, used: 0, open: 0 } : null));
  FAKE.ops = [{ dataset: { o: '1' }, disabled: false }, { dataset: { o: '0' }, disabled: false }]; FAKE.limit = { value: '60' };
  await copilotGymForm('g1'); C.cacheSet('audit', Promise.resolve([])); C.cacheSet('other', Promise.resolve([]));
  await FAKE.ops[0].onclick(); ok(!C.cacheHas('audit') && C.cacheHas('other'), 'saving the limit refreshes the audit log and nothing else'); }

console.log(n + ' checks passed');
