// Phlex-SM's player for Plex titles protected with Widevine DRM. It runs in castLabs' Electron for Content
// Security, which brings Google's Widevine module, and plays Plex's DASH stream with Shaka Player, getting the
// licence from Plex's own licence server as the signed-in user, the way a browser does.
// Phlex-SM starts it with --job=<file> (a JSON file it deletes once read) and reads these lines from stdout:
//   STATUS <text>          what it's doing (fetching the Widevine module the first time, loading...)
//   POSITION <ms> <state>  progress, every few seconds and on pause/stop
//   ERROR <text>           playback failed
//   ENDED                  the title finished
const { app, BrowserWindow, components, ipcMain, net } = require('electron');
const fs = require('fs');
const path = require('path');

function say(line) { try { process.stdout.write(line + '\n'); } catch (e) {} }

let job = null;
const arg = process.argv.find(a => a.startsWith('--job='));
if (arg) {
  const file = arg.slice(6);
  try { job = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { say('ERROR could not read the job: ' + e.message); }
  try { fs.unlinkSync(file); } catch (e) {}
}
if (!job) { say('ERROR nothing to play'); app.exit(2); }

app.setName('Phlex-SM Protected Player');
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

let win = null;
let lastPosition = Math.round((job && job.start || 0) * 1000);

// progress to Plex, like the main app does for its own player
async function timeline(state, ms) {
  if (!job || !job.timeline) return;
  const t = job.timeline;
  const q = new URLSearchParams({ ratingKey: t.ratingKey, key: t.key, state: state, time: String(ms), duration: String(t.duration || 0) });
  try { await net.fetch(t.url + (t.url.includes('?') ? '&' : '?') + q.toString(), { headers: job.headers }); } catch (e) {}
}

ipcMain.handle('job', () => job);
ipcMain.handle('widevine', async () => {
  say('STATUS preparing Widevine');
  await components.whenReady();
  const st = components.status();
  say('STATUS widevine ' + JSON.stringify(st));
  return st;
});
ipcMain.on('status', (e, text) => say('STATUS ' + text));
ipcMain.on('position', (e, ms, state) => {
  lastPosition = Math.round(ms);
  say('POSITION ' + lastPosition + ' ' + state);
  timeline(state, lastPosition);
});
ipcMain.on('error', (e, text) => say('ERROR ' + text));
ipcMain.on('ended', () => { say('ENDED'); timeline('stopped', lastPosition); });
ipcMain.on('quit', () => { if (win) win.close(); });

app.whenReady().then(() => {
  win = new BrowserWindow({
    fullscreen: !job.windowed,
    width: 1920, height: 1080,
    backgroundColor: '#0e0e10',
    autoHideMenuBar: true,
    show: !job.hidden,
    title: job.title || 'Phlex-SM',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      // the page only plays Plex's stream and asks Plex's licence server; both are on other hosts
      webSecurity: false,
    },
  });
  win.setMenuBarVisibility(false);
  win.loadFile(path.join(__dirname, 'player.html'));
  win.on('closed', () => { win = null; });
});

app.on('window-all-closed', async () => {
  say('POSITION ' + lastPosition + ' stopped');
  await timeline('stopped', lastPosition);
  app.quit();
});
