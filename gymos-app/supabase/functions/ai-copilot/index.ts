import { createClient } from 'npm:@supabase/supabase-js@2';
import { buildMessages, parseModel, validate, templateItems, templateSummary, BEGIN_STATUS } from './lib.js';

// AI copilot for the gym owner: drafts follow-up WhatsApp messages and to-dos from the gym's own records.
//  - {action:'status'}   : is the copilot on for my gym, today's usage, open drafts, is a model configured (owner only).
//  - {action:'suggest'}  : look at who needs a follow-up and store drafts as PROPOSALS. Nothing is sent and nothing else is changed:
//                          the owner approves or rejects each draft in the app (ai_decide) and sends the WhatsApp message themselves.
// Everything the model may see comes from the database function ai_begin (first names and a few numbers; no phones, notes or health data),
// and every draft is checked here (lib.js) and again inside ai_propose. Both run as the signed-in owner, so the gym switch,
// the daily limit and the 30-open-drafts cap are enforced by the database, not by this function.
// The model sits behind an OpenAI-compatible gateway (AI_GATEWAY_* secrets, same as ai-coach). Without them, or when the model fails
// or returns nothing usable, fixed Hinglish templates are used, and the reply says so (source: 'template').

const URL_ = Deno.env.get('SUPABASE_URL')!;
const ANON = Deno.env.get('SUPABASE_ANON_KEY')!;
const SERVICE = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const GW_URL = (Deno.env.get('AI_GATEWAY_BASE_URL') || 'https://ai-gateway.vercel.sh/v1').replace(/\/+$/, '');
const GW_KEY = Deno.env.get('AI_GATEWAY_API_KEY') || '';
const GW_MODEL = Deno.env.get('AI_GATEWAY_MODEL') || '';
const CONFIGURED = Boolean(GW_KEY && GW_MODEL);

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });
const admin = () => createClient(URL_, SERVICE, { auth: { persistSession: false, autoRefreshToken: false } });

async function askModel(messages: unknown[]): Promise<string | null> {
  try {
    const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 40000);
    const r = await fetch(`${GW_URL}/chat/completions`, {
      method: 'POST', signal: ctl.signal,
      headers: { Authorization: `Bearer ${GW_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model: GW_MODEL, messages, max_tokens: 1800, temperature: 0.4 }),
    });
    clearTimeout(t);
    if (!r.ok) return null;
    const j = await r.json();
    const text = String(j?.choices?.[0]?.message?.content ?? '');
    return text.trim() ? text : null;
  } catch { return null; }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405);
  const auth = req.headers.get('Authorization') || '';
  if (!auth) return json({ error: 'sign_in' }, 401);
  let body: any = {}; try { body = await req.json(); } catch { /* empty */ }

  const sb = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false, autoRefreshToken: false } });
  const { data: u } = await sb.auth.getUser(auth.replace(/^Bearer\s+/i, ''));
  if (!u?.user) return json({ error: 'sign_in' }, 401);

  if (body.action === 'status') {
    const { data, error } = await sb.rpc('ai_status');
    if (error) return json({ error: error.code === '42501' ? 'not_allowed' : 'failed' }, error.code === '42501' ? 403 : 500);
    return json({ ...(data || { enabled: false, allowed: false }), configured: CONFIGURED });
  }

  if (body.action !== 'suggest') return json({ error: 'bad_action' }, 400);

  const { data: b, error: be } = await sb.rpc('ai_begin');
  if (be) return json({ error: be.code === '42501' ? 'not_allowed' : 'failed' }, be.code === '42501' ? 403 : 500);
  if (!b || b.error) return json({ error: b?.error || 'failed', limit: b?.limit, open: b?.open }, BEGIN_STATUS[b?.error as string] || 500);
  // nothing to follow up on: the database already gave today's unit back and no model is called
  if (b.empty) return json({ ok: true, empty: true, source: 'none', added: 0, skipped: 0, summary: '', headline: b.headline });

  const refund = async () => { try { await admin().rpc('ai_refund', { p_gym: b.gym_id }); } catch { /* best effort */ } };

  let source: 'model' | 'template' = 'template';
  let items: unknown[] = [];
  let summary = '';
  let modelNote = CONFIGURED ? '' : 'not_configured';
  if (CONFIGURED) {
    const raw = await askModel(buildMessages(b));
    if (raw === null) modelNote = 'model_unavailable';
    else {
      const v = validate(parseModel(raw), b);
      if (v.items.length) { source = 'model'; items = v.items; summary = v.summary; }
      else modelNote = 'model_unusable';
    }
  }
  if (source === 'template') { items = templateItems(b); summary = templateSummary(b); }
  if (!summary) summary = templateSummary(b);

  if (!items.length) { await refund(); return json({ ok: true, empty: true, source: 'none', added: 0, skipped: 0, summary: '', headline: b.headline, note: modelNote || 'nothing_usable' }); }

  const { data: r, error: pe } = await sb.rpc('ai_propose', { p: { items } });
  if (pe || !r) {
    await refund();
    return json({ error: pe?.code === '42501' ? 'not_allowed' : 'failed' }, pe?.code === '42501' ? 403 : 500);
  }
  return json({ ok: true, source, note: modelNote, summary, added: r.added, skipped: r.skipped, open: r.open, remaining: b.remaining, headline: b.headline });
});
