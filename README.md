# 大羽柔光灯 · Dayu Softbox

把手边的显示器变成口播补光灯。每块屏可独立选择颜色和参与状态，支持的屏幕可直接调节硬件背光。每块屏的布光示意会随灯色与可读的背光值实时变化。应用包含置顶录制监视器、提词器和联系作者入口。

- [官方网站](https://www.dayuai.online/softbox/)
- [最新版安装包](https://github.com/AIPlayerDayu/dayu-softbox/releases/latest)

## 使用

1. 点击「识别屏幕」，为每块屏分别设定颜色。
2. 点击「开启全屏柔光灯」。控制台会留在屏幕上，按 Esc 退出；隐藏软件时点击任一柔光屏可唤回。
3. 「和作者交个朋友」和「提词器」编辑器在主界面内打开，点浮层之外即可关闭。
4. 编辑稿件后，文字会独立悬浮。在文字框内拖动可调整位置。框的四角都能拖动缩放，鼠标移入时显示播放和速度控件。空格播放或暂停，回车回到开头。编辑器内可改文字颜色、字号和镜像，稿件保存在本机。

5. 点击「录制视频」打开置顶监视器。确认构图后可勾选麦克风并开始录制。「停止并保存」会将文件写入系统的影片或视频目录下的「大羽柔光灯」文件夹。点击「查看录像」可定位成片。
6. 点击右上角「查看更新」查询最新公开版。有新版时，可以下载对应系统的安装包。

## 平台支持

| 平台 | 安装包 | 硬件背光 |
| --- | --- | --- |
| macOS 15+，Apple Silicon / Intel | DMG | macOS 支持的内置屏背光。Apple Silicon 支持能通过 DDC/CI 读取的外接屏。 |
| Windows 10/11 x64 | NSIS 安装程序 | 可通过 WMI 读取并控制的内建屏幕。 |
| Debian / Ubuntu 等 x64 | DEB | 内建屏需 `brightnessctl`。外接屏需 `ddcutil`、DDC/CI 和本机 I²C 访问权限，且系统识别出的型号必须能唯一匹配。多屏全屏使用 X11 或 XWayland。 |

灯面颜色和全屏补光可用性独立于硬件背光支持。首次打开监视器需允许摄像头权限。勾选麦克风录制时需允许麦克风权限。预览和录制都在本机进行。

## 构建

- macOS（Xcode Command Line Tools）：
  `SOFTBOX_MAC_ARCHS="arm64 x86_64" ./build.sh /absolute/output-directory`。
  运行脚本构建通用版本，Apple Silicon DDC 助手的上游版本固定在脚本中。
- Windows 安装包：
  `cd portable && npm ci && npm run build:win`。
- Linux 安装包：
  `cd portable && npm ci && npm run package:linux && ./build-linux-deb.sh dist/linux-unpacked dist/Dayu-Softbox-Linux.deb`。

源代码使用 MIT 许可。Apple Silicon DDC 助手来自 [m1ddc](https://github.com/waydabber/m1ddc)，其 MIT 许可随 macOS 应用打包。品牌图标和作者二维码为应用标识及联系素材。
