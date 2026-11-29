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
  root.innerHTML = '<header><img src="SoftboxMark.svg" alt=""><div class="title-pair"><h1>大羽柔光灯</h1><button class="quiet" data-action="contact">和作者交个朋友</button></div><i class="spacer"></i><span id="status"></span><button data-action="update">查看更新</button></header><div class="display-scroll"><div class="displays"></div></div><footer><button class="primary" data-action="full">开启全屏柔光灯</button><button data-action="hide">隐藏软件</button><button data-action="camera">录制视频</button><button data-action="prompt">提词器</button><i class="spacer"></i><button class="quiet" data-action="identify">识别屏幕</button><button class="quiet" data-action="restore">恢复背光</button></footer>';
  const container = $(root, '.displays');
  const rows = new Map();
  let topology = '';
  let currentState;
  const dialog = document.createElement('dialog');
  dialog.className = 'sheet';
  dialog.setAttribute('aria-label', '设置');
  root.append(dialog);
  dialog.addEventListener('click', e => { if (e.target === dialog) dialog.close(); });
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && !dialog.open && currentState?.full) void request('escape');
  });
  for (const button of root.querySelectorAll('[data-action]')) {
    button.onclick = () => {
      if (button.dataset.action === 'update') return showUpdate();
      if (button.dataset.action === 'contact') return showContact();
      if (button.dataset.action === 'prompt') return showEditor();
      return request(button.dataset.action);
    };
  }
  function sheetHeader(icon,title,description,extra='') {
    return '<header class="sheet-heading"><span class="sheet-icon" aria-hidden="true">'+icon+'</span><div><h2>'+title+'</h2><p>'+description+'</p></div><i class="spacer"></i>'+extra+'<button data-close aria-label="关闭">×</button></header>';
  }
  function showUpdate() {
    dialog.setAttribute('aria-label', '查看更新');
    dialog.classList.remove('sheet-contact');
    dialog.innerHTML = '<section class="update-box"><h2>查看更新 <small></small></h2><p role="status">正在查询最新公开版本…</p><nav><button data-download hidden class="primary">下载安装包</button><button data-retry hidden>重试</button><button data-close>关闭</button></nav></section>';
    const box = dialog.firstElementChild;
    const message = $(box, 'p'), retry = $(box, '[data-retry]'), download = $(box, '[data-download]');
    async function check() {
      retry.hidden = true;
      message.textContent = '正在查询最新公开版本…';
      const result = await request('check-update');
      if (!box.isConnected) return;
      $(box,'small').textContent = 'v' + result.version;
      message.textContent = result.message;
      retry.hidden = !result.failed;
      download.hidden = !result.available;
    }
    retry.onclick = check;
    download.onclick = () => request('download-update');
    $(box,'[data-close]').onclick = () => dialog.close();
    dialog.showModal();
    void check();
  }
  function showContact() {
    dialog.setAttribute('aria-label', '和作者交个朋友');
    dialog.classList.add('sheet-contact');
    dialog.innerHTML = sheetHeader('◎','联系大羽','微信交流 · 关注「大羽玩AI」') +
      '<div class="contact"><img src="dayu-contact.png" alt="添加大羽微信和关注大羽玩AI公众号的二维码"><nav><button class="featured" data-link="website">个人网站 ↗</button><button data-link="bilibili">B 站 ↗</button><button data-link="github">GitHub ↗</button><button data-link="sound">大羽音效库 ↗</button><button data-link="studio">大羽创作台 ↗</button></nav></div>';
    $(dialog,'[data-close]').onclick=()=>dialog.close();
    for (const button of dialog.querySelectorAll('[data-link]')) button.onclick = () => request('link', button.dataset.link);
    dialog.showModal();
  }
  function showEditor() {
    dialog.setAttribute('aria-label', '提词器');
    dialog.classList.remove('sheet-contact');
    dialog.innerHTML = sheetHeader('≡','提词器','修改稿件与样式，悬浮文字实时更新','<button data-hide-text>收起文字</button>') +
      '<div class="editor-grid"><div class="script-field"><label for="script-text">口播稿 <span data-word-count></span></label><textarea id="script-text" placeholder="在这里粘贴或输入口播稿。"></textarea></div><div class="editor-tools"><div class="backlight"><b>文字颜色</b><output></output></div><div class="tones"><div class="wheel"><i class="marker"></i></div><input class="shade" type="range" min="0" max="100" aria-label="文字色阶"></div><div class="row"><button data-color="#000000">黑色</button><button data-color="#FFFFFF">白色</button><button data-color="#FFD161">暖黄</button></div><label class="font-size">字号 <input data-size type="range" min="22" max="72"></label><label><input data-mirror type="checkbox"> 镜像文字</label></div></div>';
    const options = currentState?.settings.prompt || {};
    const text=$(dialog,'textarea'), size=$(dialog,'[data-size]'), mirror=$(dialog,'[data-mirror]');
    const wheel=$(dialog,'.wheel'), shade=$(dialog,'.shade'), marker=$(wheel,'.marker');
    let color=options.color || '#000000', coord=toHSV(color);
    text.value=options.text || ''; size.value=options.font || 38; mirror.checked=options.mirror === true;
    function draw() {
      marker.style.background=color;
      marker.style.left=50+Math.cos(coord.h*Math.PI*2)*coord.s*46+'%';
      marker.style.top=50+Math.sin(coord.h*Math.PI*2)*coord.s*46+'%';
      shade.value=Math.round(coord.v*100);
      $(dialog,'output').textContent=color;
    }
    function updateColor() {
      color=hsv(coord.h,coord.s,coord.v); draw();
      void request('save-prompt',{color});
    }
    function point(event) {
      const box=wheel.getBoundingClientRect(), radius=box.width/2;
      const x=event.clientX-box.left-radius, y=event.clientY-box.top-radius;
      coord.h=(Math.atan2(y,x)/(2*Math.PI)+1)%1;
      coord.s=Math.min(Math.hypot(x,y)/radius,1);
      if (coord.v===0) coord.v=1;
      updateColor();
    }
    wheel.onpointerdown=e=>{ wheel.setPointerCapture(e.pointerId); point(e); };
    wheel.onpointermove=e=>{ if (wheel.hasPointerCapture(e.pointerId)) point(e); };
    shade.oninput=()=>{ coord.v=Number(shade.value)/100; updateColor(); };
    for (const b of dialog.querySelectorAll('[data-color]')) b.onclick=()=>{ coord=toHSV(b.dataset.color); updateColor(); };
    const count=()=>{ $(dialog,'[data-word-count]').textContent=Array.from(text.value).length+' 字'; };
    text.oninput=()=>{ count(); void request('save-prompt',{text:text.value}); };
    count();
    size.oninput=()=>request('save-prompt',{font:Number(size.value)});
    mirror.onchange=()=>request('save-prompt',{mirror:mirror.checked});
    $(dialog,'[data-close]').onclick=()=>dialog.close();
    const hideText = $(dialog,'[data-hide-text]');
    hideText.hidden = !currentState?.prompt;
    hideText.onclick=()=>request('hide-prompt');
    draw(); dialog.showModal();
    text.focus();
    void request('show-prompt');
  }
  function add(d) {
    const card = document.createElement('section');
    card.className = 'display';
    card.innerHTML = '<div class="heading"><span class="muted"></span><h2></h2><input type="checkbox" aria-label="参与全屏柔光灯"></div><div class="preview"><div class="scene" role="img" aria-label="模拟显示器照亮人脸的效果"><i></i></div><div class="palette"><div class="reflection" aria-hidden="true"><i></i></div><div class="tones"><div class="wheel"><i class="marker"></i></div><input class="shade" type="range" min="0" max="100" aria-label="颜色明暗"></div></div></div><div class="row"><button data-color="#FFD6AD">暖白</button><button data-color="#FFFFFF">白</button><button data-color="#CCE3FF">冷白</button><i class="spacer"></i><input class="hex" type="text" maxlength="7" aria-label="RGB 十六进制"></div><div class="backlight"><span>硬件背光</span><output></output></div><input class="hardware" type="range" min="0" max="100" aria-label="硬件背光">';
    $(card, '.heading span').textContent = String(d.number).padStart(2, '0');
    $(card, 'h2').textContent = d.name;
    $(card, 'h2').title = d.name;
    const wheel = $(card, '.wheel'), shade = $(card, '.shade'), hex = $(card, '.hex');
    const slider = $(card, '.hardware');
    let backlight = d.target ?? d.hardware ?? 100;
    let color = d.color;
    function illuminate() {
      const level = Math.pow(backlight / 100, 0.62);
      const channels = color.slice(1).match(/../g).map(v => Math.round(parseInt(v,16) * level));
      $(card, '.preview').style.setProperty('--light', 'rgb(' + channels.join(',') + ')');
    }
    let coordinates = toHSV(color);
    function draw() {
      illuminate();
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
      backlight = Number(slider.value); illuminate();
      $(card,'output').textContent = slider.value + '%';
      void request('brightness', { id:d.id, value:Number(slider.value) });
    };
    draw();
    rows.set(d.id, {
      card, update(model) {
        $(card, '[type=checkbox]').checked = model.enabled;
        const value = model.target ?? model.hardware;
        if (backlight !== (value ?? 100)) { backlight = value ?? 100; illuminate(); }
        slider.hidden = value == null;
        if (value != null && !slider.matches(':active')) slider.value = value;
        $(card,'output').textContent = value == null ? (model.pending ? '读取中…' : '当前连接不支持') : value + '%';
      }
    });
    container.append(card);
  }
  subscribe(next => {
    currentState = next;
    const hideText = $(dialog, '[data-hide-text]');
    if (hideText) hideText.hidden = !next.prompt;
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
if (role === 'prompt') {
  root.innerHTML = '<div class="caption"><div class="reel" tabindex="0"></div><div class="caption-controls"><button data-play>播放</button><button data-rewind title="回车键回到开头">↤</button><label>速度 <input data-speed type="range" min="10" max="140" value="42"></label><output>42</output><button data-hide title="收起文字">×</button></div><i class="caption-corner" data-corner="nw"></i><i class="caption-corner" data-corner="ne"></i><i class="caption-corner" data-corner="sw"></i><i class="caption-corner" data-corner="se"></i></div>';
  const caption=$(root,'.caption'), reel=$(caption,'.reel'), play=$(caption,'[data-play]');
  const rewind=$(caption,'[data-rewind]'), speed=$(caption,'[data-speed]');
  let running=false, position=0, frame=0;
  function setRunning(value) {
    running=value; play.textContent=value?'暂停':'播放'; frame=0;
  }
  function restart() { setRunning(false); reel.scrollTop=position=0; }
  function toggle() { if (!running) position=reel.scrollTop; setRunning(!running); }
  play.onclick=toggle;
  rewind.onclick=restart;
  $(caption,'[data-hide]').onclick=()=>request('hide-prompt');
  speed.oninput=()=>{
    $(caption,'output').textContent=speed.value;
    void request('save-prompt',{speed:Number(speed.value)});
  };
  let gesture;
  caption.onpointerdown=e=>{
    if (e.button!==0 || e.target.closest('button,input,label')) return;
    const corner=e.target.closest('[data-corner]')?.dataset.corner;
    caption.setPointerCapture(e.pointerId);
    gesture={corner,x:e.screenX,y:e.screenY,left:window.screenX,top:window.screenY,
      width:window.innerWidth,height:window.innerHeight};
    root.classList.add('dragging-caption');
    if (corner) root.dataset.resizing=corner;
  };
  caption.onpointermove=e=>{
    if (!gesture || !caption.hasPointerCapture(e.pointerId)) return;
    const dx=e.screenX-gesture.x, dy=e.screenY-gesture.y;
    if (Math.abs(dx)+Math.abs(dy)<2) return;
    if (!gesture.corner) {
      void request('move-prompt',{x:gesture.left+dx,y:gesture.top+dy});
      return;
    }
    const west=gesture.corner.endsWith('w'), north=gesture.corner.startsWith('n');
    const width=Math.max(310,Math.min(1600,gesture.width+(west?-dx:dx)));
    const height=Math.max(140,Math.min(1000,gesture.height+(north?-dy:dy)));
    void request('resize-prompt',{
      x:gesture.left+(west?gesture.width-width:0),
      y:gesture.top+(north?gesture.height-height:0),
      width,height
    });
  };
  caption.onlostpointercapture=()=>{
    gesture=null;
    root.classList.remove('dragging-caption');
    delete root.dataset.resizing;
  };
  document.addEventListener('keydown', e=>{
    if (e.repeat || e.altKey || e.metaKey || e.ctrlKey || e.shiftKey) return;
    if (e.code === 'Space') { e.preventDefault(); toggle(); }
    if (['Enter','NumpadEnter'].includes(e.code)) { e.preventDefault(); restart(); }
  });
  function tick(time) {
    if (running) {
      if (frame) position+=Math.min(time-frame,100)*Number(speed.value)/1000;
      frame=time;
      reel.scrollTop=position;
      if (position>=reel.scrollHeight-reel.clientHeight) setRunning(false);
    }
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
  subscribe(data=>{
    if (data.promptCommand==='play') toggle();
    if (data.promptCommand==='restart') restart();
    const model=data.settings?.prompt;
    if (!model) return;
    if (reel.textContent!==model.text) { reel.textContent=model.text; restart(); }
    reel.style.color=model.color || '#000000';
    reel.style.fontSize=(model.font || 38)+'px';
    reel.style.transform=model.mirror?'scaleX(-1)':'';
    if (!speed.matches(':active')) speed.value=model.speed || 42;
    $(root,'output').textContent=speed.value;
  });
}
