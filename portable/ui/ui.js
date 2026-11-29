'use strict';
const root = document.querySelector('#root');
const role = new URLSearchParams(location.search).get('role');
document.body.dataset.role = role;
const request = (command, data) => window.softbox.action(command, data);
const subscribe = callback => { window.softbox.subscribe(callback); void window.softbox.initial().then(value => { if (value) callback(value); }); };
const $ = (element, selector) => element.querySelector(selector);
const hsv = (h, s, v) => {
  const C = v * s, X = C * (1 - Math.abs((h * 6) % 2 - 1)), m = v - C;
  return '#' + [[C,X,0],[X,C,0],[0,C,X],[0,X,C],[X,0,C],[C,0,X]][Math.floor(h * 6) % 6]
    .map(x => Math.round((x + m) * 255).toString(16).padStart(2, '0')).join('').toUpperCase();
};
function toHSV(hex) {
  const [r,g,b] = hex.slice(1).match(/../g).map(x => parseInt(x, 16) / 255);
  const v = Math.max(r,g,b), d = v - Math.min(r,g,b);
  const h = !d ? 0 : v === r ? (g - b) / d : v === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return { h: (h + 6) % 6 / 6, s: v ? d / v : 0, v };
}

if (role === 'control') {
  root.innerHTML = '<header><img src="SoftboxMark.svg" alt=""><h1>大羽柔光灯</h1><button class="quiet" data-action="contact">联系作者</button><i class="spacer"></i><span id="status"></span></header><div class="display-scroll"><div class="displays"></div></div><footer><button class="primary" data-action="full">开启全屏柔光灯</button><button data-action="hide">隐藏软件</button><button data-action="camera">预览光影效果</button><button data-action="prompt">提词器</button><i class="spacer"></i><button class="quiet" data-action="identify">识别屏幕</button><button class="quiet" data-action="restore">恢复背光</button></footer>';
  const container = $(root, '.displays');
  const rows = new Map();
  let topology = '';
  for (const button of root.querySelectorAll('[data-action]')) button.onclick = () => request(button.dataset.action);
  function add(d) {
    const card = document.createElement('section');
    card.className = 'display';
    card.innerHTML = '<div class="heading"><span class="muted"></span><h2></h2><input type="checkbox" aria-label="参与全屏柔光灯"></div><div class="preview"></div><div class="tones"><div class="wheel"><i class="marker"></i></div><input class="shade" type="range" min="0" max="100" aria-label="颜色明暗"></div><div class="row"><button data-color="#FFD6AD">暖白</button><button data-color="#FFFFFF">白</button><button data-color="#CCE3FF">冷白</button><i class="spacer"></i><input class="hex" type="text" maxlength="7" aria-label="RGB 十六进制"></div><div class="backlight"><span>硬件背光</span><output></output></div><input class="hardware" type="range" min="0" max="100" aria-label="硬件背光">';
    $(card, '.heading span').textContent = String(d.number).padStart(2, '0');
    $(card, 'h2').textContent = d.name;
    $(card, 'h2').title = d.name;
    const wheel = $(card, '.wheel'), shade = $(card, '.shade'), hex = $(card, '.hex');
    const slider = $(card, '.hardware');
    let color = d.color;
    let coordinates = toHSV(color);
    function draw() {
      $(card, '.preview').style.background = color;
      hex.value = color;
      const marker = $(wheel, '.marker');
      marker.style.background = color;
      marker.style.left = 50 + Math.cos(coordinates.h * Math.PI * 2) * coordinates.s * 46 + '%';
      marker.style.top = 50 + Math.sin(coordinates.h * Math.PI * 2) * coordinates.s * 46 + '%';
      shade.value = Math.round(coordinates.v * 100);
      for (const b of card.querySelectorAll('[data-color]')) b.setAttribute('aria-pressed', b.dataset.color === color);
    }
    function change(value, preserve) {
      color = value.toUpperCase();
      if (!preserve) coordinates = toHSV(color);
      draw();
      void request('color', { id: d.id, color });
    }
    function point(event) {
      const box = wheel.getBoundingClientRect(), radius = box.width / 2;
      const x = event.clientX - box.left - radius, y = event.clientY - box.top - radius;
      coordinates.h = (Math.atan2(y, x) / (2 * Math.PI) + 1) % 1;
      coordinates.s = Math.min(Math.hypot(x,y) / radius, 1);
      if (coordinates.v === 0) coordinates.v = 1;
      change(hsv(coordinates.h, coordinates.s, coordinates.v), true);
    }
    wheel.onpointerdown = e => { wheel.setPointerCapture(e.pointerId); point(e); };
    wheel.onpointermove = e => { if (wheel.hasPointerCapture(e.pointerId)) point(e); };
    shade.oninput = () => { coordinates.v = Number(shade.value) / 100; change(hsv(coordinates.h, coordinates.s, coordinates.v), true); };
    hex.onchange = () => {
      const text = hex.value.trim().replace(/^#/, '');
      if (/^[\da-f]{6}$/i.test(text)) change('#' + text, false); else hex.value = color;
    };
    hex.onkeydown = e => { if (e.key === 'Enter') hex.blur(); };
    for (const b of card.querySelectorAll('[data-color]')) b.onclick = () => change(b.dataset.color, false);
    $(card, '[type=checkbox]').onchange = () => request('display', { id:d.id });
    slider.oninput = () => {
      $(card,'output').textContent = slider.value + '%';
      void request('brightness', { id:d.id, value:Number(slider.value) });
    };
    draw();
    rows.set(d.id, {
      card, update(model) {
        $(card, '[type=checkbox]').checked = model.enabled;
        const value = model.target ?? model.hardware;
        slider.hidden = value == null;
        if (value != null && !slider.matches(':active')) slider.value = value;
        $(card,'output').textContent = value == null ? (model.pending ? '读取中…' : '当前连接不支持') : value + '%';
      }
    });
    container.append(card);
  }
  subscribe(next => {
    const signature = next.displays.map(d => d.id + ':' + d.name).join('|');
    if (topology !== signature) {
      topology = signature;
      container.replaceChildren();
      rows.clear();
      next.displays.forEach(add);
    }
    next.displays.forEach(d => rows.get(d.id)?.update(d));
    $(root, '#status').textContent = (next.full ? '柔光中' : '待机') + ' · ' + next.displays.length + ' 块显示器';
    const full = $(root, '[data-action=full]');
    full.textContent = next.full ? '退出全屏' : '开启全屏柔光灯';
    full.disabled = !next.displays.some(d => d.enabled);
    for (const x of ['camera','prompt']) $(root,'[data-action='+x+']').setAttribute('aria-pressed', String(next[x]));
    $(root,'[data-action=restore]').disabled = !next.displays.some(d => d.original != null && d.original !== (d.target ?? d.hardware));
  });
}
if (role === 'lamp') {
  subscribe(data => { if (/^#[\da-f]{6}$/i.test(data.color)) document.body.style.background = data.color; });
  document.addEventListener('pointerdown', () => request('reveal'));
}
if (role === 'identifier') {
  root.innerHTML = '<div class="ident-number"></div><div></div>';
  subscribe(data => {
    root.children[0].textContent = String(data.number).padStart(2, '0');
    root.children[1].textContent = data.name;
  });
}
if (role === 'contact') {
  root.innerHTML = '<div class="contact"><h2>联系大羽</h2><span class="muted">扫码添加微信或关注「大羽玩AI」公众号。</span><img src="dayu-contact.png" alt="添加大羽微信与关注大羽玩AI公众号的二维码"><nav><button data-link="website">个人网站 ↗</button><button data-link="bilibili">bilibili ↗</button><button data-link="github">GitHub ↗</button><button data-link="sound">大羽音效库 ↗</button><button data-link="studio">大羽创作台 ↗</button></nav></div>';
  for (const button of root.querySelectorAll('[data-link]')) button.onclick = () => request('link', button.dataset.link);
}
if (role === 'prompt') {
  root.innerHTML = '<div class="controls"><button id="mode">进入提词</button><button id="play" hidden>播放</button><button id="rewind" hidden>回到开头</button><i class="spacer"></i><label><input id="mirror" type="checkbox"> 镜像</label></div><textarea placeholder="粘贴或输入口播稿" aria-label="口播稿"></textarea><div class="reel" tabindex="0" hidden></div><div class="controls"><label>速度 <input id="speed" type="range" min="10" max="140" value="42"></label><label>字号 <input id="font" type="range" min="22" max="72" value="38"></label></div>';
  const text = $(root,'textarea'), reel = $(root,'.reel'), mode = $(root,'#mode'), play = $(root,'#play');
  const rewind = $(root,'#rewind'), speed = $(root,'#speed'), font = $(root,'#font'), mirror = $(root,'#mirror');
  let reading = false, running = false, position = 0, frame = 0;
  function update() {
    mode.disabled = !reading && !text.value.trim();
    reel.textContent = text.value;
    reel.style.fontSize = font.value + 'px';
    reel.style.transform = mirror.checked ? 'scaleX(-1)' : '';
  }
  function save() {
    update();
    void request('save-prompt', {text:text.value,speed:Number(speed.value),font:Number(font.value),mirror:mirror.checked});
  }
  function setRunning(value) { running = value; play.textContent = value ? '暂停' : '播放'; frame = 0; }
  mode.onclick = () => {
    reading = !reading; setRunning(false); mode.textContent = reading ? '编辑稿件' : '进入提词';
    reel.hidden = play.hidden = rewind.hidden = !reading; text.hidden = reading; update();
  };
  play.onclick = () => { if (!running) position = reel.scrollTop; setRunning(!running); };
  rewind.onclick = () => { setRunning(false); reel.scrollTop = position = 0; };
  document.addEventListener('keydown', e => { if (reading && e.code === 'Space' && e.target === reel) { e.preventDefault(); play.click(); } });
  for (const el of [text,speed,font,mirror]) el.oninput = save;
  function tick(time) {
    if (running) {
      if (frame) position += Math.min(time - frame, 100) * Number(speed.value) / 1000;
      frame = time;
      reel.scrollTop = position;
      if (position >= reel.scrollHeight - reel.clientHeight) setRunning(false);
    }
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
  window.softbox.initial().then(data => {
    const initial = data?.settings?.prompt;
    if (initial) { text.value = initial.text; speed.value = initial.speed; font.value = initial.font; mirror.checked = initial.mirror; }
    update();
  });
}
if (role === 'camera') {
  root.innerHTML = '<div class="controls"><label>摄像头 <select aria-label="摄像头"></select></label></div><video muted autoplay playsinline></video><div class="camera-message" role="status">正在打开摄像头…</div>';
  const video = $(root,'video'), message = $(root,'.camera-message'), select = $(root,'select');
  let track, epoch = 0;
  async function capture(device) {
    const token = ++epoch;
    track?.getTracks().forEach(t => t.stop());
    try {
      const next = await navigator.mediaDevices.getUserMedia({ audio:false, video:device ? {deviceId:{exact:device}} : true });
      if (token !== epoch) { next.getTracks().forEach(t => t.stop()); return; }
      track = next; video.srcObject = track; message.hidden = true;
      const devices = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind === 'videoinput');
      const selected = track.getVideoTracks()[0].getSettings().deviceId;
      const options = devices.map((d,i) => new Option(d.label || '摄像头 ' + (i+1),d.deviceId));
      select.replaceChildren(...options); select.value = selected;
    } catch {
      if (token === epoch) { message.hidden = false; message.textContent = '摄像头未打开，请检查权限与设备连接。'; }
    }
  }
  select.onchange = () => capture(select.value);
  addEventListener('pagehide', () => { epoch++; track?.getTracks().forEach(t => t.stop()); });
  void capture();
}
