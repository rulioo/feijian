# 把 Feijian 装到 iPhone 13 上 —— 操作手册

这份手册只解决一件事：**iPhone 13 上怎么装上这个 app**。开发仍然在 Windows 上做，iOS 的构建是另一件事，需要另一套工具链。

## 一、先给结论

**你现在那台 Mac（macOS 10.5.2 + Xcode 6.2）装不了，这不是步骤问题，是版本问题。**

| 项目           | 需要什么                                                                            | 你现在有什么                           | 结论                                                                   |
| -------------- | ----------------------------------------------------------------------------------- | -------------------------------------- | ---------------------------------------------------------------------- |
| Flutter        | 3.27.4 要求 **Xcode ≥ 14**，推荐 15+（`flutter_tools/lib/src/macos/xcode.dart:23`） | Xcode **6.2**                          | 差 8 个大版本                                                          |
| Xcode 6.2 本身 | 2015 年发布，最高只认 **iOS 8.2** SDK，而且要求 **OS X 10.9.4 或更高**才能运行      | macOS 10.5.2（Leopard，2008 年）       | 这两个数字对不上 —— Xcode 6.2 装不进 10.5.2。大概是 10.10.5 记错了一位 |
| iPhone 13      | 出厂 iOS 15，现在至少 iOS 18/26                                                     | Xcode 6.2 的设备支持里根本没有这台机器 | 连"识别设备"这一步都过不去                                             |

也就是说：那台老 Mac 上连 `flutter pub get` 都跑不起来（Flutter 3.27 的 macOS 宿主要求远高于 10.10），更别说编译这个工程——它依赖 CocoaPods、现代 Swift 和一堆要求 iOS 12+ 的插件。

**所以下面不是"怎么用现有环境装"，而是"在只有 Windows 的前提下，有哪几条路能把它装到 iPhone 13 上"。**

> 如果你的目的其实是**让那台 Mac 自己能收发文件**（不进 iPhone），那有一条完全不需要换硬件的路：`tool/mac_peer.py`，用 10.9.5 自带的 Python 2.7.5 直接跑。见最后的[第九节](#九让-macos-1095-那台-mac-自己成为一台设备)。

## 二、四条路，选一条

| 路线                                                            | 需要什么                                       | 能装到 iPhone 13               | 钱         | 适合                         |
| --------------------------------------------------------------- | ---------------------------------------------- | ------------------------------ | ---------- | ---------------------------- |
| **A. 借一台现代 Mac**                                           | macOS 13+、Xcode 15+、免费 Apple ID            | 能（**7 天**后失效，重新装）   | 0          | 手边能借到 Mac 半天          |
| **B. 按小时租云 Mac**                                           | 同上，远程桌面                                 | 能（同上）                     | 几美元/天  | 一次性验证，不想碰别人的电脑 |
| **C. GitHub Actions 出未签名 ipa + Windows 上 Sideloadly 签名** | 本仓库（已在 GitHub）+ Windows + 免费 Apple ID | 能（**7 天**）                 | 0          | **最贴合你现在的情况**       |
| **D. 付费开发者账号 + TestFlight**                              | 99 美元/年，任一 Mac 或 CI                     | 能（**90 天/版**，可发给别人） | 99 美元/年 | 要给测试者/客户装            |

推荐顺序：**先走 C**（不需要任何新硬件），验证"能装、能用"之后，再决定要不要走 D。

> 三条路都绕不开一个事实：iOS 应用必须由 Apple 的工具链签名。Windows 上没有任何办法从源码直接装一个 app——下文路线 C 用的是"云上编译 + 本地签名"来把这件事拆成两半。

---

## 三、路线 C：Windows + GitHub Actions + Sideloadly（详细）

### 3.0 原理

```
GitHub 的 macOS 机器            编译（不签名）        Windows                你的 iPhone
flutter build ios --no-codesign  →  Runner.app  →  Sideloadly 用免费  →  装上，可用 7 天
                                                    Apple ID 签名并安装
```

编译需要 macOS，**签名不需要**。Apple 允许任何 Apple ID 给"自己的设备"签 7 天，Sideloadly 在 Windows 上就能干这件签名的事。

### 3.1 准备

- 仓库已经在 GitHub 上：`https://github.com/rulioo/feijian`
- 一个 Apple ID（就用你 iPhone 上登录的那个）
- Windows 上装 **iTunes**（Windows 版；Sideloadly 要靠它带的 Apple 移动设备驱动）和 **Sideloadly**（<https://sideloadly.io>）
- iPhone 13：一根数据线；iOS 16 及以上还要开**开发者模式**（见 3.6）

### 3.2 加一个构建流水线

在仓库里新建 `.github/workflows/ios-unsigned.yml`，内容如下（**这份 YAML 没有在本机跑过**——Windows 上执行不了 GitHub Actions；它是按 Flutter 官方 CI 步骤写的，第一次跑可能要微调 runner 版本）：

```yaml
name: iOS unsigned build

on:
  workflow_dispatch:        # 手动触发：仓库页面 → Actions → 这个流程 → Run workflow

jobs:
  build:
    runs-on: macos-15       # 需要 Xcode ≥ 14；macos-14 也可以
    steps:
      - uses: actions/checkout@v4

      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.27.4'
          channel: stable
          cache: true

      - name: Build (no signing)
        run: |
          flutter pub get
          flutter build ios --release --no-codesign

      - name: Package as an unsigned .ipa
        run: |
          cd build/ios/iphoneos
          mkdir -p Payload
          cp -R Runner.app Payload/
          zip -qry ../../../feijian-unsigned.ipa Payload

      - uses: actions/upload-artifact@v4
        with:
          name: feijian-unsigned-ipa
          path: feijian-unsigned.ipa
```

说明：

- 公开仓库免费；私有仓库每月有 2000 分钟额度，macOS 机器按 **10 倍**计费，也就是约 200 分钟真机时间。这个构建大约 5–10 分钟，够用很多次。
- `--no-codesign` 是刻意的：签名的活交给 Windows 上的 Sideloadly。
- 版本号来自 `pubspec.yaml`（现在 `1.0.15+21`），手机上显示的版本就是这个。

### 3.3 跑一次，下载产物

仓库页面 → **Actions** → 左侧 `iOS unsigned build` → **Run workflow**（选 `main`）→ 等几分钟 → 点进这次运行 → 页面底部 **Artifacts** → 下载 `feijian-unsigned-ipa.zip`，解压得到 `feijian-unsigned.ipa`。

### 3.4 如果 Sideloadly 说 bundle id 被占用

App 的 bundle id 现在是 `com.feijian.lan`。免费 Apple ID 只能给**自己注册过的** app id 签名，如果这个名字已经在某个开发者账号下注册过，签名会失败。

两个办法（择一）：

- 在 Sideloadly 的签名设置里改 bundle id（如果这个版本有这个选项）；
- 或者先在**你自己的一次性分支**上把 `ios/Runner.xcodeproj/project.pbxproj` 里的 `PRODUCT_BUNDLE_IDENTIFIER` 改成 `com.你的名字.feijian`，再跑 3.2 的流水线。改完的手机版和仓库里的版本就是两个不同的 app，装在同一台手机上会并存。

> 顺带：改 bundle id 不影响功能，只影响"它和 App Store 上那个是不是同一个 app"。

### 3.5 用 Sideloadly 装上去

1. 数据线连上 iPhone，手机上点"信任此电脑"。
2. 打开 Sideloadly：
   - **iOS Device** 选你的 iPhone（没出现就说明 iTunes 的驱动没装好）；
   - **IPA** 选 3.3 下载的 `feijian-unsigned.ipa`；
   - **Apple ID** 填你的 Apple ID。
3. 点 **Start**，输入 Apple ID 密码。签名在本机完成，密码是拿去向 Apple 换取签名证书的，不经过 Sideloadly 的服务器——但这毕竟是你的主账号密码，不放心的话用一个备用 Apple ID（只要能在 iPhone 上登录，就能用来签 7 天的自签应用）。开了两步验证会要求输入验证码。
4. 首次会问要不要注册设备——选是（免费账号要登记 UDID）。
5. 装完手机上会出现 `Feijian`。

### 3.6 手机端两步（很多人卡在这里）

1. **信任开发者证书**：设置 → 通用 → VPN 与设备管理 → 开发者 App → 你的 Apple ID → 信任。
2. **开发者模式**（iOS 16 及以上）：设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启手机 → 重启后再确认一次。
   这一步不做，装上的 app 打不开，或者 Sideloadly 直接报错。

### 3.7 第一次打开 app 要允许本地网络

首次启动后第一次发广播时，iOS 会弹 **"Feijian 想要查找并连接本地网络上的设备"**。

**必须点允许**。点了拒绝不会报错——设备列表会一直空着，看起来像"发现功能坏了"。改回来的位置：设置 → 隐私与安全性 → 本地网络 → Feijian。

### 3.8 7 天到期

免费 Apple ID 签的 app **7 天后失效**（图标还在，点开闪退）。办法：

- 重新用 Sideloadly 装一次（同样的 ipa 就行，不用重新编译）；
- 或者长期用的话，走路线 D，换成 TestFlight（90 天/版）。

免费账号还有别的限制：同时最多 3 个自签 app、每周最多 10 个 app id。

---

## 四、路线 A / B：有一台现代 Mac（本地或云）

如果借得到 Mac，或者按小时租一台云 Mac（MacinCloud、MacStadium、AWS EC2 Mac、Scaleway Mac mini 之类，都提供远程桌面），流程就是标准流程，**详细步骤见 [`ios/readme.md`](ios/readme.md)**，这里只列和路线 C 不同的地方：

1. Mac 上装 Xcode（15+）、CocoaPods、Flutter 3.27.4，`flutter doctor -v` 里 iOS 那一栏要是绿的。
2. `git clone` 仓库 → `flutter pub get`。
3. `open ios/Runner.xcworkspace`（**workspace，不是 .xcodeproj**）→ Runner target → Signing & Capabilities → 勾 Automatically manage signing → 选你的 Team（免费 Apple ID 加在 Xcode › Settings › Accounts 里）。
4. 手机连上 Mac，`flutter run --release`。
5. 剩下的（信任证书、开发者模式、本地网络权限）和 3.6 / 3.7 完全一样。

**云 Mac 的注意点**：远程桌面里插不了实体数据线。能用的办法是把 iPhone 连到你自己的 Windows，再用 USB 网络共享/远程 USB（多数云 Mac 服务不支持），**所以路线 B 实际上适合"打出 ipa 再回到 Windows 用 Sideloadly 装"**——也就是路线 B 只替代 3.2 的编译，签名和安装还是 3.5。

---

## 五、路线 D：付费开发者账号 + TestFlight

要给第二个人装、或者不想每 7 天重装，就走到这里：

1. 加入 Apple Developer Program（99 美元/年），个人账号通常一天内审核完。
2. 有**任一** Mac 或 CI 能出 `.ipa`（路线 A/B 的 `tool/release_ios.sh`，或路线 C 的流水线改成正常签名构建）。
3. 传到 App Store Connect（Xcode Organizer / Transporter / `xcrun altool`）→ TestFlight → 添加测试员（邮箱即可，不用登记设备）。
4. 每个构建 **90 天**有效；不需要 App Store 审核（TestFlight 只需一次简单的测试信息填写）。

App Store 正式上架的流程（截图、隐私清单、审核说明）在 [`ios/readme.md`](ios/readme.md) 的「Publishing to the App Store」一节。

---

## 六、装上去之后，验这几件事

按顺序，前一条不通不要看后一条：

1. **能打开**，设置页显示版本号 `1.0.15`（和构建的版本一致）。
2. **本地网络权限已允许**（3.7）。拒绝过的话先在设置里改回来。
3. **同一 Wi-Fi 下能看到另一台设备**：Windows 上跑同一个版本（`dist/` 里的 zip 或安装包），两台设备应在对方列表里出现。
   - 看不到先查 AP 隔离（公司/酒店 Wi-Fi 最常见），再用设备页的「手动添加 IP」。
4. **能发一条文字消息，对方收到**。
5. **能传一个文件**：Windows 发给 iPhone，接收后文件在 **Files app → 我的 iPhone → Feijian → Feijian** 里——第一层是 app 的容器目录（文件名跟着 app 显示名走），第二层才是接收目录。iOS 的接收目录是 `Documents/Feijian`，与其他平台不同，见 `ios/readme.md`。
6. **能传一个文件夹**：**这一条大概率会失败**，报"文件夹无法读取"。原因是 iOS 的文件选择器给的是 security-scoped 路径，项目里还没有调用 `startAccessingSecurityScopedResource`。这是已知缺口，见 `ios/readme.md`；目前发**单个文件**是可靠的。

已知在 iOS 上**做不到**的：收到消息没有提示音（iOS 端还没接通知音通道）、接收的图片不进相册、没有"另存为"、没有拖拽、后台不传输。

---

## 七、常见失败与原因

| 现象                                      | 原因                                    | 处理                                                                                       |
| ----------------------------------------- | --------------------------------------- | ------------------------------------------------------------------------------------------ |
| Sideloadly 里看不到 iPhone                | Windows 缺 Apple 移动设备驱动           | 装 iTunes（Windows 版），重插数据线，手机上点"信任"                                        |
| 签名失败，提示 bundle id 不可用           | `com.feijian.lan` 已被注册              | 见 3.4，改 bundle id 再构建                                                                |
| 装完点开闪退 / 提示"不受信任的开发者"     | 没信任证书                              | 设置 → 通用 → VPN 与设备管理 → 信任                                                        |
| iOS 16+ 上装不上或报开发者模式            | 开发者模式没开                          | 设置 → 隐私与安全性 → 开发者模式                                                           |
| 7 天后图标还在但点开就退                  | 免费签名到期                            | 用同一个 ipa 重新签名安装                                                                  |
| App 能开，但设备列表永远空着              | 本地网络权限被拒，或 Wi-Fi 开了 AP 隔离 | 设置里恢复权限；换网络或用「手动添加 IP」                                                  |
| 编译失败，报 iOS deployment target 太低   | 某个插件要求更高的最低版本              | 在 Xcode 里把 Runner 的 Minimum Deployment 提到报错里要求的版本（当前是 12.0）             |
| `flutter build ios` 报 CocoaPods 相关错误 | Pod 缓存坏了 / Podfile 缺失             | 首次构建会自动生成 Podfile；仍失败就 `rm -rf ios/Pods ios/Podfile.lock && flutter pub get` |

---

## 八、这份手册里哪些验证过、哪些没有

**验证过的**（在 Windows 开发机上）：

- `ios/` 平台工程已生成，`Info.plist` 的本地网络、文件共享、出口合规等键已配好；
- `tool/release_ios.sh` 在非 macOS 上会在改版本号之前退出；
- `flutter analyze lib test tool` 零告警，`flutter test` 756 条全绿；
- 接收目录在 iOS 上取 `Documents`（`lib/platform/download_path.dart` 的 `Platform.isIOS` 分支）。

**没有验证过的**（Windows 上做不到）：

- 这个工程能否编过（第一次在 macOS 上构建可能还要调部署目标或 Pods 版本）；
- 3.2 的 GitHub Actions 流水线能否一次跑通（YAML 是照 Flutter 官方 CI 步骤写的）；
- Sideloadly 的具体界面文字可能随版本变化；
- 真机上的发现与传输。

第一次走，把上面"没有验证过"的几项当成预期内的调试成本，不是"文档写错了"。

---

## 九、让 macOS 10.9.5 那台 Mac 自己成为一台设备

目标换了：不装 iPhone，而是让这台老 Mac **出现在局域网设备列表里**，能和 Windows、Android 上的 app 互发文字和单个文件。

### 9.1 为什么不复用 Flutter 工程

两条路都堵死，数字是硬的：

- Flutter 3.27.4 的**工具链**要求远高于 10.9.5 的 macOS；
- 就算工具链能跑，`flutter create` 生成的 macOS 工程里 `MACOSX_DEPLOYMENT_TARGET = 10.14`（`templates/app_shared/macos.tmpl/Runner.xcodeproj/project.pbxproj.tmpl:480`），构建出的 app 在 10.9.5 上也起不来。

所以换一条不需要编译的路：**10.9.5 自带的 Python 2.7.5**，而飞件的协议是明文 JSON over UDP/TCP（`design.md` §4.1–4.6）。`tool/mac_peer.py` 就是把那几条协议实现成一个独立的小客户端。

### 9.2 怎么跑

把仓库里的 `tool/mac_peer.py` 拷到那台 Mac（U 盘、`scp`、邮件都行），然后：

```sh
python tool/mac_peer.py --name Old-Mac --inbox ~/Desktop/Feijian
```

**不需要安装任何东西**——不装 Xcode，不装 Flutter，不装 pip 包。系统自带的 Python 2.7.5 就够。

它会打印自己的 id、TCP/UDP 端口和接收目录，然后给一个提示符。同网段的 app 会在几秒内看到 `Old-Mac`。

| 命令                     | 作用                                              |
| ------------------------ | ------------------------------------------------- |
| `list`                   | 列出听到的设备（编号、名字、id 前 8 位、IP:端口） |
| `send 1 你好`            | 给第 1 台设备发文字，等送达回执                   |
| `file 1 ~/Desktop/a.pdf` | 给它发一个文件                                    |
| `connect 1`              | 立刻拨过去，不等下一次广播                        |
| `quit`                   | 发 `bye` 后退出                                   |

`<who>` 可以是 `list` 里的编号、id 前缀，或者名字的一部分。

选项：`--port`（本机 TCP 端口）、`--discovery-port`（UDP 端口，**一般不要改**）、`--id`（固定设备 id，让 app 认得出还是那台机器）、`--inbox`（接收目录）、`--decline`（一律拒收）、`--verbose`（打印每一帧）。

### 9.3 它是什么、不是什么

能做：

- 被 app 发现、被连接；也会主动发现别人
- 收发文字，带 `msg_ack` 送达回执，重复消息会去重
- 收发**单个文件**：256 KB 分块、先写 `.part` 再改名、重名自动加 ` (1)`、发完等对端回执
- 收到的文件落在 `--inbox` 目录

不做（都是有意的）：

- **文件夹**：会回 `unsupported`，app 那边显示的就是它自己那句"不支持"
- 断点续传（app 本来也没有，§4.6.1）
- 历史记录、数据库、设置、相册、托盘
- 图片预览

### 9.4 第一次跑可能遇到的

| 现象                                    | 原因                                                | 处理                                                                      |
| --------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------- |
| `cannot bind UDP 24250`                 | 同一台机器上已经有一个实例（或 app 的调试实例）占着 | 换 `--port`，**但 UDP 端口不要换**，换了就互相听不见                      |
| `list` 是空的                           | 不同网段，或 Wi-Fi 开了 AP 隔离                     | 先确认同网段；AP 隔离下用 app 设备页的「手动添加 IP」，或在这边 `connect` |
| 收不到文件，提示 `accepting` 后再无下文 | 对端的数据连接没连上（防火墙）                      | 允许 Python 接收入站连接；或先 `send` 一条消息确认控制连接是通的          |
| 中文名显示成乱码                        | 终端编码不是 UTF-8                                  | `export LANG=en_US.UTF-8` 再跑                                            |

### 9.5 验证到哪一步（重要）

**已经在开发机（Windows，Python 3.12）上验证过的：**

- 与仓库自带的 `tool/lan_peer.dart`（用 app 自己的 `core/` 代码编出来的 Dart peer）互通：互相发现、双向文字、送达回执都对。
- 两个 `mac_peer.py` 之间传 **1 MB 文件**和 **0 字节文件**，收到的字节与源文件**完全一致**，没有 `.part` 残留。
- 它发出的 9 种帧（`hello` 控制/数据、`msg`、`msg_ack`、`ping`、`file_offer`、`file_accept`、`file_data`、`file_done`）**用 app 自己的解码器**（`FrameCodec` + `HelloPayload.from` 等）逐条解析通过——字段名和长度不是猜的，是拿 app 的解析器验的。

**没有验证的：**

- **没有在 Python 2.7.5 上跑过。** 这台开发机没有 Python 2。代码是按 2.7 写的（`from __future__ import print_function`、`str`/`unicode` 双类型判断、stdout 编码兜底、不用 f-string），但那是"照兼容写法写"，不是"在 2.7 上试过"。第一次在 Mac 上跑如果有报错，最可能是字符串编码那几行。
- 没有和真机 iPhone 互传过。
- 没有在 macOS 上验证过组播/广播的发送路径（Windows 和 macOS 的 socket 选项不完全一样，代码里已经对 `SO_REUSEPORT` 做了兼容）。
