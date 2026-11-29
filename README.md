# 大羽柔光灯 · Dayu Softbox

把手边的显示器变成口播补光灯。每块屏可独立选择颜色和参与状态，支持的屏幕可直接调节硬件背光。应用包含本地摄像头预览、提词器和联系作者入口。

- [官方网站](https://www.dayuai.online/softbox/)
- [最新版安装包](https://github.com/AIPlayerDayu/dayu-softbox/releases/latest)

## 使用

1. 点击「识别屏幕」，为每块屏分别设定颜色。
2. 点击「开启全屏柔光灯」。控制台会留在屏幕上，按 Esc 退出；隐藏软件时点击任一柔光屏可唤回。
3. 「联系作者」和「提词器」编辑器在主界面内打开，点浮层之外即可关闭。
4. 编辑稿件后，文字会独立悬浮。直接拖动文字可调整位置。鼠标移入显示调整尺寸、播放和速度控件。空格播放或暂停，回车回到开头。编辑器内可改文字颜色、字号和镜像，稿件保存在本机。

## 平台支持

| 平台 | 安装包 | 硬件背光 |
| --- | --- | --- |
| macOS 15+，Apple Silicon / Intel | DMG | macOS 支持的内置屏背光。Apple Silicon 支持能通过 DDC/CI 读取的外接屏。 |
| Windows 10/11 x64 | NSIS 安装程序 | 可通过 WMI 读取并控制的内建屏幕。 |
| Debian / Ubuntu 等 x64 | DEB | 内建屏需 `brightnessctl`。外接屏需 `ddcutil`、DDC/CI 和本机 I²C 访问权限，且系统识别出的型号必须能唯一匹配。多屏全屏使用 X11 或 XWayland。 |

灯面颜色和全屏补光可用性独立于硬件背光支持。首次使用光影预览需要允许摄像头权限，画面只在本机显示。

## 构建

- macOS（Xcode Command Line Tools）：
  `SOFTBOX_MAC_ARCHS="arm64 x86_64" ./build.sh /absolute/output-directory`。
  运行脚本构建通用版本，Apple Silicon DDC 助手的上游版本固定在脚本中。
- Windows 安装包：
  `cd portable && npm ci && npm run build:win`。
- Linux 安装包：
  `cd portable && npm ci && npm run package:linux && ./build-linux-deb.sh dist/linux-unpacked dist/Dayu-Softbox-Linux.deb`。

源代码使用 MIT 许可。Apple Silicon DDC 助手来自 [m1ddc](https://github.com/waydabber/m1ddc)，其 MIT 许可随 macOS 应用打包。品牌图标和作者二维码为应用标识及联系素材。
