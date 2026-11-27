/* ================= AI copilot =================
   The owner presses "Suggest follow-ups". The Edge Function ai-copilot reads a small snapshot from the database (first names,
   days, amounts; never phone numbers, notes or health details), asks the model to pick people and write short drafts,
   and stores them as PROPOSALS (supabase/migrations/20261126_ai_gate.sql). Without a model key the same function fills in fixed templates.
   Nothing here sends anything and nothing changes a member, lead or invoice:
     - Approve on a WhatsApp draft returns the text and the number, and the owner taps WhatsApp and presses send there.
     - Approve on a to-do adds it to Tasks.
     - Reject throws it away. Drafts nobody decides expire after 7 days.
   Two switches must be on: the platform admin allows AI for the gym (it costs money), then the owner turns it on. */
U.cp = { t: 'proposed' };
let CP_LAST = null;                 // what the last run said (kept for this visit only)
const CP_EDITS = new Map();         // text the owner already changed in a draft, so a refresh does not throw it away
const CP_BUSY = new Set();
let CP_RUNNING = false;
const cpMissing = (e) => !!e && (e.status === 404 || e.code === 'PGRST202' || e.code === '42883');

async function copilotFn(body) {
  if (SESSION && SESSION.expires_at && SESSION.expires_at - 30 < Date.now() / 1000) await refreshSession();
  const res = await rawFetch('/functions/v1/ai-copilot', { method: 'POST', headers: { apikey: CFG.key, Authorization: 'Bearer ' + (SESSION && SESSION.access_token), 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const j = await res.json().catch(() => ({}));
  if (res.status === 401) { saveSession(null); if (typeof onSignedOut === 'function') onSignedOut(); throw new ApiError('session expired', 401, 'jwt'); }
  if (!res.ok && !j.error) j.error = 'failed';
  j.http = res.status;
  return j;
}
/* the function knows whether a model key is saved; the database knows the switches. If the function is not there yet, ask the database alone. */
async function cpStatus() {
  const j = await copilotFn({ action: 'status' }).catch((e) => { if (e && e.status === 401) throw e; return null; });
  if (j && !j.error && typeof j.allowed === 'boolean') return j;
  const r = await DB.rpc('ai_status', {});
  return { enabled: !!(r && r.enabled), allowed: !!(r && r.allowed), limit: (r && r.limit) || 40, used: (r && r.used) || 0, open: (r && r.open) || 0, configured: null };
}
Q.aiInbox = (which) => cached('aiInbox:' + which, async () => { const r = await DB.rpc('ai_inbox', { p_which: which }); return Array.isArray(r) ? r : []; });
const cpBust = () => bust('aiInbox:proposed', 'aiInbox:history');

const CP_KIND = { message: ['WhatsApp message', 'WhatsApp संदेश', 'info'], task: ['To-do', 'काम', 'warn'] };
const CP_PRIO = { High: ['High', 'ज़्यादा', 'bad'], Medium: ['Medium', 'मध्यम', 'warn'], Low: ['Low', 'कम', 'mute'] };
const CP_STATE = { approved: ['Approved', 'मंज़ूर', 'ok'], rejected: ['Rejected', 'नामंज़ूर', 'mute'], expired: ['Expired', 'समय निकल गया', 'mute'] };
const cpPick = (map, k, fallbackTone) => { const x = map[k]; return x ? badge(L(x[0], x[1]), x[2]) : badge(String(k || ''), fallbackTone || 'mute'); };

/* what the person sees when a run fails; r is the function's answer */
function cpErrText(r) {
  const e = r && r.error;
  if (e === 'closed') return L('Subscription expired. Renew to use the copilot.', 'सब्सक्रिप्शन खत्म हो गया है। कोपायलट चलाने के लिए रिन्यू करें।');
  if (e === 'not_allowed') return L('The AI copilot is not allowed for your gym yet. Ask the platform admin.', 'आपके जिम के लिए AI कोपायलट अभी अनुमत नहीं है। प्लेटफ़ॉर्म एडमिन से कहें।');
  if (e === 'disabled') return L('Turn the copilot on first.', 'पहले कोपायलट चालू करें।');
  if (e === 'full') return L(`You already have ${Number(r.open) || 30} drafts waiting. Approve or reject some first.`, `आपके ${Number(r.open) || 30} मसौदे पहले से इंतज़ार में हैं। पहले कुछ मंज़ूर या नामंज़ूर करें।`);
  if (e === 'limit') return L(`Today's limit of ${Number(r.limit) || 40} runs is used up. Try again tomorrow.`, `आज की ${Number(r.limit) || 40} रन की सीमा पूरी हो गई। कल फिर कोशिश करें।`);
  if (r && r.http === 404) return L('The copilot service is not installed yet. Please check back soon.', 'कोपायलट सेवा अभी लगी नहीं है। कृपया थोड़ी देर बाद देखें।');
  return L('The copilot could not run. Try again in a minute.', 'कोपायलट चल नहीं सका। एक मिनट बाद फिर कोशिश करें।');
}

function cpNameOf(r) { return r.name || L('Unknown', 'अज्ञात'); }
function cpOpenBtns(r) {
  return (r.member_id ? `<button type="button" class="btn sm" data-act="openMember" data-id="${esc(r.member_id)}">${esc(L('Open member', 'सदस्य खोलें'))}</button>` : '')
    + (r.lead_id ? `<a class="btn sm" href="#leads">${esc(L('Open leads', 'लीड्स खोलें'))}</a>` : '');
}

function cpRowHtml(r, lock) {
  const isMsg = r.kind === 'message', edited = CP_EDITS.get(r.id), body = edited !== undefined ? edited : (r.body || ''), who = cpNameOf(r);
  const due = r.due_on ? ` · ${L('due', 'तारीख़')} ${fmtShort(r.due_on)}` : '';
  return `<li class="cpi" data-cp="${esc(r.id)}">${avatar(who)}<div class="cpmain">
    <div><b class="cpt">${esc(who)}</b> ${cpPick(CP_KIND, r.kind, 'info')} ${cpPick(CP_PRIO, r.priority, 'mute')}</div>
    <div class="cpt2">${esc(r.title)}${esc(due)}</div>
    ${r.reason ? `<small class="muted">${esc(r.reason)}</small>` : ''}
    ${isMsg ? `<textarea class="in" data-cp-body="${esc(r.id)}" rows="4" maxlength="1000" aria-label="${esc(L('Message draft for', 'मसौदा, इनके लिए:') + ' ' + who)}">${esc(body)}</textarea>` : (r.body ? `<div class="cpmsg">${esc(r.body)}</div>` : '')}
    <div class="cpact"><button type="button" class="btn sm primary" data-act="cpApprove" data-id="${esc(r.id)}"${lock}>${esc(isMsg ? L('Approve', 'मंज़ूर करें') : L('Add to Tasks', 'काम में जोड़ें'))}</button><button type="button" class="btn sm" data-act="cpReject" data-id="${esc(r.id)}"${lock}>${esc(L('Reject', 'नामंज़ूर'))}</button>${cpOpenBtns(r)}</div>
  </div></li>`;
}
function cpHistHtml(r) {
  const who = cpNameOf(r), sent = r.kind === 'message' && r.status === 'approved' && r.final_body;
  return `<li class="cpi" data-cp-hist="${esc(r.id)}">${avatar(who)}<div class="cpmain">
    <div><b class="cpt">${esc(who)}</b> ${cpPick(CP_KIND, r.kind, 'info')} ${cpPick(CP_STATE, r.status, 'mute')} <small class="muted">${esc(fmtShort(r.decided_at || r.created_at))}</small></div>
    <div class="cpt2">${esc(r.title)}</div>
    ${sent ? `<div class="cpmsg">${esc(r.final_body)}</div>` : ''}
    <div class="cpact">${sent ? `<button type="button" class="btn sm" data-act="cpCopy" data-id="${esc(r.id)}">${ic('copy')} ${esc(L('Copy text', 'टेक्स्ट कॉपी करें'))}</button>` : ''}${cpOpenBtns(r)}</div>
  </div></li>`;
}

async function vCopilot() {
  const lock = CTX.locked ? ' disabled' : '';
  const head = (acts) => pageHead(L('Insights', 'जानकारी'), L('AI copilot', 'AI कोपायलट'), L('Finds who needs a follow-up and drafts the message. You read, edit and approve each draft. Nothing is sent by itself.', 'यह बताता है कि किसे फ़ॉलो-अप चाहिए और संदेश का मसौदा लिखता है। हर मसौदा आप पढ़ते, बदलते और मंज़ूर करते हैं। अपने आप कुछ नहीं भेजा जाता।'), acts);
  let st;
  try { st = await cpStatus(); }
  catch (e) {
    if (!cpMissing(e)) throw e;
    return head() + `<div class="card">${empty(L('Being set up', 'सेटअप हो रहा है'), L('The copilot is not installed for the app yet. Please check back soon.', 'कोपायलट अभी ऐप में लगा नहीं है। कृपया थोड़ी देर बाद देखें।'))}</div>`;
  }
  if (!st.allowed) {
    return head() + `<div class="card">${empty(L('Not available for your gym yet', 'आपके जिम के लिए अभी उपलब्ध नहीं'), L('The copilot costs money to run, so the platform admin switches it on gym by gym. Ask them to allow it for your gym.', 'कोपायलट चलाने में पैसे लगते हैं, इसलिए प्लेटफ़ॉर्म एडमिन इसे जिम-दर-जिम चालू करते हैं। उनसे अपने जिम के लिए चालू करने को कहें।'))}</div>`;
  }
  if (!st.enabled) {
    return head() + card(L('What it does', 'यह क्या करता है'), 'pulse', '', `<ul class="list">
      <li><div class="grow"><b>${esc(L('Plans ending soon', 'खत्म होते प्लान'))}</b><small>${esc(L('Members whose plan is about to end or just ended.', 'जिनका प्लान खत्म होने वाला है या अभी खत्म हुआ।'))}</small></div></li>
      <li><div class="grow"><b>${esc(L('Money pending', 'बाक़ी पैसा'))}</b><small>${esc(L('Members with an unpaid balance past the due date.', 'देय तारीख़ के बाद भी बकाया वाले सदस्य।'))}</small></div></li>
      <li><div class="grow"><b>${esc(L('Members who stopped coming', 'जो आना बंद कर चुके'))}</b><small>${esc(L('Active members with no visit for some days.', 'चालू सदस्य जो कुछ दिन से नहीं आए।'))}</small></div></li>
      <li><div class="grow"><b>${esc(L('Leads going cold', 'ठंडे पड़ते लीड्स'))}</b><small>${esc(L('Follow-up date reached, or no contact for a while.', 'फ़ॉलो-अप की तारीख़ आ गई, या कुछ समय से बात नहीं हुई।'))}</small></div></li></ul>
      <div style="padding:14px 18px 18px"><p class="muted" style="margin:0 0 12px">${esc(L('It sees first names, days and amounts only: never phone numbers, notes or health details. Every draft waits for your approval, and you press send in WhatsApp yourself.', 'यह सिर्फ़ पहला नाम, दिन और रक़म देखता है: फ़ोन नंबर, नोट या सेहत की जानकारी कभी नहीं। हर मसौदा आपकी मंज़ूरी का इंतज़ार करता है, और WhatsApp में भेजना आप खुद दबाते हैं।'))}</p>
      <button type="button" class="btn primary" data-act="cpOn"${lock}>${esc(L('Turn on', 'चालू करें'))}</button></div>`);
  }
  const which = U.cp.t === 'history' ? 'history' : 'proposed';
  const rows = await Q.aiInbox(which);
  if (which === 'proposed') { const keep = new Set(rows.map((r) => r.id)); for (const k of CP_EDITS.keys()) if (!keep.has(k)) CP_EDITS.delete(k); }
  const mode = st.configured === true ? L('AI model', 'AI मॉडल') : st.configured === false ? L('Ready-made templates', 'तैयार टेम्पलेट') : '—';
  const modeSub = st.configured === false ? esc(L('No AI key saved yet', 'अभी AI की सेव नहीं है')) : '';
  const last = CP_LAST ? `<div class="note"><b>${esc(L('Last run', 'पिछली रन'))}:</b> ${esc(CP_LAST.summary || (CP_LAST.empty ? L('Nobody needed a follow-up.', 'किसी को फ़ॉलो-अप की ज़रूरत नहीं थी।') : ''))}${CP_LAST.source === 'template' ? ` <span class="muted">(${esc(L('written from templates', 'टेम्पलेट से लिखा'))})</span>` : ''}</div>` : '';
  return head(`<button type="button" class="btn primary" id="cpRun" data-act="cpRun"${lock}>${ic('pulse')} ${esc(L('Suggest follow-ups', 'फ़ॉलो-अप सुझाएँ'))}</button><button type="button" class="btn" data-act="cpOff"${lock}>${esc(L('Switch off', 'बंद करें'))}</button>`)
    + `<p class="muted" id="cpWork" role="status" hidden style="margin:0 2px 12px">${esc(L('Working… this can take up to a minute.', 'काम चल रहा है… इसमें एक मिनट तक लग सकता है।'))}</p>`
    + `<div class="tiles">${tile(L('Drafts waiting', 'इंतज़ार में मसौदे'), String(st.open))}${tile(L('Runs today', 'आज की रन'), `${st.used} / ${st.limit}`)}${tile(L('Writes with', 'ऐसे लिखता है'), esc(mode), modeSub)}</div>`
    + last
    + chipsHtml('cpT', which, [['proposed', L('To review', 'देखने हैं'), which === 'proposed' ? rows.length : st.open], ['history', L('Done', 'निपट गए')]])
    + `<div class="card">${rows.length
      ? `<ul class="list">${rows.map((r) => (which === 'proposed' ? cpRowHtml(r, lock) : cpHistHtml(r))).join('')}</ul>`
      : empty(which === 'proposed' ? L('No drafts to review', 'देखने के लिए कोई मसौदा नहीं') : L('Nothing decided yet', 'अभी कुछ तय नहीं हुआ'), which === 'proposed' ? L('Press "Suggest follow-ups" to get drafts for the people who need a message today.', '"फ़ॉलो-अप सुझाएँ" दबाइए, आज जिन्हें संदेश चाहिए उनके मसौदे मिल जाएँगे।') : L('Drafts you approve or reject appear here for 90 days.', 'जो मसौदे आप मंज़ूर या नामंज़ूर करते हैं वे 90 दिन यहाँ दिखते हैं।'))}</div>`
    + `<p class="muted" style="margin:12px 2px">${esc(L('Drafts nobody decides expire after 7 days. The copilot never sends a message: you tap WhatsApp and press send.', 'जिन मसौदों पर कोई फ़ैसला न हो वे 7 दिन में हट जाते हैं। कोपायलट खुद कभी संदेश नहीं भेजता: आप WhatsApp दबाकर भेजते हैं।'))}</p>`;
}

/* ---------- run, approve, reject, switch ---------- */
async function cpRun() {
  if (CP_RUNNING) return;
  CP_RUNNING = true;
  const btn = $('#cpRun'), work = $('#cpWork');
  if (btn) { btn.disabled = true; btn.setAttribute('aria-busy', 'true'); }
  if (work) work.hidden = false;   // "Working…" line under the buttons
  try {
    const r = await copilotFn({ action: 'suggest' });
    if (r.error) { toast(cpErrText(r), 'bad'); return; }
    CP_LAST = { summary: r.summary || '', source: r.source, empty: !!r.empty };
    cpBust(); U.cp.t = 'proposed';
    if (r.empty) toast(L('Nobody needs a follow-up right now.', 'अभी किसी को फ़ॉलो-अप की ज़रूरत नहीं।'));
    else toast(L(`${r.added} new ${r.added === 1 ? 'draft' : 'drafts'} to review${r.skipped ? `, ${r.skipped} skipped` : ''}`, `${r.added} नए मसौदे देखने के लिए${r.skipped ? `, ${r.skipped} छोड़े गए` : ''}`));
    render();
  } catch (e) { if (!(e && e.status === 401)) toast(friendlyError(e), 'bad'); }
  finally { CP_RUNNING = false; const b = $('#cpRun'), w = $('#cpWork'); if (b) { b.disabled = false; b.removeAttribute('aria-busy'); } if (w) w.hidden = true; }
}
async function cpToggle(on) {
  if (!on && !confirm(L('Switch the AI copilot off? Drafts already waiting stay until you decide them or they expire.', 'AI कोपायलट बंद करें? जो मसौदे इंतज़ार में हैं वे तब तक रहेंगे जब तक आप फ़ैसला न करें या वे हट न जाएँ।'))) return;
  const ok = await act(() => DB.rpc('ai_set_settings', { p_enabled: on }), on ? L('Copilot is on', 'कोपायलट चालू है') : L('Copilot is off', 'कोपायलट बंद है'));
  if (ok !== null) { cpBust(); render(); }
}
const cpRow = (id) => $$('[data-cp]').find((el) => el.dataset.cp === id) || null;
function cpWhatsAppModal(r) {
  const m = openModal({
    title: L('Approved: send it on WhatsApp', 'मंज़ूर: WhatsApp पर भेजें'),
    body: `<p style="margin-top:0">${esc(L(`For ${r.name}. Nothing has been sent yet. Tap WhatsApp, check the message and press send there.`, `${r.name} के लिए। अभी कुछ भेजा नहीं गया है। WhatsApp दबाएँ, संदेश देखें और वहीं से भेजें।`))}</p><div class="cpmsg">${esc(r.text)}</div>`,
    footer: `<button type="button" class="btn" data-copy>${ic('copy')} ${esc(L('Copy text', 'टेक्स्ट कॉपी करें'))}</button><a class="btn wa primary" target="_blank" rel="noopener" href="${esc(waLink(r.phone, r.text))}">WhatsApp</a><button type="button" class="btn" data-done>${esc(L('Done', 'हो गया'))}</button>`,
  });
  $('[data-done]', m.el).onclick = () => m.close();
  $('[data-copy]', m.el).onclick = () => cpCopyText(r.text);
}
async function cpCopyText(text) {
  try { await navigator.clipboard.writeText(String(text || '')); toast(L('Copied', 'कॉपी हो गया')); }
  catch (e) { toast(L('Could not copy. Select the text and copy it.', 'कॉपी नहीं हो सका। टेक्स्ट चुनकर कॉपी करें।'), 'bad'); }
}
function cpCopy(id) { const el = $$('[data-cp-hist]').find((x) => x.dataset.cpHist === id), box = el && $('.cpmsg', el); if (box) cpCopyText(box.textContent); }

async function cpDecide(id, decision) {
  if (!id || CP_BUSY.has(id)) return;   // a double tap must not decide twice
  const row = cpRow(id), ta = row ? $('[data-cp-body]', row) : null, approve = decision === 'approve';
  if (approve && ta && !ta.value.trim()) { toast(L('The message is empty. Write something, or reject this draft.', 'संदेश खाली है। कुछ लिखिए, या यह मसौदा नामंज़ूर कर दीजिए।'), 'bad'); return; }
  CP_BUSY.add(id);
  if (row) $$('button', row).forEach((b) => { b.disabled = true; });
  try {
    const args = { p_id: id, p_decision: decision };
    if (approve && ta) args.p_body = ta.value;
    const r = await act(() => DB.rpc('ai_decide', args), approve ? null : L('Rejected', 'नामंज़ूर किया'));
    if (r && approve) {
      if (r.kind === 'message') cpWhatsAppModal(r);
      else toast(L('Added to Tasks', 'काम की सूची में जुड़ गया'));
    }
    if (r) CP_EDITS.delete(id);
    cpBust(); render();   // also after a refusal: another device may have decided this draft already
  } finally { CP_BUSY.delete(id); }
}
/* keep what the owner typed in a draft, so a refresh (another draft decided, language change) does not lose it */
document.addEventListener('input', (e) => { const t = e.target; if (t && t.dataset && t.dataset.cpBody) CP_EDITS.set(t.dataset.cpBody, t.value); });

/* ---------- platform admin: allow AI for a gym and set its daily cap ---------- */
async function copilotGymForm(id) {
  const g = (await Q.overview()).find((x) => x.gym_id === id); if (!g) return;
  const st = await DB.rpc('ai_status', { p_gym: id }).catch((e) => { if (e && e.status === 401) throw e; return null; });
  if (!st) { toast(L('The copilot is not installed yet.', 'कोपायलट अभी लगा नहीं है।'), 'bad'); return; }
  const m = openModal({
    title: `${g.name} · ${L('AI copilot', 'AI कोपायलट')}`,
    body: `<p style="margin-top:0">${esc(st.allowed ? L('AI is ALLOWED for this gym.', 'इस जिम के लिए AI अनुमत है।') : L('AI is NOT allowed for this gym.', 'इस जिम के लिए AI अनुमत नहीं है।'))} ${esc(st.enabled ? L('The owner has turned it on.', 'मालिक ने इसे चालू किया है।') : L('The owner has not turned it on.', 'मालिक ने इसे चालू नहीं किया।'))} ${esc(L(`Runs today ${st.used} of ${st.limit}; drafts waiting ${st.open}.`, `आज ${st.limit} में से ${st.used} रन; इंतज़ार में मसौदे ${st.open}।`))}</p>
      <label class="fl"><span>${esc(L('Runs per day for this gym (1 to 500)', 'इस जिम की रोज़ की रन (1 से 500)'))}</span><input class="in" id="cpLimit" type="number" min="1" max="500" value="${esc(String(st.limit || 40))}"></label>
      <div class="note">${esc(L('Each run asks the AI once and costs money on your AI gateway account. With no AI key saved (Edge Functions → Secrets: AI_GATEWAY_API_KEY and AI_GATEWAY_MODEL) the copilot still works, using fixed templates. Messages are never sent by the server: the owner approves each draft and sends it from WhatsApp.', 'हर रन में AI से एक बार पूछा जाता है और आपके AI गेटवे अकाउंट से पैसे लगते हैं। AI की सेव न हो (Edge Functions → Secrets: AI_GATEWAY_API_KEY और AI_GATEWAY_MODEL) तब भी कोपायलट तय टेम्पलेट से चलता है। संदेश सर्वर से कभी नहीं जाते: मालिक हर मसौदा मंज़ूर करके WhatsApp से खुद भेजता है।'))}</div>`,
    footer: `<button type="button" class="btn primary" data-o="1">${esc(st.allowed ? L('Save limit', 'सीमा सेव करें') : L('Allow AI', 'AI की अनुमति दें'))}</button><button type="button" class="btn ${st.allowed ? 'danger' : ''}" data-o="0"${st.allowed ? '' : ' disabled'}>${esc(L('Stop AI', 'AI बंद करें'))}</button>`,
  });
  $$('[data-o]', m.el).forEach((b) => (b.onclick = async () => {
    const limit = Math.round(Number($('#cpLimit', m.el).value)), allow = b.dataset.o === '1';
    if (allow && !(limit >= 1 && limit <= 500)) { toast(L('Limit must be 1 to 500.', 'सीमा 1 से 500 के बीच रखिए।'), 'bad'); return; }
    b.disabled = true;
    const ok = await act(() => DB.rpc('ai_super_set', { p_gym: id, p_allowed: allow, p_limit: allow ? limit : null }), L('Saved', 'सेव हुआ'));
    if (ok !== null) { bust('audit'); m.close(); render(); } else b.disabled = false;
  }));
}
