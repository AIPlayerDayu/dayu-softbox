'use strict';
const { execFile } = require('node:child_process');
const { promisify } = require('node:util');
const exec = promisify(execFile);
const options = { timeout: 6500, windowsHide: true, maxBuffer: 256 * 1024 };

async function run(file, args) {
  return (await exec(file, args, options)).stdout.trim();
}

async function windowsBrightness(display, value) {
  if (!display.internal) return null;
  const read = '$m=Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness | Where-Object Active; if (@($m).Count -eq 1) { [int]$m.CurrentBrightness }';
  const write = value == null ? '' :
    '$b=Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods | Where-Object Active; if (@($b).Count -ne 1) { exit 1 }; ' +
    'Invoke-CimMethod -InputObject $b -MethodName WmiSetBrightness -Arguments @{Timeout=[uint32]0;Brightness=[byte]' + value + '} | Out-Null; ';
  const result = await run('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', write + read]);
  return /^\d{1,3}$/.test(result) ? Number(result) : null;
}

async function linuxBrightness(display, value, displays) {
  if (display.internal) {
    const args = ['--class=backlight'];
    let device = await run('brightnessctl', [...args, '--machine-readable', 'info']);
    if (!device || device.includes('\n')) return null;
    if (value != null) {
      device = await run('brightnessctl', [...args, '--device=' + device.split(',')[0], '--machine-readable', 'set', value + '%']);
    }
    const percentage = device.split(',')[3];
    return /^\d{1,3}%$/.test(percentage) ? Number(percentage.slice(0, -1)) : null;
  }
  const detection = await run('ddcutil', ['detect', '--brief']);
  const candidates = detection.split(/\n(?=Display \d+)/).flatMap(block => {
    const bus = /I2C bus:\s+\/dev\/i2c-(\d+)/.exec(block);
    const monitor = /Monitor:\s+(.*)/.exec(block);
    return bus && monitor ? [{ bus: bus[1], name: monitor[1].toLowerCase() }] : [];
  });
  const label = display.label.trim().toLowerCase();
  const matched = label && displays.filter(d => d.label.trim().toLowerCase() === label).length === 1
    ? candidates.filter(d => d.name.includes(label)) : [];
  if (matched.length !== 1) return null;
  const args = ['--bus', matched[0].bus, '--terse'];
  const read = async () => {
    const text = await run('ddcutil', [...args, 'getvcp', '10']);
    const match = /VCP\s+10\s+C\s+(\d+)\s+(\d+)/i.exec(text);
    return match && Number(match[2]) > 0 ? [Number(match[1]), Number(match[2])] : null;
  };
  const initial = await read();
  if (!initial) return null;
  if (value == null) return Math.round(initial[0] / initial[1] * 100);
  await run('ddcutil', [...args, 'setvcp', '10', String(Math.round(value * initial[1] / 100))]);
  const result = await read();
  return result ? Math.round(result[0] / result[1] * 100) : null;
}

module.exports = async function brightness(display, value, displays) {
  try {
    if (process.platform === 'win32') return await windowsBrightness(display, value);
    if (process.platform === 'linux') return await linuxBrightness(display, value, displays);
  } catch {
    return null;
  }
  return null;
};
