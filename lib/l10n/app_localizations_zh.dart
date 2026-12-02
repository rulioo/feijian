import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'Feijian';

  @override
  String get navDevices => '设备';

  @override
  String get navSettings => '设置';

  @override
  String get myDeviceSectionTitle => '本机';

  @override
  String get youLabel => '你';

  @override
  String get editDeviceName => '修改本机设备名称';

  @override
  String devicesOnNetworkCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '局域网内 · $count',
      zero: '未发现其他设备',
    );
    return '$_temp0';
  }

  @override
  String get statusOnline => '在线';

  @override
  String get statusOffline => '离线';

  @override
  String get scanningTitle => '正在搜索局域网内的设备…';

  @override
  String get scanningHintIntro => '请确认：';

  @override
  String get scanningHintRunning => '其他设备已打开飞件';

  @override
  String get scanningHintSameNetwork => '设备连接在同一个 Wi-Fi 或局域网';

  @override
  String scanningHintFirewall(int port) {
    return '防火墙允许飞件通过（TCP 和 UDP 端口 $port）';
  }

  @override
  String get discoveryFailedTitle => '设备发现未运行';

  @override
  String get discoveryFailedBody => '本机无法打开监听端口，所以无论局域网里有多少设备，下面的列表都不会出现内容。点“重新扫描”再试一次。';

  @override
  String get discoveryFailedDetail => '详情';

  @override
  String get addDeviceByIp => '通过 IP 添加设备';

  @override
  String get rescan => '重新扫描';

  @override
  String get sendFileAction => '发送文件';

  @override
  String get addDeviceDialogTitle => '通过 IP 添加设备';

  @override
  String get addDeviceFieldLabel => 'IP 地址';

  @override
  String get addDeviceFieldHint => '192.168.1.100';

  @override
  String get addDeviceInvalidIp => '请输入有效的 IP 地址';

  @override
  String get actionCancel => '取消';

  @override
  String get actionAdd => '添加';

  @override
  String addDeviceConnecting(String target) {
    return '正在连接 $target…';
  }

  @override
  String addDeviceAdded(String name) {
    return '已添加 $name';
  }

  @override
  String addDeviceUnreachable(String target) {
    return '无法连接 $target。请确认对方已打开飞件，且地址没有变化。';
  }

  @override
  String get addDeviceSelf => '这个地址就是本机。';

  @override
  String get addDeviceOffline => '无法添加设备：网络服务未运行。';

  @override
  String get removeDevice => '移除设备';

  @override
  String removeDeviceConfirm(String name) {
    return '从设备列表移除 $name？对话记录仍保留在本机。';
  }

  @override
  String deviceRemoved(String name) {
    return '已移除 $name';
  }

  @override
  String chatEmptyWithPeer(String name) {
    return '还没有消息。跟 $name 打个招呼吧。';
  }

  @override
  String get chatEmptyNoPeer => '在左侧选择一台设备开始聊天。';

  @override
  String get composerHint => '输入消息…';

  @override
  String get attachFile => '发送文件';

  @override
  String get attachFolder => '发送文件夹';

  @override
  String get sendMessage => '发送';

  @override
  String peerOfflineNotice(String name) {
    return '$name 已离线。消息和文件会在对方回来后发送。';
  }

  @override
  String get backTooltip => '返回';

  @override
  String get moreActions => '更多操作';

  @override
  String get viewPeerInfo => '设备信息';

  @override
  String get clearHistory => '清空聊天记录';

  @override
  String get messageActionCopy => '复制文字';

  @override
  String get messageActionDelete => '仅在本机删除';

  @override
  String get messageCopied => '已复制';

  @override
  String get messageDeleted => '已从本机删除';

  @override
  String get messageDeleteFailed => '无法删除这条消息';

  @override
  String get actionDelete => '删除';

  @override
  String clearHistoryConfirm(String name) {
    return '从本机删除这段对话的全部消息？$name 那边仍保留各自的副本。';
  }

  @override
  String get historyCleared => '聊天记录已清空';

  @override
  String get historyClearFailed => '无法清空聊天记录';

  @override
  String fileSizeBytes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 字节',
    );
    return '$_temp0';
  }

  @override
  String filePercent(int percent) {
    return '$percent%';
  }

  @override
  String get transferWaiting => '等待中';

  @override
  String get transferAwaitingAnswer => '等待你确认';

  @override
  String get transferDone => '已完成';

  @override
  String get transferFailed => '失败';

  @override
  String get transferCancelled => '已取消';

  @override
  String get transferDeclined => '已拒绝';

  @override
  String get fileOpen => '打开';

  @override
  String get fileSaveAs => '另存为…';

  @override
  String get fileOpenFailed => '本机没有可以打开这个文件的应用。';

  @override
  String get fileMissing => '文件已不在本机。';

  @override
  String get fileSaved => '已保存';

  @override
  String get fileSaveFailed => '无法保存文件。';

  @override
  String get fileCancelled => '传输已取消';

  @override
  String fileSendFailed(String file) {
    return '无法发送 $file。';
  }

  @override
  String get fileTooManyTransfers => '同时传输的文件太多了。等一个结束后再试。';

  @override
  String get fileDropToSend => '松开即可发送';

  @override
  String get fileOfferTitle => '收到文件或文件夹';

  @override
  String fileOfferBody(String name, String file, String size) {
    return '$name 想给你发送 $file（$size）';
  }

  @override
  String get fileAccept => '接收';

  @override
  String get fileDecline => '拒绝';

  @override
  String get fileActionResultAccept => '已接收';

  @override
  String get fileActionResultDecline => '已拒绝';

  @override
  String get peerInfoId => '设备 ID';

  @override
  String get peerInfoAddress => '地址';

  @override
  String get peerInfoType => '类型';

  @override
  String get peerInfoSystem => '系统';

  @override
  String get peerInfoStatus => '状态';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSectionProfile => '个人';

  @override
  String get settingsSectionFiles => '文件';

  @override
  String get settingsSectionNetwork => '网络';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionSystem => '系统';

  @override
  String get settingsSectionLanguage => '语言';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsDisplayName => '显示名称';

  @override
  String get settingsDeviceIcon => '设备图标';

  @override
  String get settingsAvatar => '头像';

  @override
  String get settingsAvatarHint => '局域网内的设备可以看到';

  @override
  String get avatarRemove => '移除头像';

  @override
  String get settingsDownloadFolder => '下载目录';

  @override
  String get settingsConfirmReceiving => '接收前确认';

  @override
  String get settingsConfirmReceivingHint => '接收文件或图片前先询问。关闭后，发到本机的文件会直接接收。';

  @override
  String get settingsListenPort => '监听端口';

  @override
  String get settingsMulticastAddress => '组播地址';

  @override
  String get settingsEnabledInterfaces => '网卡';

  @override
  String get settingsEnabledInterfacesHint => '如果列表里少了设备，取消勾选虚拟网卡（Hyper-V、VMware、WSL）。';

  @override
  String get settingsNotifications => '消息提示音';

  @override
  String get settingsLaunchAtStartup => '开机自启';

  @override
  String get settingsMinimizeToTray => '关闭时最小化到托盘';

  @override
  String get settingsBackgroundService => '后台保持在线';

  @override
  String get settingsBackgroundServiceHint => '显示一条常驻通知。关闭后，应用在后台时无法接收消息。';

  @override
  String get settingsLanguage => '应用语言';

  @override
  String get settingsVersion => '版本';

  @override
  String get settingsProtocolVersion => '协议版本';

  @override
  String get settingsLicenses => '开源许可';

  @override
  String get settingsCopyright => '© 2026 Beijing Sailanbo Technology Development Co., Ltd.';

  @override
  String get deviceIconDesktop => '台式机';

  @override
  String get deviceIconLaptop => '笔记本';

  @override
  String get deviceIconPhone => '手机';

  @override
  String get deviceIconTablet => '平板';

  @override
  String get deviceTypeWindows => 'Windows';

  @override
  String get deviceTypeAndroid => 'Android';

  @override
  String get deviceTypeIos => 'iOS';

  @override
  String get deviceTypeUnknown => '未知';

  @override
  String get messageStatusPending => '等待发送';

  @override
  String get messageStatusSent => '已发送';

  @override
  String get messageStatusDelivered => '已送达';

  @override
  String get messageStatusFailed => '未发送 — 点按重试';

  @override
  String get actionRetry => '重试';

  @override
  String get historyLoadFailed => '无法加载这段对话。';

  @override
  String get sendUnavailable => '无法发送消息：网络服务未运行。';

  @override
  String get loadingOlderMessages => '正在加载更早的消息…';

  @override
  String unreadMessagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条未读消息',
    );
    return '$_temp0';
  }

  @override
  String get notImplementedTitle => '尚未实现';

  @override
  String get notImplementedBody => '这个功能会在后续版本中加入。';

  @override
  String get close => '关闭';

  @override
  String folderFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get folderTooManyFiles => '这个文件夹里的文件太多，无法一次性描述。请分几次发送。';

  @override
  String get folderUnreadable => '无法在本机读取这个文件夹。';

  @override
  String folderItemsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '这个文件夹里有 $count 项被跳过',
    );
    return '$_temp0。链接和无法读取的项目不会发送。';
  }

  @override
  String folderSomeFilesFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '这个文件夹里有 $count 个文件没有到达',
    );
    return '$_temp0';
  }

  @override
  String folderMoreFiles(int count) {
    return '…还有 $count 个';
  }

  @override
  String get trayMenuOpen => '打开';

  @override
  String get trayMenuStatus => '状态';

  @override
  String get trayMenuQuit => '退出';

  @override
  String trayStatusOnline(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 台设备在线',
      zero: '没有设备在线',
    );
    return '$_temp0';
  }

  @override
  String get trayHintTitle => 'Feijian';

  @override
  String get trayHintBody => '飞件仍在运行，以便继续接收文件。右键点击托盘图标可以退出。';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageSimplifiedChinese => '简体中文';

  @override
  String get notificationServiceBody => '保持在线，以便接收文件';
}
