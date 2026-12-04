/* ================= Check-in by location (geo-fence) =================
   The owner sets a circle around the gym (supabase/migrations/20261202_geofence.sql). A member taps "I am at the gym":
   the phone reports where it is, the database measures the distance and decides. Nothing here decides anything:
   a changed app cannot talk the database into a check-in. Honest limit: a phone can fake its GPS with a mock-location
   app, so this stops casual remote check-ins, not a determined cheat. The distance of every such visit is stored.
   It is off until the owner switches it on. */
const geoOn = () => !!(CTX.gym && CTX.gym.geo_checkin && CTX.gym.geo_lat != null && CTX.gym.geo_lng != null);

const GEO_MSG = {
  off: ['Check-in by location is off at your gym. Please check in at the front desk.', 'आपके जिम में लोकेशन से चेक-इन बंद है। कृपया रिसेप्शन पर चेक-इन करें।'],
  gym_locked: ['Your gym\'s subscription has ended, so check-in is paused. Please ask the front desk.', 'आपके जिम का सब्सक्रिप्शन खत्म है, इसलिए चेक-इन रुका है। कृपया रिसेप्शन से पूछें।'],
  inactive: ['Your membership is not active. Renew it to check in.', 'आपकी सदस्यता चालू नहीं है। चेक-इन के लिए रिन्यू करें।'],
  weak_signal: ['The GPS signal is weak. Step outside or next to a window and try again.', 'GPS सिग्नल कमज़ोर है। बाहर या खिड़की के पास जाकर फिर कोशिश करें।'],
  bad_location: ['Could not read your location. Please try again.', 'आपकी लोकेशन पढ़ी नहीं जा सकी। कृपया फिर कोशिश करें।'],
  too_many: ['You have already checked in 4 times today.', 'आज आप 4 बार चेक-इन कर चुके हैं।'],
};
const geoRefusal = (r) => {
  if (r && r.reason === 'too_far') return L(`You are about ${r.distance_m} m from the gym. Check-in works within ${r.radius_m} m.`, `आप जिम से करीब ${r.distance_m} मीटर दूर हैं। चेक-इन ${r.radius_m} मीटर के अंदर होता है।`);
  const m = GEO_MSG[r && r.reason];
  return m ? L(m[0], m[1]) : L('Could not check you in. Please check in at the front desk.', 'चेक-इन नहीं हो सका। कृपया रिसेप्शन पर चेक-इन करें।');
};
const geoErrText = (e) => {
  const c = e && e.code;
  if (c === 1) return L('Location is blocked. Allow location for this app in your phone settings, then try again.', 'लोकेशन बंद है। फ़ोन की सेटिंग में इस ऐप को लोकेशन की अनुमति दें, फिर कोशिश करें।');
  if (c === 3) return L('Finding your location took too long. Please try again.', 'लोकेशन ढूँढने में बहुत समय लगा। कृपया फिर कोशिश करें।');
  if (c === 2) return L('Could not find your location. Step outside or next to a window and try again.', 'लोकेशन नहीं मिली। बाहर या खिड़की के पास जाकर फिर कोशिश करें।');
  return L('This phone cannot share its location here.', 'यह फ़ोन यहाँ लोकेशन नहीं दे पा रहा।');
};
const geoPosition = () => new Promise((res, rej) => {
  if (!navigator.geolocation) { rej({ code: 0 }); return; }
  navigator.geolocation.getCurrentPosition((p) => res({ lat: p.coords.latitude, lng: p.coords.longitude, acc: p.coords.accuracy }), (e) => rej(e), { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 });
});

/* member home: the button (only when the owner has switched the feature on) */
function geoCheckinCard(inNow) {
  if (!geoOn()) return '';
  if (inNow) return `<div class="banner ok" role="status" style="margin-bottom:14px">${esc(L('You are checked in today. Have a great workout!', 'आज आप चेक-इन हैं। शानदार वर्कआउट करें!'))}</div>`;
  return `<div class="card" style="padding:16px;margin-bottom:14px;display:flex;gap:12px;align-items:center;flex-wrap:wrap"><div class="grow" style="min-width:200px"><b>${esc(L('Check in', 'चेक-इन'))}</b><p class="muted" style="margin:4px 0 0">${esc(L('Tap when you reach the gym. Your phone shares its location once, only to measure the distance.', 'जिम पहुँचकर दबाएँ। आपका फ़ोन सिर्फ़ दूरी नापने के लिए एक बार लोकेशन भेजता है।'))}</p></div><button class="btn primary" data-act="geoCheckin"${CTX.locked ? ' disabled' : ''}>${ic('door')} ${esc(L('I am at the gym', 'मैं जिम में हूँ'))}</button></div>`;
}
let GEO_BUSY = false;
async function geoCheckin() {
  if (GEO_BUSY) return;   // a double tap must not ask twice
  GEO_BUSY = true;
  try {
    toast(L('Finding your location…', 'आपकी लोकेशन खोज रहे हैं…'));
    let p;
    try { p = await geoPosition(); } catch (e) { toast(geoErrText(e), 'bad'); return; }
    const r = await act(() => DB.rpc('member_geo_checkin', { p_lat: p.lat, p_lng: p.lng, p_accuracy: p.acc }));
    if (!r || r === true) return;   // act() already showed the error
    if (r.ok) { toast(r.already ? L('You are already checked in', 'आप पहले से चेक-इन हैं') : L('Checked in. Have a great workout!', 'चेक-इन हो गया। शानदार वर्कआउट करें!')); bust('visits'); render(); return; }
    toast(geoRefusal(r), 'bad');
  } finally { GEO_BUSY = false; }
}

/* owner: the settings card */
function geoSettingsCard() {
  const g = CTX.gym || {}, on = !!g.geo_checkin, has = g.geo_lat != null && g.geo_lng != null, lock = CTX.locked ? ' disabled' : '';
  const where = has ? `${Number(g.geo_lat).toFixed(5)}, ${Number(g.geo_lng).toFixed(5)}` : '';
  return card(L('Check-in by location', 'लोकेशन से चेक-इन'), 'door', '', `<ul class="list">
    <li><div class="grow"><b>${esc(L('Members check themselves in at the gym', 'सदस्य जिम पहुँचकर खुद चेक-इन करें'))}</b><small>${esc(on ? L(`On, within ${g.geo_radius_m || 150} m of the gym`, `चालू, जिम के ${g.geo_radius_m || 150} मीटर के अंदर`) : L('Off', 'बंद'))}</small></div>${badge(on ? L('On', 'चालू') : L('Off', 'बंद'), on ? 'ok' : 'mute')}</li>
    ${has ? `<li><div class="grow"><small>${esc(L('Gym location', 'जिम की लोकेशन'))}</small><b class="num">${esc(where)}</b></div><a class="btn sm" target="_blank" rel="noopener" href="${esc(`https://www.google.com/maps?q=${where.replace(/\s/g, '')}`)}">${esc(L('Map', 'नक्शा'))}</a></li>` : ''}</ul>
    <div style="padding:12px 18px 6px;display:flex;gap:8px;flex-wrap:wrap"><button class="btn" data-act="geoSetHere"${lock}>${esc(L('Set gym location here', 'जिम की लोकेशन यहाँ सेट करें'))}</button><button class="btn" data-act="geoSettings"${lock}>${esc(L('Distance and switch', 'दूरी और स्विच'))}</button></div>
    <p class="muted" style="margin:0;padding:6px 18px 16px">${esc(L('Stand inside the gym, tap "Set gym location here", then switch it on. A phone can fake its GPS, so treat this as a convenience, not proof. Each visit stores how far the phone was.', 'जिम के अंदर खड़े होकर "जिम की लोकेशन यहाँ सेट करें" दबाएँ, फिर इसे चालू करें। फ़ोन अपना GPS नकली भी बना सकता है, इसलिए इसे सुविधा समझें, सबूत नहीं। हर विज़िट में फ़ोन की दूरी सेव होती है।'))}</p>`);
}
async function geoSetHere() {
  let p;
  toast(L('Finding your location…', 'आपकी लोकेशन खोज रहे हैं…'));
  try { p = await geoPosition(); } catch (e) { toast(geoErrText(e), 'bad'); return; }
  if (p.acc > 60) { toast(L(`The signal is weak (about ${Math.round(p.acc)} m). Stand near the entrance or a window and try again.`, `सिग्नल कमज़ोर है (करीब ${Math.round(p.acc)} मीटर)। दरवाज़े या खिड़की के पास जाकर फिर कोशिश करें।`), 'bad'); return; }
  const g = CTX.gym || {};
  openForm({
    title: L('Set gym location', 'जिम की लोकेशन सेट करें'), submitLabel: L('Save location', 'लोकेशन सेव करें'), fields: [],
    extra: `<p style="margin:0 0 8px">${esc(L('Use this phone\'s position as the centre of your gym?', 'क्या इस फ़ोन की जगह को जिम का केंद्र बनाएँ?'))}</p><p class="num" style="margin:0">${esc(p.lat.toFixed(5))}, ${esc(p.lng.toFixed(5))} · ${esc(L(`accuracy about ${Math.round(p.acc)} m`, `सटीकता करीब ${Math.round(p.acc)} मीटर`))}</p>`,
    onSubmit: async () => {
      const ok = await act(() => DB.rpc('gym_set_geofence', { p_lat: p.lat, p_lng: p.lng, p_radius: g.geo_radius_m || 150, p_enabled: !!g.geo_checkin }), L('Location saved', 'लोकेशन सेव हुई'));
      if (ok === null) return false;
      await loadContext(); render(); return true;
    },
  });
}
function geoSettingsForm() {
  const g = CTX.gym || {}, has = g.geo_lat != null && g.geo_lng != null;
  openForm({
    title: L('Check-in by location', 'लोकेशन से चेक-इन'), submitLabel: L('Save', 'सेव करें'),
    values: { radius: g.geo_radius_m || 150, enabled: !!g.geo_checkin },
    fields: [
      { k: 'enabled', type: 'check', full: true, label: L('Let members check in by location', 'सदस्यों को लोकेशन से चेक-इन करने दें') },
      { k: 'radius', type: 'number', step: 10, min: 30, req: true, full: true, label: L('Allowed distance from the gym (metres)', 'जिम से अनुमत दूरी (मीटर)'), check: (v) => (Number.isInteger(v) && v >= 30 && v <= 1000 ? '' : L('Whole number from 30 to 1000', '30 से 1000 तक पूरी संख्या')) },
    ],
    extra: `<p class="muted" style="margin:12px 0 0">${esc(has ? L('150 m suits most gyms. Use more if the gym is in a large building.', 'ज़्यादातर जिम के लिए 150 मीटर ठीक है। बड़ी इमारत हो तो ज़्यादा रखें।') : L('Set the gym location first, then switch this on.', 'पहले जिम की लोकेशन सेट करें, फिर इसे चालू करें।'))}</p>`,
    onSubmit: async (v) => {
      if (v.enabled && !has) { toast(L('Set the gym location first', 'पहले जिम की लोकेशन सेट करें'), 'bad'); return false; }
      const ok = await act(() => DB.rpc('gym_set_geofence', { p_lat: has ? g.geo_lat : null, p_lng: has ? g.geo_lng : null, p_radius: v.radius, p_enabled: !!v.enabled }), L('Saved', 'सेव हुआ'));
      if (ok === null) return false;
      await loadContext(); render(); return true;
    },
  });
}
