'use strict';
const { app, net } = require('electron');
const repo = 'AIPlayerDayu/dayu-softbox';

function versionParts(label) {
  if (typeof label !== 'string' || !/^v?\d+\.\d+(?:\.\d+)?$/.test(label)) throw new Error('无法识别版本号。');
  const [major, minor, patch = 0] = label.replace(/^v/, '').split('.').map(Number);
  return [major, minor, patch];
}

function describeRelease(local, remote, platform) {
  const tag = remote.tag_name;
  const current = versionParts(local), latest = versionParts(tag);
  const firstDiff = latest.findIndex((number, index) => number !== current[index]);
  if (firstDiff < 0) return { message:'当前已是最新版本。' };
  if (latest[firstDiff] < current[firstDiff]) return { message:'公开版为 ' + tag + '，本机版本较新。' };
  const asset = { win32:'Dayu-Softbox-Windows.exe', linux:'Dayu-Softbox-Linux.deb', darwin:'Dayu-Softbox-Mac.dmg' }[platform];
  if (!asset || !remote.assets.some(a => a.name === asset)) return { message:'发现 ' + tag + '，当前系统的安装包尚未就绪。' };
  return { message:'发现新版本 ' + tag, url:'https://github.com/' + repo + '/releases/download/' + tag + '/' + asset };
}

async function check() {
  const version = app.getVersion();
  try {
    const response = await net.fetch('https://api.github.com/repos/' + repo + '/releases/latest', {
      cache:'no-store', signal:AbortSignal.timeout(12000), headers:{ 'User-Agent':'Dayu-Softbox/' + version }
    });
    if (!response.ok) throw new Error();
    return { version, ...describeRelease(version, await response.json(), process.platform) };
  } catch {
    return { version, failed:true, message:'暂时无法连接更新服务，请稍后重试。' };
  }
}
module.exports = { check, describeRelease };
