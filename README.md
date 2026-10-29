# Feijian

零配置、无服务器、纯局域网的 P2P 文件与消息传输工具。

打开就能用：同一网段内的设备互相自动发现，点一下就能传文件、发消息。没有账号，没有云端，没有中继服务器，数据不离开你的局域网。

> 体验上对标飞鸽传书（IP Messenger），但与本项目无关；命名上刻意避开，见 `design.md` §1.5。

## 功能

| | |
|---|---|
| 自动发现 | UDP 组播 + 广播双通道，零配置发现同网段设备 |
| 设备列表 | 名称、图标、IP、在线状态，实时上下线 |
| 文字消息 | UTF-8 全语言（含 emoji）、送达回执；对方离线时入队，上线自动补发 |
| 文件传输 | 任意格式，256 KB 分块流式，带进度与取消 |
| 图片 | 内联缩略图 + 全屏查看；Android 收到的图片同时进入系统相册 |
| 文件夹 | 递归传输并重建目录结构；描述不了的条目（符号链接、读不了的文件）跳过，并明确告诉发送方少了几件 |
| 拖拽发送 | Windows：把文件或文件夹拖进窗口即可 |
| 历史记录 | SQLite 本地持久化，重启后可查 |
| 托盘与单实例 | Windows：关窗口留在托盘；重复启动会激活已有窗口而不是再开一个 |
| 多语言 | v1 只有英文；i18n 框架已就位，加语言不用改代码 |

## 平台

| 平台 | 状态 |
|---|---|
| Windows 10/11 x64 | **已交付**：便携 zip + Inno Setup 安装包（含开始菜单项、卸载项、防火墙规则） |
| Android | **已交付**：APK，但用的是 debug 签名，见下面的「已知限制」 |
| iOS | **只有工程骨架，从未构建过。** iOS 只能由 macOS 的 Xcode 构建，所以仓库里没有 `.ipa`。构建、签名与上架见 [`ios/readme.md`](ios/readme.md)；只有 Windows、想把 app 装进 iPhone 的实操步骤见 [`howtoinstall.md`](howtoinstall.md) |
| macOS 10.9.5+ | **不是 app 的移植版**，而是一个独立的小客户端：用系统自带的 Python 2.7.5 运行，能被 app 发现，能收发文字和单个文件。拷 [`macos/`](macos/readme.md) 过去即可 |

## 快速开始

环境：**Flutter 3.27.4 / Dart 3.6.2**。Windows 构建还需要 Visual Studio 2022 的「使用 C++ 的桌面开发」工作负载；Android 构建需要 Android SDK。

```sh
flutter pub get
flutter run -d windows          # 或 flutter run -d <android 设备 id>
```

测试与静态检查：

```sh
flutter analyze lib test tool
flutter test                    # 756 条
```

## 打包

一条命令一个版本号，产物落在 `dist/`（`ios/` 的产物落在 `ios/`）：

| 命令 | 产物 | 说明 |
|---|---|---|
| `tool/release_windows.sh` | `dist/feijian-<版本>-windows-x64.zip` 与 `-setup.exe` | 同一次运行、同一个 staging 目录、同一次版本自增，两个交付物字节一致 |
| `tool/release_android.sh` | `dist/feijian-<版本>-release.apk` | **debug 签名**，只能自用或内部测试 |
| `tool/release_ios.sh` | `ios/feijian-<版本>-ios.ipa` | **只能在 macOS 上跑**；其他平台在改版本号之前就退出 |

规则：**每次构建版本号末位 +1，`+N` 同时递增**（`tool/bump_version.sh`）。`pubspec.yaml` 的 `version:` 是唯一真源，打包脚本会同时写好 `lib/core/constants.dart` 里的 `kAppVersion`，所以设置页显示的版本就是文件名里的版本。`dist/`、`install/`、`release/`、`ios/*.ipa` 都是产物，不进 git。

## 网络

- **端口 24250**：发现用 UDP、传输用 TCP，同一个端口（`design.md` §4.4）。刻意避开飞鸽传书的 2425，两个工具装在同一台机器上不会抢端口。
- 发现同时发组播 `239.255.42.50` 和广播 `255.255.255.255` —— 有些企业 AP 会静默丢弃组播，广播那条路是给它们留的。
- **Windows 防火墙**：首次运行会被询问联网。安装包会自动加两条**只放行专用/域网络**的入站规则，**不放行公用网络**，卸载时删除。
- 找不到设备时按这个顺序查：两台设备是否同网段 → Wi-Fi 是否开了 AP 隔离（酒店、公司网络最常见）→ 防火墙 → 本机是否有多块网卡。仍然不通就用设备页的**手动添加 IP**，这是 AP 隔离下的唯一退路。

## 安全与隐私

- **传输是明文的**（`design.md` §9.1）。只在自己信任的局域网里用，不要在公共 Wi-Fi 上传敏感文件。
- 没有账号、云端、遥测；除局域网外不发送任何数据。
- 接收端对文件名做路径穿越与 Windows 保留设备名校验（`SafeName`），不会写到目标目录之外。

## 已知限制

- 不做跨网段或互联网传输，不做群聊，**不做加密**（协议已预留升级位）。
- **没有断点续传**：中断后只能整份重发（`design.md` §4.6.1）。
- 没有剪贴板发送；只能复制消息文字。
- **Android APK 用 debug key 签名**，不能当作正式发布物分发。
- iOS 尚未构建、未在真机验证；iOS 后台传输按平台限制不支持。
- 界面目前只有英文。

## 目录结构

```
lib/
  core/       纯 Dart：发现、协议、传输、连接、模型。不 import Flutter，可脱离模拟器测试
  data/       drift + SQLite：表、DAO、仓库
  state/      Riverpod：把网络层与数据库接起来
  ui/         页面、卡片、主题
  platform/   平台差异的唯一落点：文件选择、下载目录、托盘、通知音、Wi-Fi 锁
  l10n/       生成的本地化代码（与 app_en.arb 一起提交）
test/         756 条测试，目录结构与 lib/ 对应
tool/         版本自增、三个平台的打包脚本、发现探针、给老系统用的独立 peer（mac_peer.py）
installer/    Inno Setup 脚本
macos/        老 macOS 用的独立客户端（mac_peer.py 的拷贝 + 说明）
design.md     设计文档 —— 唯一的真源：协议、数据模型、UI、平台差异，以及每个决定和它的理由
ios/readme.md iOS 的构建、安装与上架
```

## 版权

© 2026 Beijing Sailanbo Technology Development Co., Ltd.

All rights reserved. 本项目未附带开源许可证。
