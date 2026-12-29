// Plays one protected Plex title: Shaka Player with the Widevine licence from Plex's licence server.
// Controller (or keyboard): A / Enter pause, Left/Right seek 10 s (hold for faster), LB/RB 10 min,
// Y / M audio & subtitles, X / I show or hide the bar, B / Esc stop.
'use strict';

const $ = (id) => document.getElementById(id);
const video = $('video');
let job = null;
let player = null;
let osdTimer = null;
let sheet = null;          // { title, items: [{ label, detail, checked, run }], index }

function fmt(s) {
  s = Math.max(0, Math.floor(s || 0));
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(sec).padStart(2, '0');
}
function status(text) { $('statusText').textContent = text; host.status(text); }
function fail(text) {
  $('status').classList.remove('gone');
  document.querySelector('.spinner').style.display = 'none';
  $('statusText').textContent = text + ' — press B to go back';
  host.error(text);
}

// ---- the bar

function showOsd() {
  $('top').classList.remove('hidden');
  $('bottom').classList.remove('hidden');
  clearTimeout(osdTimer);
  osdTimer = setTimeout(() => { if (!video.paused) { $('top').classList.add('hidden'); $('bottom').classList.add('hidden'); } }, 4500);
}
function toggleOsd() {
  if ($('bottom').classList.contains('hidden')) showOsd();
  else { $('top').classList.add('hidden'); $('bottom').classList.add('hidden'); }
}
function draw() {
  const d = video.duration || (job && job.duration) || 0;
  const t = video.currentTime || 0;
  $('pos').textContent = fmt(t);
  $('left').textContent = '-' + fmt(d - t);
  const f = d > 0 ? Math.min(1, t / d) : 0;
  $('fill').style.width = (f * 100) + '%';
  $('knob').style.left = (f * 100) + '%';
  if (video.buffered.length && d > 0) $('buffered').style.width = (Math.min(1, video.buffered.end(video.buffered.length - 1) / d) * 100) + '%';
  $('centre').style.display = video.paused && !sheet ? 'flex' : 'none';
  $('playHint').textContent = video.paused ? 'Play' : 'Pause';
  $('clock').textContent = new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  if (player) {
    const v = player.getVariantTracks().find(x => x.active);
    if (v) $('quality').textContent = v.height ? v.height + 'p' : '';
  }
  requestAnimationFrame(draw);
}

// ---- controls

let seekStreak = 0, streakTimer = null;
function seek(dir, repeat) {
  seekStreak = repeat ? seekStreak + 1 : 0;
  clearTimeout(streakTimer);
  streakTimer = setTimeout(() => { seekStreak = 0; }, 700);
  const step = seekStreak > 20 ? 120 : seekStreak > 8 ? 60 : seekStreak > 3 ? 30 : 10;
  video.currentTime = Math.max(0, Math.min((video.duration || 0) - 1, video.currentTime + dir * step));
  showOsd();
}
function stop() {
  host.position(video.currentTime * 1000, 'stopped');
  host.quit();
}
function togglePause() {
  if (video.paused) video.play(); else video.pause();
  showOsd();
}

function openSheet(title, items) {
  sheet = { title, items, index: Math.max(0, items.findIndex(i => i.checked)) };
  renderSheet();
  $('sheet').style.display = 'block';
}
function closeSheet() { sheet = null; $('sheet').style.display = 'none'; }
function renderSheet() {
  $('sheetTitle').textContent = sheet.title;
  const list = $('sheetList');
  list.innerHTML = '';
  sheet.items.forEach((it, i) => {
    const row = document.createElement('div');
    row.className = 'row' + (i === sheet.index ? ' on' : '') + (it.checked ? ' checked' : '');
    const l = document.createElement('div');
    l.textContent = it.label;
    if (it.detail) { const d = document.createElement('div'); d.className = 'd'; d.textContent = it.detail; l.appendChild(d); }
    row.appendChild(l);
    list.appendChild(row);
  });
}
function sheetKey(k) {
  if (k === 'up') sheet.index = Math.max(0, sheet.index - 1);
  else if (k === 'down') sheet.index = Math.min(sheet.items.length - 1, sheet.index + 1);
  else if (k === 'a') { const it = sheet.items[sheet.index]; closeSheet(); it.run(); return; }
  else if (k === 'b' || k === 'y') { closeSheet(); return; }
  renderSheet();
}
function audioMenu() {
  const tracks = player.getAudioTracks();
  openSheet('Audio', tracks.map(t => ({
    label: t.label || t.language || 'Audio', detail: [t.language, t.channelsCount ? t.channelsCount + ' ch' : '', (t.roles || []).join(' ')].filter(x => x).join('  '),
    checked: !!t.active,
    run: () => player.selectAudioTrack(t),
  })));
}
function subtitlesOn() { return player.getTextTracks().some(t => t.active); }
function subtitleMenu() {
  const tracks = player.getTextTracks();
  openSheet('Subtitles', [{ label: 'Off', checked: !subtitlesOn(), run: () => player.selectTextTrack(null) }].concat(tracks.map(t => ({
    label: t.label || t.language || 'Subtitles', detail: t.kind === 'caption' ? 'captions' : '', checked: !!t.active,
    run: () => player.selectTextTrack(t),
  }))));
}
function menu() {
  openSheet('Audio & subtitles', [
    { label: 'Audio', run: () => setTimeout(audioMenu) },
    { label: 'Subtitles', detail: subtitlesOn() ? 'On' : 'Off', run: () => setTimeout(subtitleMenu) },
  ]);
}

function key(k, repeat) {
  if (sheet) { sheetKey(k); return; }
  switch (k) {
  case 'a': togglePause(); break;
  case 'b': stop(); break;
  case 'left': seek(-1, repeat); break;
  case 'right': seek(1, repeat); break;
  case 'lb': video.currentTime = Math.max(0, video.currentTime - 600); showOsd(); break;
  case 'rb': video.currentTime = Math.min((video.duration || 0) - 1, video.currentTime + 600); showOsd(); break;
  case 'y': menu(); break;
  case 'x': toggleOsd(); break;
  case 'up': video.volume = Math.min(1, video.volume + 0.05); showOsd(); break;
  case 'down': video.volume = Math.max(0, video.volume - 0.05); showOsd(); break;
  }
}
document.addEventListener('keydown', (e) => {
  const map = { Enter: 'a', ' ': 'a', Escape: 'b', Backspace: 'b', ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down',
                PageUp: 'lb', PageDown: 'rb', m: 'y', i: 'x' };
  const k = map[e.key];
  if (!k) return;
  e.preventDefault();
  if ($('status').classList.contains('gone') || k === 'b') key(k, e.repeat);
});

// the controller, through the browser's Gamepad API (standard mapping), with repeat on the d-pad and stick
const held = {};
function pollPads() {
  const pads = navigator.getGamepads ? navigator.getGamepads() : [];
  const now = performance.now();
  const state = {};
  for (const p of pads) {
    if (!p) continue;
    const b = (i) => p.buttons[i] && p.buttons[i].pressed;
    const ax = p.axes || [];
    state.a = state.a || b(0); state.b = state.b || b(1); state.x = state.x || b(2); state.y = state.y || b(3);
    state.lb = state.lb || b(4); state.rb = state.rb || b(5);
    state.up = state.up || b(12) || ax[1] < -0.6; state.down = state.down || b(13) || ax[1] > 0.6;
    state.left = state.left || b(14) || ax[0] < -0.6; state.right = state.right || b(15) || ax[0] > 0.6;
  }
  for (const k of ['a', 'b', 'x', 'y', 'lb', 'rb', 'up', 'down', 'left', 'right']) {
    if (state[k] && !held[k]) {
      held[k] = { next: now + 380 };
      if ($('status').classList.contains('gone') || k === 'b') key(k, false);
    } else if (state[k] && held[k] && ['up', 'down', 'left', 'right'].includes(k) && now >= held[k].next) {
      held[k].next = now + 85;
      key(k, true);
    } else if (!state[k]) {
      delete held[k];
    }
  }
  requestAnimationFrame(pollPads);
}

// ---- start

async function start() {
  job = await host.job();
  if (job.muted) video.muted = true;
  if (job.accent) document.documentElement.style.setProperty('--accent', job.accent);
  if (job.onAccent) document.documentElement.style.setProperty('--on-accent', job.onAccent);
  $('title').textContent = job.title || '';
  $('subtitle').textContent = job.subtitle || '';
  requestAnimationFrame(draw);
  requestAnimationFrame(pollPads);

  status('Getting Google\'s Widevine module (first time only)…');
  try { await host.widevine(); } catch (e) { fail('Widevine is not available: ' + e); return; }

  status('Loading…');
  shaka.polyfill.installAll();
  if (!shaka.Player.isBrowserSupported()) { fail('This player is missing what it needs to play protected video'); return; }
  player = new shaka.Player();
  await player.attach(video);
  player.configure({
    drm: { servers: { 'com.widevine.alpha': job.license } },
    abr: { restrictions: { maxHeight: 1080 } },
    streaming: { bufferingGoal: 40, rebufferingGoal: 4 },
    preferredAudioLanguage: job.audioLanguage || '',
  });
  // Plex's licence server knows the user by the same headers the rest of Plex uses
  player.getNetworkingEngine().registerRequestFilter((type, request) => {
    if (type === shaka.net.NetworkingEngine.RequestType.LICENSE || (request.uris[0] || '').indexOf('provider.plex.tv') >= 0)
      Object.assign(request.headers, job.headers);
  });
  player.getNetworkingEngine().registerResponseFilter((type, response) => {
    if (type === shaka.net.NetworkingEngine.RequestType.LICENSE) host.status('licence ' + response.status + ' ' + response.data.byteLength + ' bytes');
  });
  player.addEventListener('error', (ev) => {
    const d = ev.detail || {};
    let extra = '';
    try {
      // a failed licence request: show what Plex answered
      let r = d.data && d.data[0];
      if (r && r.data && r.data[1] !== undefined && r.code) r = { code: r.code, status: r.data[1], body: r.data[2] };
      if (r && r.body && r.body.byteLength !== undefined) r.body = new TextDecoder().decode(r.body).slice(0, 300);
      extra = ' ' + JSON.stringify(r).slice(0, 400);
    } catch (e) { extra = ' ' + e; }
    fail('Playback failed (' + d.code + ')' + extra);
  });
  try {
    await player.load(job.manifest, job.start || 0);
  } catch (e) {
    const code = e && e.code;
    fail(code === 6007 || code === 6008 ? 'Plex refused the licence for this title' : 'Couldn\'t load this title (' + code + ')');
    return;
  }
  if (!job.subtitles) player.selectTextTrack(null);
  $('status').classList.add('gone');
  host.status('playing');
  showOsd();
  video.play().catch(() => {});

  setInterval(() => { if (!video.paused) host.position(video.currentTime * 1000, 'playing'); }, 10000);
  video.addEventListener('pause', () => { host.position(video.currentTime * 1000, 'paused'); showOsd(); });
  video.addEventListener('play', () => host.position(video.currentTime * 1000, 'playing'));
  video.addEventListener('ended', () => { host.position(video.currentTime * 1000, 'stopped'); host.ended(); host.quit(); });
}
start().catch((e) => fail(String(e)));
