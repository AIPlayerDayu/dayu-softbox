'use strict';
const { app, shell } = require('electron');
const fs = require('node:fs/promises');
const path = require('node:path');
const { randomUUID } = require('node:crypto');

// Keep only the current MediaRecorder chunk in memory while writing long takes.
class RecordingFile {
  busy = false;
  handle = null;
  lastSaved = null;
  async begin(extension) {
    if (this.busy || !['mp4', 'webm'].includes(extension)) throw new Error('无法创建录像文件。');
    this.busy = true;
    try {
      const directory = path.join(app.getPath('videos'), '大羽柔光灯');
      await fs.mkdir(directory, { recursive:true });
      const stamp = new Date().toISOString().replace(/[:.]/g, '-');
      this.path = path.join(directory, '口播 ' + stamp + ' ' + randomUUID().slice(0, 6) + '.' + extension);
      this.handle = await fs.open(this.path, 'wx');
      this.bytes = 0;
    } catch (error) {
      this.busy = false;
      throw error;
    }
  }
  async append(bytes) {
    if (!this.handle || !(bytes instanceof Uint8Array)) throw new Error('录像文件尚未打开。');
    await this.handle.writeFile(bytes);
    this.bytes += bytes.length;
  }
  async finish(complete) {
    try {
      if (this.handle) {
        await this.handle.close();
        if (!this.bytes) {
          await fs.unlink(this.path);
          if (complete) throw new Error('没有收到录像画面。');
        } else if (complete) {
          this.lastSaved = this.path;
        }
      }
    } finally {
      this.handle = null;
      this.busy = false;
    }
  }
  showLast() { if (this.lastSaved) shell.showItemInFolder(this.lastSaved); }
}
module.exports = RecordingFile;
