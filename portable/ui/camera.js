'use strict';
if (role === 'camera') {
  root.innerHTML = '<div class="camera-head"><label for="device">摄像头</label><select id="device" aria-label="摄像头"></select><i class="spacer"></i><time hidden></time></div><video autoplay muted playsinline></video><div class="camera-message" role="status">正在打开摄像头…</div><div class="monitor-footer"><label><input type="checkbox" data-mic checked> 麦克风</label><button data-file hidden title="打开录像所在文件夹">查看录像</button><i class="spacer"></i><button class="primary" data-record disabled>开始录制</button></div>';
  const video = $(root,'video'), message = $(root,'.camera-message'), select = $(root,'select');
  const mic = $(root,'[data-mic]'), file = $(root,'[data-file]'), record = $(root,'[data-record]'), time = $(root,'time');
  let feed, audio, recorder, epoch = 0, phase = 'idle', stopRequested = false, timer;
  function notice(text) {
    message.textContent = text;
    message.hidden = !text;
  }
  function setPhase(value) {
    phase = value;
    select.disabled = mic.disabled = phase !== 'idle';
    record.textContent = { idle:'开始录制', preparing:'准备中…', recording:'停止并保存', finishing:'正在保存…' }[phase];
    record.disabled = !feed || (phase !== 'idle' && phase !== 'recording');
    record.dataset.recording = String(phase === 'recording');
  }
  function stop() {
    stopRequested = true;
    if (recorder?.state === 'recording') {
      setPhase('finishing');
      recorder.stop();
    }
  }
  function stopAudio() {
    audio?.getTracks().forEach(t => t.stop());
    audio = null;
  }
  async function capture(device) {
    const token = ++epoch;
    feed?.getTracks().forEach(t => t.stop());
    feed = null;
    record.disabled = true;
    notice('正在打开摄像头…');
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video:{
        ...(device ? {deviceId:{exact:device}} : {}), width:{ideal:1920}, height:{ideal:1080}
      }, audio:false });
      if (epoch !== token) { stream.getTracks().forEach(t => t.stop()); return; }
      feed = stream;
      video.srcObject = stream;
      const track = stream.getVideoTracks()[0];
      track.onended = () => {
        stop();
        feed = null;
        record.disabled = true;
        notice('摄像头已断开，请重新连接并打开监视器。');
      };
      const devices = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind === 'videoinput');
      if (epoch !== token || !feed) return;
      select.replaceChildren(...devices.map((d,i) => new Option(d.label || '摄像头 ' + (i+1), d.deviceId)));
      select.value = track.getSettings().deviceId;
      notice('');
      setPhase('idle');
    } catch {
      if (token === epoch) notice('摄像头未打开，请检查权限与设备连接。');
    }
  }
  async function start() {
    setPhase('preparing');
    notice('');
    stopRequested = false;
    let opened = false;
    let writes = Promise.resolve(), failure = '', queued = 0;
    try {
      if (mic.checked) {
        try { audio = await navigator.mediaDevices.getUserMedia({audio:true}); }
        catch { throw new Error('麦克风不可用。请检查设备和权限，或关闭麦克风后录制。'); }
      }
      if (!feed?.active) throw new Error('摄像头已断开。');
      const stream = new MediaStream([...feed.getVideoTracks(), ...(audio?.getAudioTracks() || [])]);
      const mimeType = ['video/mp4;codecs=avc1,mp4a.40.2','video/mp4','video/webm;codecs=vp9,opus','video/webm']
        .find(type => MediaRecorder.isTypeSupported(type));
      if (!mimeType) throw new Error('此设备没有可用的视频编码器。');
      recorder = new MediaRecorder(stream, {mimeType});
      await request('record-begin', mimeType.includes('mp4') ? 'mp4' : 'webm');
      opened = true;
      recorder.ondataavailable = event => {
        const blob = event.data;
        if (!blob.size) return;
        queued += blob.size;
        if (queued > 48 * 1024 * 1024 && !stopRequested) {
          notice('磁盘写入较慢，正在保存已录制的部分。');
          stop();
        }
        writes = writes.then(async () => {
          if (!failure) await request('record-chunk', new Uint8Array(await blob.arrayBuffer()));
        }).catch(() => { failure = '录像写入失败，请检查磁盘空间。'; stop(); })
          .finally(() => { queued -= blob.size; });
      };
      recorder.onerror = () => { failure = '编码中断，请检查设备后重试。'; stop(); };
      recorder.onstop = async () => {
        setPhase('finishing');
        clearInterval(timer);
        stopAudio();
        await writes;
        try {
          await request('record-finish', !failure);
          if (!failure) { file.hidden = false; if (feed) notice('已保存到「视频 / 大羽柔光灯」。'); }
        } catch { failure = '录像未能保存，请检查磁盘空间和写入权限。'; }
        if (failure) notice(failure);
        recorder = null;
        time.hidden = true;
        setPhase('idle');
      };
      recorder.start(1000);
      setPhase('recording');
      const startTime = performance.now();
      time.hidden = false;
      time.textContent = '00:00';
      timer = setInterval(() => {
        const seconds = Math.floor((performance.now()-startTime)/1000);
        time.textContent = [Math.floor(seconds/60),seconds%60].map(n => String(n).padStart(2,'0')).join(':');
      }, 250);
      if (stopRequested) stop();
    } catch (error) {
      if (opened) await request('record-finish', false).catch(() => {});
      stopAudio();
      recorder = null;
      notice(error.message);
      setPhase('idle');
    }
  }
  window.softbox.subscribe(data => { if (data.stopRecording) stop(); });
  record.onclick = () => phase === 'recording' ? stop() : start();
  file.onclick = () => request('show-recording');
  select.onchange = () => capture(select.value);
  addEventListener('pagehide', () => { epoch++; feed?.getTracks().forEach(t => t.stop()); stopAudio(); });
  void capture();
}
