# AI copilot (owner) and AI coach (member)

What exists, how it is switched on, what it can and cannot do. Written 2026-11-28.

## What the AI can do

| Feature | Who uses it | What it does | What it can never do |
|---|---|---|---|
| **Copilot** (`ai-copilot`, page "AI copilot") | gym owner | Looks at who needs a follow-up (plans ending, unpaid balance, members who stopped coming, cold leads) and writes a short Hinglish WhatsApp draft or a to-do for each. | Send a message. Change a member, lead, plan or payment. See a phone number, note or health detail. |
| **Coach** (`ai-coach`, member app) | member | Answers fitness and food questions in Hindi/Hinglish using the member's own plan, goal and equipment. Risky topics (injury, medicine, eating disorder, pregnancy) get a fixed safe answer without calling the model. | Give medical advice or diet for a health condition. Write to any table except its own chat log. |

## The approval gate (migration `20261126_ai_gate.sql`)

1. The platform admin **allows** AI for a gym (`ai_super_set`, default off) and sets a daily cap (1 to 500, default 40). AI costs money, so this is per gym.
2. The owner **switches it on** (`ai_set_settings`, default off).
3. A run (`ai_begin`) counts against the daily cap. If nothing needs a follow-up, or the run produces nothing usable, or storing the drafts fails, the unit is given back (`ai_refund`).
4. Drafts are stored as **proposals** (`ai_propose`): at most 30 open, they expire after 7 days (cron `ai-daily`, 03:40 UTC).
5. The owner reads, edits and **approves or rejects** each one (`ai_decide`). Approving a message returns the text and the number to the owner's screen; the owner taps WhatsApp and presses send there. Approving a to-do adds it to Tasks.
6. Nothing is sent by a server. The AI has no write path to business tables; the only tables it touches are `ai_actions` (proposals), `ai_usage` (counter) and, for the coach, `coach_messages`.

## What the model sees

First names, a handle (`e1`, `d2`, `i3`, `l4`) instead of any database id, and a few numbers (days left, amount, days late, days away, idle days, lead stage and source). Not phone numbers, not notes, not health data. Everything it writes is checked twice, in `supabase/functions/ai-copilot/lib.js` and again inside `ai_propose`:

- length 20 to 600 characters, Hindi or Hinglish
- no link, e-mail, UPI id or phone number
- no promise, discount, free offer or guarantee
- no health or medicine wording
- every number in the text must be one of that person's own numbers
- one message per person, at most 8 items and 2 to-dos per run

Anything that fails is dropped, never repaired. If the model is missing, fails or returns nothing usable, fixed Hinglish templates are used through the same checks and the reply says `source: template`.

## Secrets (set in Supabase Dashboard, Edge Functions, Secrets; never in the app or in chat)

| Name | Meaning |
|---|---|
| `AI_GATEWAY_API_KEY` | key for an OpenAI-compatible gateway |
| `AI_GATEWAY_MODEL` | model name at that gateway |
| `AI_GATEWAY_BASE_URL` | optional, default `https://ai-gateway.vercel.sh/v1` |

Without the first two, both features still work in a reduced way: the copilot uses templates, the coach says it is not active yet. The same three secrets are used by `ai-coach`, `ai-copilot` and `daily-summary`.

## Turning it on for a gym

```sql
-- as the platform admin, or from the app: Super admin, gym, "AI copilot", Allow AI
select public.ai_super_set(p_gym => '<gym id>', p_allowed => true, p_limit => 40);
-- the owner then presses "Turn on" on the AI copilot page
```

## Tests

| File | Checks | What it covers |
|---|---|---|
| `tests/copilot.test.mjs` | 79 | the lib: people list, prompt, parsing, every refusal rule, templates |
| `tests/copilot.fn.test.mjs` | 48 | the real edge function with a scripted database and gateway: auth, limits, refunds, template fallback |
| `tests/copilot.ui.test.mjs` | 145 | the owner page and the platform-admin form, including text escaping |
| `tests/coach*.test.mjs` | 40 + 15 + 21 | the coach prompt, voice and page |
| `supabase/tests` (scratch Postgres) | see that folder | the gate RPCs: who may call what, limits, expiry, no phone leaks |
| `tests/e2e.cjs` | 533 | seven browser sessions for the copilot (not installed, owner flow, edge cases, locked gym, phone width, platform admin, trainer) inside the full suite |

Mutation testing: 51 deliberate bugs in the copilot lib and function and 62 in the page were injected one at a time; the first run missed 16, tests were added for each, and a re-run caught all of them except one mutant that cannot change behaviour (an unreachable array check after `JSON.parse` of a `{...}` slice).

## Limits to be honest about

- A model can still write something odd that passes every rule above. That is why the owner reads each draft and presses send.
- The model's quality and cost depend on the gateway and model you choose; no model is bundled.
- Templates are plain and repeat; the model gives more varied text.
- WhatsApp sending from the server (the Meta Cloud API) is a separate path (`wa-dispatch`) and is not used by the copilot.
