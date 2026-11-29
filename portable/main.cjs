'use strict';
const { app, BrowserWindow, ipcMain, powerSaveBlocker, screen, session, shell, Menu, Tray } = require('electron');
const path = require('node:path');
const fs = require('node:fs/promises');
const RecordingFile = require('./recording.cjs');
const updates = require('./updates.cjs');
const recording = new RecordingFile();
let closeAfterSave = false;
let quitAfterSave = false;
let downloadURL;
const brightness = require('./brightness.cjs');

if (process.platform === 'linux') app.commandLine.appendSwitch('ozone-platform', 'x11');
if (!app.requestSingleInstanceLock()) app.quit();
app.setName('大羽柔光灯');
const links = {
  website: 'https://dayuai.online/',
  bilibili: 'https://space.bilibili.com/271280096',
  github: 'https://github.com/AIPlayerDayu',
  sound: 'https://sfx.dayuai.online/',
  studio: 'https://studio.dayuai.online/'
};
let control;
let tray;
const extras = new Map();
const lamps = new Map();
let displays = [];
let full = false;
let promptRequested = false;
let settings = {};
let blocker;
let saveTimer;

function settingsFile() {
  return path.join(app.getPath('userData'), 'settings.json');
}

function persist() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    fs.writeFile(settingsFile(), JSON.stringify(settings), { mode: 0o600 }).catch(console.error);
  }, 180);
}

function state() {
  return { full, displays: displays.map(({ system, ...d }) => d), settings,
    camera: extras.has('camera'), prompt: extras.has('prompt') };
}

function send(window, data) {
  if (window && !window.isDestroyed() && !window.webContents.isDestroyed()) {
    window.webContents.send('softbox:state', data);
  }
}

function broadcast() {
  send(control, state());
  for (const [role, window] of extras) if (role !== 'camera') send(window, state());
}

function makeWindow(role, options = {}) {
  const window = new BrowserWindow({
    show: false, title: '大羽柔光灯', autoHideMenuBar: true, backgroundColor: '#141416',
    ...options, webPreferences: {
      preload: path.join(__dirname, 'preload.cjs'), contextIsolation: true,
      nodeIntegration: false, sandbox: true, backgroundThrottling: false
    }
  });
  window.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  window.webContents.on('will-navigate', event => event.preventDefault());
  window.webContents.on('before-input-event', (event, input) => {
    if (input.type !== 'keyDown') return;
    if (input.key === 'Escape' && full && role !== 'control') {
      event.preventDefault();
      stopLights();
    }
    if (role === 'lamp' && !input.isAutoRepeat && !input.control && !input.shift && !input.meta && !input.alt &&
        ['Space','Enter','NumpadEnter'].includes(input.code)) {
      const prompter = extras.get('prompt');
      if (prompter) {
        event.preventDefault();
        send(prompter, { promptCommand: input.code === 'Space' ? 'play' : 'restart' });
      }
    }
  });
  window.loadFile(path.join(__dirname, 'ui', 'index.html'), { query: { role } });
  return window;
}

function reveal(display) {
  if (display && control && !control.isVisible()) {
    const { x, y, width, height } = display.system.workArea;
    const main = control.getBounds();
    control.setPosition(x + Math.max(0, Math.round((width - main.width) / 2)),
      y + Math.max(0, Math.round((height - main.height) / 2)));
  }
  control?.show();
  control?.focus();
}

function setLevels() {
  control?.setAlwaysOnTop(full, 'screen-saver', 1);
  for (const [role, window] of extras) window.setAlwaysOnTop(true, full ? 'screen-saver' : 'floating', role === 'camera' ? 2 : 3);
}

function closeExtra(role) {
  const window = extras.get(role);
  if (window) {
    extras.delete(role);
    window.close();
    broadcast();
  }
}

function extra(role, width, height) {
  if (extras.has(role)) { extras.get(role).show(); return; }
  const info = screen.getDisplayMatching(control.getBounds()).workArea;
  const window = makeWindow(role, {
    width, height, minWidth: role === 'prompt' ? 310 : 320, minHeight: role === 'prompt' ? 140 : 230,
    x: info.x + Math.max(10, Math.round((info.width - width) / 2)),
    y: info.y + (role === 'prompt' ? 15 : 55),
    title: role === 'prompt' ? '提词文字' : '录制视频',
    ...(role === 'prompt' ? { frame:false, transparent:true, hasShadow:false, skipTaskbar:true,
      resizable:false, backgroundColor:'#00000000' } : {})
  });
  extras.set(role, window);
  if (role === 'camera') {
    window.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen:true });
    window.on('close', event => {
      if (!recording.busy) return;
      event.preventDefault();
      closeAfterSave = true;
      send(window, { stopRecording:true });
    });
    window.webContents.on('render-process-gone', async () => {
      if (recording.busy) await recording.finish(false).catch(console.error);
      closeAfterSave = false;
      quitAfterSave = false;
      if (!window.isDestroyed()) window.destroy();
    });
  }
  window.on('closed', () => { extras.delete(role); broadcast(); });
  setLevels();
  window.once('ready-to-show', () => role === 'prompt' ? window.showInactive() : window.show());
  broadcast();
}

function updatePrompt() {
  if (promptRequested && settings.prompt?.text?.trim()) {
    if (!extras.has('prompt')) extra('prompt', 540, 230);
  } else {
    closeExtra('prompt');
  }
}

function ensureLamps() {
  for (const display of displays) {
    const desired = full && display.enabled;
    const previous = lamps.get(display.id);
    if (!desired) {
      if (previous) { lamps.delete(display.id); previous.close(); }
      continue;
    }
    if (previous) {
      previous.setBounds(display.system.bounds);
      send(previous, { id: display.id, color: display.color });
      continue;
    }
    const window = makeWindow('lamp', {
      ...display.system.bounds, frame: false, transparent: false, resizable: false,
      skipTaskbar: true, moveable: false, backgroundColor: display.color
    });
    lamps.set(display.id, window);
    window.setAlwaysOnTop(true, 'screen-saver');
    window.webContents.once('did-finish-load', () => send(window, { id: display.id, color: display.color }));
    window.once('ready-to-show', () => window.showInactive());
    window.on('closed', () => { if (lamps.get(display.id) === window) lamps.delete(display.id); });
  }
  for (const [id, window] of lamps) {
    if (!displays.some(d => d.id === id)) { lamps.delete(id); window.close(); }
  }
  if (lamps.size && blocker === undefined) blocker = powerSaveBlocker.start('prevent-display-sleep');
  if (!lamps.size) {
    full = false;
    if (blocker !== undefined) powerSaveBlocker.stop(blocker);
    blocker = undefined;
  }
  setLevels();
  broadcast();
}

function stopLights() {
  full = false;
  ensureLamps();
  reveal();
}

async function refresh() {
  const old = new Map(displays.map(d => [d.id, d]));
  displays = screen.getAllDisplays().sort((a, b) => a.bounds.x - b.bounds.x || a.bounds.y - b.bounds.y).map((system, index) => {
    const id = String(system.id);
    return {
      id, system, name: system.label || (system.internal ? '内建显示器' : '外接显示器'),
      number: index + 1, enabled: old.get(id)?.enabled ?? true, color: settings.colors?.[id] || '#FFFFFF',
      hardware: null, original: old.get(id)?.original ?? null, target: null, pending: true
    };
  });
  ensureLamps();
  for (const d of displays) {
    const read = await brightness(d.system, null, displays.map(item => item.system));
    if (!displays.includes(d)) continue;
    d.hardware = read;
    d.original ??= read;
    d.pending = false;
    broadcast();
  }
}

async function adjust(d, target) {
  d.target = target;
  if (d.writing) return;
  d.writing = true;
  while (d.target !== null && displays.includes(d)) {
    const value = d.target;
    d.hardware = await brightness(d.system, value, displays.map(item => item.system)) ?? d.hardware;
    if (d.target === value) d.target = null;
    broadcast();
  }
  d.writing = false;
}

function identify() {
  for (const d of displays) {
    const { x, y, width, height } = d.system.bounds;
    const w = makeWindow('identifier', {
      width: 230, height: 95, x: x + Math.round((width - 230) / 2), y: y + Math.round((height - 95) / 2),
      frame: false, skipTaskbar: true, focusable: false
    });
    w.setIgnoreMouseEvents(true);
    w.setAlwaysOnTop(true, 'screen-saver', 4);
    w.webContents.once('did-finish-load', () => send(w, { name: d.name, number: d.number }));
    w.once('ready-to-show', () => w.showInactive());
    setTimeout(() => { if (!w.isDestroyed()) w.close(); }, 1500);
  }
}

async function handler(event, command, input) {
  const owner = BrowserWindow.fromWebContents(event.sender);
  if (owner && owner === extras.get('camera')) {
    if (command === 'record-begin') return recording.begin(input);
    if (command === 'record-chunk') return recording.append(input);
    if (command === 'record-finish') {
      let saved = false;
      try {
        await recording.finish(input === true);
        saved = input === true;
      } finally {
        const close = closeAfterSave, quit = quitAfterSave;
        closeAfterSave = quitAfterSave = false;
        if (saved && (quit || close)) setImmediate(() => quit ? app.quit() : owner.close());
      }
      return;
    }
    if (command === 'show-recording') recording.showLast();
    return;
  }
  const lamp = [...lamps.entries()].find(([, window]) => window === owner);
  if (command === 'reveal' && lamp) {
    reveal(displays.find(d => d.id === lamp[0]));
    return;
  }
  if (command === 'link' && owner === control && Object.hasOwn(links, input)) {
    void shell.openExternal(links[input]);
    return;
  }
  const prompt = extras.get('prompt');
  if (command === 'save-prompt' && input && (owner === control || owner === prompt)) {
    const value = (settings.prompt ??= { text:'', speed:42, font:38, color:'#000000', mirror:false });
    if (owner === control && typeof input.text === 'string') value.text = input.text.slice(0, 200_000);
    if (Number.isFinite(input.speed)) value.speed = Math.max(10, Math.min(140, input.speed));
    if (owner === control && Number.isFinite(input.font)) value.font = Math.max(22, Math.min(72, input.font));
    if (owner === control && /^#[0-9a-f]{6}$/i.test(input.color)) value.color = input.color;
    if (owner === control && typeof input.mirror === 'boolean') value.mirror = input.mirror;
    persist();
    updatePrompt();
    broadcast();
    return;
  }
  if (command === 'hide-prompt' && (owner === control || owner === prompt)) {
    promptRequested = false;
    updatePrompt();
    return;
  }
  if (command === 'resize-prompt' && prompt && owner === prompt && input &&
      [input.x,input.y,input.width,input.height].every(Number.isFinite)) {
    prompt.setBounds({ x:Math.round(input.x), y:Math.round(input.y),
      width:Math.round(Math.min(1600, Math.max(310,input.width))),
      height:Math.round(Math.min(1000, Math.max(140,input.height))) });
    return;
  }
  if (command === 'move-prompt' && prompt && owner === prompt && input &&
      Number.isFinite(input.x) && Number.isFinite(input.y)) {
    prompt.setPosition(Math.round(input.x), Math.round(input.y));
    return;
  }
  if (!control || owner !== control) return;
  if (command === 'check-update') {
    const result = await updates.check();
    downloadURL = result.url;
    return { version:result.version, message:result.message, available:!!downloadURL, failed:!!result.failed };
  }
  if (command === 'download-update' && downloadURL) return shell.openExternal(downloadURL);
  const display = displays.find(d => d.id === input?.id);
  if (command === 'color' && display && /^#[0-9A-Fa-f]{6}$/.test(input.color)) {
    display.color = input.color.toUpperCase();
    (settings.colors ??= {})[display.id] = display.color;
    persist();
    send(lamps.get(display.id), { id: display.id, color: display.color });
  }
  if (command === 'display' && display) { display.enabled = !display.enabled; ensureLamps(); }
  if (command === 'brightness' && display?.hardware != null && Number.isInteger(input.value)) {
    void adjust(display, Math.max(0, Math.min(100, input.value)));
  }
  if (command === 'restore') for (const d of displays) if (d.original != null) void adjust(d, d.original);
  if (command === 'full') {
    if (full) stopLights();
    else if (displays.some(d => d.enabled)) { full = true; ensureLamps(); reveal(); }
  }
  if (command === 'hide') {
    control.hide();
    lamps.values().next().value?.focus();
  }
  if (command === 'identify') identify();
  if (command === 'escape' && full) stopLights();
  if (command === 'camera') extra('camera', 468, 378);
  if (command === 'show-prompt') { promptRequested = true; updatePrompt(); }
}

app.whenReady().then(async () => {
  Menu.setApplicationMenu(Menu.buildFromTemplate([{ label:'编辑', submenu:[
    {role:'undo'}, {role:'redo'}, {type:'separator'}, {role:'cut'}, {role:'copy'}, {role:'paste'}, {role:'selectAll'}
  ] }]));
  app.on('before-quit', event => {
    if (!recording.busy) return;
    event.preventDefault();
    quitAfterSave = true;
    send(extras.get('camera'), { stopRecording:true });
  });
  try {
    const saved = JSON.parse(await fs.readFile(settingsFile(), 'utf8'));
    if (saved && typeof saved === 'object' && !Array.isArray(saved)) settings = saved;
  } catch {}
  session.defaultSession.setPermissionRequestHandler((contents, permission, callback, details) => {
    callback(permission === 'media' && extras.get('camera')?.webContents === contents &&
      details.mediaTypes?.length > 0 && details.mediaTypes.every(type => type === 'audio' || type === 'video'));
  });
  ipcMain.handle('softbox:initial', event => {
    const window = BrowserWindow.fromWebContents(event.sender);
    if (window === control || [...extras.values()].includes(window)) return state();
    const id = [...lamps.entries()].find(([, lamp]) => lamp === window)?.[0];
    return id ? { id, color: displays.find(d => d.id === id)?.color } : null;
  });
  ipcMain.handle('softbox:action', handler);
  control = makeWindow('control', { width: 1060, height: 660, minWidth: 660, minHeight: 610 });
  tray = new Tray(path.join(__dirname, 'ui', 'tray.png'));
  tray.setToolTip('大羽柔光灯');
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: '打开控制台', click: () => reveal() },
    { label: '退出全屏', click: stopLights },
    { label: '退出大羽柔光灯', click: () => app.quit() }
  ]));
  tray.on('click', () => reveal());
  control.once('ready-to-show', () => control.show());
  control.on('close', event => {
    if (recording.busy) { event.preventDefault(); app.quit(); }
  });
  control.webContents.on('context-menu', (_, params) => {
    if (params.isEditable) Menu.buildFromTemplate([
      {role:'cut', label:'剪切'}, {role:'copy', label:'复制'}, {role:'paste', label:'粘贴'}, {role:'selectAll', label:'全选'}
    ]).popup({window:control});
  });
  control.on('closed', () => { control = undefined; app.quit(); });
  screen.on('display-added', refresh);
  screen.on('display-removed', refresh);
  screen.on('display-metrics-changed', refresh);
  app.on('second-instance', () => reveal());
  void refresh();
});
