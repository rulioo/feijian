# Feijian 的老 macOS 版（10.9.5 起）

这个目录是给**跑不了 Flutter 的老 Mac** 准备的一份拷贝。把整个 `macos/` 文件夹拷过去就能用——U 盘、`scp`、压缩后发邮件都行。

## 它是什么

一个独立的小客户端，用 macOS 自带的 **Python 2.7.5** 运行（10.9.5 自带，不需要安装任何东西）。它遵循和 app 完全一样的协议（`design.md` §4.1–4.6），所以能和 Windows、Android 上的 app **互相发现、互发文字、互传单个文件**。

**它不是什么**：不是 Flutter 那套 app。没有窗口（是命令行），没有历史记录，不支持文件夹，不支持断点续传，没有相册和托盘。

## 怎么跑

在终端里：

```sh
cd macos
python mac_peer.py --name Old-Mac --inbox ~/Desktop/Feijian
```

- `--name` 是别人在设备列表里看到的名字。
- `--inbox` 是接收文件的目录，不存在会自动创建。
- 第一次运行如果系统问是否允许接受入站连接，选允许。

启动后会打印自己的 id 和端口，然后给出提示符 `> `。同网段的 app 会在几秒内看到 `Old-Mac`。

## 命令

| 命令 | 作用 |
|---|---|
| `list` | 列出听到的设备（编号、名字、id、IP:端口） |
| `send 1 你好` | 给第 1 台设备发文字，等送达回执 |
| `file 1 ~/Desktop/a.pdf` | 给它发一个文件 |
| `connect 1` | 立刻拨过去，不等下一次广播 |
| `help` | 命令列表 |
| `quit` | 发 `bye` 后退出 |

`<谁>` 可以是编号、id 前缀，或者名字的一部分。

其他选项：`--port`（本机 TCP 端口）、`--discovery-port`（UDP 端口，**一般不要改**）、`--id`（固定设备 id，让 app 认得出还是那台机器）、`--decline`（一律拒收文件）、`--verbose`（打印每一帧）。

## 一个命名上的坑

`macos/` 是 **Flutter 自己的 macOS 平台目录名**。这个项目没有 macOS 平台目标，所以 Flutter 在这里找不到该构建的东西——但它仍然会把这个文件夹当成平台目录，在每次 `flutter build` / `pub get` 时往里写 `Flutter/ephemeral/` 和 `GeneratedPluginRegistrant.swift`。

那些是生成物，已经在根 `.gitignore` 里挡掉（`/macos/Flutter/`），不影响这个文件夹里的两样东西：`mac_peer.py` 和本说明。

如果以后有人跑 `flutter create --platforms=macos .`，它会把一套 Xcode 工程倒进这个目录。**不要那么做**——这个项目没有 macOS 版本，这个文件夹只是一个老 macOS 机器的收发客户端。

## 这个文件从哪来

`macos/mac_peer.py` 是 **`tool/mac_peer.py` 的拷贝**，源头在 `tool/`。改了源头之后要重新拷一次，否则会分叉：

```sh
cp tool/mac_peer.py macos/mac_peer.py
```

## 更多

- 原理、为什么不能用 Flutter、排错表、以及**哪些验证过、哪些没有**：仓库根的 `howtoinstall.md` **第九节**。
- 传输是明文的（`design.md` §9.1），只在自己信任的局域网里用。
