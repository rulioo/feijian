import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh')
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Feijian'**
  String get appName;

  /// No description provided for @navDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get navDevices;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @myDeviceSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'THIS DEVICE'**
  String get myDeviceSectionTitle;

  /// No description provided for @youLabel.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get youLabel;

  /// No description provided for @editDeviceName.
  ///
  /// In en, this message translates to:
  /// **'Change your device name'**
  String get editDeviceName;

  /// No description provided for @devicesOnNetworkCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{NO OTHER DEVICES} =1{ON THE NETWORK · 1} other{ON THE NETWORK · {count}}}'**
  String devicesOnNetworkCount(int count);

  /// No description provided for @statusOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get statusOnline;

  /// No description provided for @statusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get statusOffline;

  /// No description provided for @scanningTitle.
  ///
  /// In en, this message translates to:
  /// **'Scanning for devices on your network...'**
  String get scanningTitle;

  /// No description provided for @scanningHintIntro.
  ///
  /// In en, this message translates to:
  /// **'Make sure:'**
  String get scanningHintIntro;

  /// No description provided for @scanningHintRunning.
  ///
  /// In en, this message translates to:
  /// **'Other devices have Feijian running'**
  String get scanningHintRunning;

  /// No description provided for @scanningHintSameNetwork.
  ///
  /// In en, this message translates to:
  /// **'You are on the same Wi-Fi or LAN'**
  String get scanningHintSameNetwork;

  /// No description provided for @scanningHintFirewall.
  ///
  /// In en, this message translates to:
  /// **'Your firewall allows Feijian (TCP and UDP port {port})'**
  String scanningHintFirewall(int port);

  /// No description provided for @discoveryFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Device discovery is not running'**
  String get discoveryFailedTitle;

  /// No description provided for @discoveryFailedBody.
  ///
  /// In en, this message translates to:
  /// **'This device could not open the port it listens on, so the list below cannot fill no matter who is on your network. Press Rescan to try again.'**
  String get discoveryFailedBody;

  /// No description provided for @discoveryFailedDetail.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get discoveryFailedDetail;

  /// No description provided for @addDeviceByIp.
  ///
  /// In en, this message translates to:
  /// **'Add device by IP'**
  String get addDeviceByIp;

  /// No description provided for @rescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get rescan;

  /// No description provided for @sendFileAction.
  ///
  /// In en, this message translates to:
  /// **'Send a file'**
  String get sendFileAction;

  /// No description provided for @addDeviceDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Add device by IP'**
  String get addDeviceDialogTitle;

  /// No description provided for @addDeviceFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get addDeviceFieldLabel;

  /// No description provided for @addDeviceFieldHint.
  ///
  /// In en, this message translates to:
  /// **'192.168.1.100'**
  String get addDeviceFieldHint;

  /// No description provided for @addDeviceInvalidIp.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid IP address'**
  String get addDeviceInvalidIp;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @addDeviceConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {target}...'**
  String addDeviceConnecting(String target);

  /// No description provided for @addDeviceAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {name}'**
  String addDeviceAdded(String name);

  /// No description provided for @addDeviceUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach a device at {target}. Check that Feijian is running on it and that its address has not changed.'**
  String addDeviceUnreachable(String target);

  /// No description provided for @addDeviceSelf.
  ///
  /// In en, this message translates to:
  /// **'That address is this device.'**
  String get addDeviceSelf;

  /// No description provided for @addDeviceOffline.
  ///
  /// In en, this message translates to:
  /// **'Cannot add a device: the network service is not running.'**
  String get addDeviceOffline;

  /// No description provided for @removeDevice.
  ///
  /// In en, this message translates to:
  /// **'Remove device'**
  String get removeDevice;

  /// No description provided for @removeDeviceConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the device list? The conversation stays on this device.'**
  String removeDeviceConfirm(String name);

  /// No description provided for @deviceRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}'**
  String deviceRemoved(String name);

  /// No description provided for @chatEmptyWithPeer.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Say hello to {name}.'**
  String chatEmptyWithPeer(String name);

  /// No description provided for @chatEmptyNoPeer.
  ///
  /// In en, this message translates to:
  /// **'Select a device on the left to start chatting.'**
  String get chatEmptyNoPeer;

  /// No description provided for @composerHint.
  ///
  /// In en, this message translates to:
  /// **'Type a message...'**
  String get composerHint;

  /// No description provided for @attachFile.
  ///
  /// In en, this message translates to:
  /// **'Send a file'**
  String get attachFile;

  /// No description provided for @attachFolder.
  ///
  /// In en, this message translates to:
  /// **'Send a folder'**
  String get attachFolder;

  /// No description provided for @sendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendMessage;

  /// No description provided for @peerOfflineNotice.
  ///
  /// In en, this message translates to:
  /// **'{name} is offline. Messages and files will be sent when they are back.'**
  String peerOfflineNotice(String name);

  /// No description provided for @backTooltip.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backTooltip;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @viewPeerInfo.
  ///
  /// In en, this message translates to:
  /// **'Device info'**
  String get viewPeerInfo;

  /// No description provided for @clearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get clearHistory;

  /// No description provided for @messageActionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get messageActionCopy;

  /// No description provided for @messageActionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete for me'**
  String get messageActionDelete;

  /// No description provided for @messageCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get messageCopied;

  /// No description provided for @messageDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted from this device'**
  String get messageDeleted;

  /// No description provided for @messageDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete this message'**
  String get messageDeleteFailed;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @clearHistoryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete every message in this conversation from this device? {name} keeps their own copy.'**
  String clearHistoryConfirm(String name);

  /// No description provided for @historyCleared.
  ///
  /// In en, this message translates to:
  /// **'History cleared'**
  String get historyCleared;

  /// No description provided for @historyClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clear the history'**
  String get historyClearFailed;

  /// No description provided for @fileSizeBytes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 byte} other{{count} bytes}}'**
  String fileSizeBytes(int count);

  /// No description provided for @filePercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String filePercent(int percent);

  /// No description provided for @transferWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get transferWaiting;

  /// No description provided for @transferAwaitingAnswer.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your answer'**
  String get transferAwaitingAnswer;

  /// No description provided for @transferDone.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transferDone;

  /// No description provided for @transferFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get transferFailed;

  /// No description provided for @transferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transferCancelled;

  /// No description provided for @transferDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get transferDeclined;

  /// No description provided for @fileOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get fileOpen;

  /// No description provided for @fileSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as...'**
  String get fileSaveAs;

  /// No description provided for @fileOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'There is no app on this device that can open this file.'**
  String get fileOpenFailed;

  /// No description provided for @fileMissing.
  ///
  /// In en, this message translates to:
  /// **'The file is no longer on this device.'**
  String get fileMissing;

  /// No description provided for @fileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get fileSaved;

  /// No description provided for @fileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The file could not be saved.'**
  String get fileSaveFailed;

  /// No description provided for @fileCancelled.
  ///
  /// In en, this message translates to:
  /// **'Transfer cancelled'**
  String get fileCancelled;

  /// No description provided for @fileSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send {file}.'**
  String fileSendFailed(String file);

  /// No description provided for @fileTooManyTransfers.
  ///
  /// In en, this message translates to:
  /// **'Too many files are already moving. Wait for one to finish and try again.'**
  String get fileTooManyTransfers;

  /// No description provided for @fileDropToSend.
  ///
  /// In en, this message translates to:
  /// **'Drop to send'**
  String get fileDropToSend;

  /// No description provided for @fileOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'Incoming file or folder'**
  String get fileOfferTitle;

  /// No description provided for @fileOfferBody.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to send you {file} ({size})'**
  String fileOfferBody(String name, String file, String size);

  /// No description provided for @fileAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get fileAccept;

  /// No description provided for @fileDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get fileDecline;

  /// No description provided for @fileActionResultAccept.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get fileActionResultAccept;

  /// No description provided for @fileActionResultDecline.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get fileActionResultDecline;

  /// No description provided for @peerInfoId.
  ///
  /// In en, this message translates to:
  /// **'Device ID'**
  String get peerInfoId;

  /// No description provided for @peerInfoAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get peerInfoAddress;

  /// No description provided for @peerInfoType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get peerInfoType;

  /// No description provided for @peerInfoSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get peerInfoSystem;

  /// No description provided for @peerInfoStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get peerInfoStatus;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsSectionProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get settingsSectionProfile;

  /// No description provided for @settingsSectionFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get settingsSectionFiles;

  /// No description provided for @settingsSectionNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get settingsSectionNetwork;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsSectionSystem;

  /// No description provided for @settingsSectionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsSectionLanguage;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsSectionAbout;

  /// No description provided for @settingsDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get settingsDisplayName;

  /// No description provided for @settingsDeviceIcon.
  ///
  /// In en, this message translates to:
  /// **'Device icon'**
  String get settingsDeviceIcon;

  /// No description provided for @settingsAvatar.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get settingsAvatar;

  /// No description provided for @settingsAvatarHint.
  ///
  /// In en, this message translates to:
  /// **'Shown to devices on your network'**
  String get settingsAvatarHint;

  /// No description provided for @avatarRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove picture'**
  String get avatarRemove;

  /// No description provided for @settingsDownloadFolder.
  ///
  /// In en, this message translates to:
  /// **'Download folder'**
  String get settingsDownloadFolder;

  /// No description provided for @settingsConfirmReceiving.
  ///
  /// In en, this message translates to:
  /// **'Confirm before receiving'**
  String get settingsConfirmReceiving;

  /// No description provided for @settingsConfirmReceivingHint.
  ///
  /// In en, this message translates to:
  /// **'Ask before accepting a file or photo. Off means anything sent to this device is received straight away.'**
  String get settingsConfirmReceivingHint;

  /// No description provided for @settingsListenPort.
  ///
  /// In en, this message translates to:
  /// **'Listen port'**
  String get settingsListenPort;

  /// No description provided for @settingsMulticastAddress.
  ///
  /// In en, this message translates to:
  /// **'Multicast address'**
  String get settingsMulticastAddress;

  /// No description provided for @settingsEnabledInterfaces.
  ///
  /// In en, this message translates to:
  /// **'Network interfaces'**
  String get settingsEnabledInterfaces;

  /// No description provided for @settingsEnabledInterfacesHint.
  ///
  /// In en, this message translates to:
  /// **'Uncheck virtual adapters (Hyper-V, VMware, WSL) if some devices are missing from the list.'**
  String get settingsEnabledInterfacesHint;

  /// No description provided for @settingsNotifications.
  ///
  /// In en, this message translates to:
  /// **'Message notifications'**
  String get settingsNotifications;

  /// No description provided for @settingsLaunchAtStartup.
  ///
  /// In en, this message translates to:
  /// **'Launch at startup'**
  String get settingsLaunchAtStartup;

  /// No description provided for @settingsMinimizeToTray.
  ///
  /// In en, this message translates to:
  /// **'Close to tray'**
  String get settingsMinimizeToTray;

  /// No description provided for @settingsBackgroundService.
  ///
  /// In en, this message translates to:
  /// **'Stay reachable in background'**
  String get settingsBackgroundService;

  /// No description provided for @settingsBackgroundServiceHint.
  ///
  /// In en, this message translates to:
  /// **'Shows a permanent notification. Without it, messages cannot be received while the app is in the background.'**
  String get settingsBackgroundServiceHint;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get settingsLanguage;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @settingsProtocolVersion.
  ///
  /// In en, this message translates to:
  /// **'Protocol version'**
  String get settingsProtocolVersion;

  /// No description provided for @settingsLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open source licenses'**
  String get settingsLicenses;

  /// No description provided for @settingsCopyright.
  ///
  /// In en, this message translates to:
  /// **'© 2026 Beijing Sailanbo Technology Development Co., Ltd.'**
  String get settingsCopyright;

  /// No description provided for @deviceIconDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get deviceIconDesktop;

  /// No description provided for @deviceIconLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop'**
  String get deviceIconLaptop;

  /// No description provided for @deviceIconPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get deviceIconPhone;

  /// No description provided for @deviceIconTablet.
  ///
  /// In en, this message translates to:
  /// **'Tablet'**
  String get deviceIconTablet;

  /// No description provided for @deviceTypeWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows'**
  String get deviceTypeWindows;

  /// No description provided for @deviceTypeAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android'**
  String get deviceTypeAndroid;

  /// No description provided for @deviceTypeIos.
  ///
  /// In en, this message translates to:
  /// **'iOS'**
  String get deviceTypeIos;

  /// No description provided for @deviceTypeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get deviceTypeUnknown;

  /// No description provided for @messageStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get messageStatusPending;

  /// No description provided for @messageStatusSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get messageStatusSent;

  /// No description provided for @messageStatusDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get messageStatusDelivered;

  /// No description provided for @messageStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Not sent — tap to try again'**
  String get messageStatusFailed;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get actionRetry;

  /// No description provided for @historyLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this conversation.'**
  String get historyLoadFailed;

  /// No description provided for @sendUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Cannot send messages: the network service is not running.'**
  String get sendUnavailable;

  /// No description provided for @loadingOlderMessages.
  ///
  /// In en, this message translates to:
  /// **'Loading earlier messages...'**
  String get loadingOlderMessages;

  /// No description provided for @unreadMessagesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread message} other{{count} unread messages}}'**
  String unreadMessagesCount(int count);

  /// No description provided for @notImplementedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not implemented yet'**
  String get notImplementedTitle;

  /// No description provided for @notImplementedBody.
  ///
  /// In en, this message translates to:
  /// **'This arrives in a later milestone.'**
  String get notImplementedBody;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @folderFileCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String folderFileCount(int count);

  /// No description provided for @folderTooManyFiles.
  ///
  /// In en, this message translates to:
  /// **'This folder holds too many files to describe in one go. Send a part of it instead.'**
  String get folderTooManyFiles;

  /// No description provided for @folderUnreadable.
  ///
  /// In en, this message translates to:
  /// **'That folder cannot be read on this device.'**
  String get folderUnreadable;

  /// Said to the sender at the moment the folder is offered. The walk can describe only files and directories, so a link or a file that vanished from under it is left out of the offer entirely — the receiver never learns of it, which is why this sentence has to appear here or nowhere.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item in this folder was skipped} other{{count} items in this folder were skipped}}. Links and unreadable items are not sent.'**
  String folderItemsSkipped(int count);

  /// No description provided for @folderSomeFilesFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file in this folder did not arrive} other{{count} files in this folder did not arrive}}'**
  String folderSomeFilesFailed(int count);

  /// No description provided for @folderMoreFiles.
  ///
  /// In en, this message translates to:
  /// **'…and {count} more'**
  String folderMoreFiles(int count);

  /// No description provided for @trayMenuOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get trayMenuOpen;

  /// No description provided for @trayMenuStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get trayMenuStatus;

  /// No description provided for @trayMenuQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get trayMenuQuit;

  /// First line of the tray menu's Status submenu. The zero case is the "nobody is around" row, which is why there is no separate key for it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No devices online} =1{1 device online} other{{count} devices online}}'**
  String trayStatusOnline(int count);

  /// No description provided for @trayHintTitle.
  ///
  /// In en, this message translates to:
  /// **'Feijian'**
  String get trayHintTitle;

  /// No description provided for @trayHintBody.
  ///
  /// In en, this message translates to:
  /// **'Feijian is still running so it can keep receiving files. Right-click the tray icon to quit.'**
  String get trayHintBody;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageSimplifiedChinese.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageSimplifiedChinese;

  /// No description provided for @notificationServiceBody.
  ///
  /// In en, this message translates to:
  /// **'Staying online to receive files'**
  String get notificationServiceBody;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en': return AppLocalizationsEn();
    case 'zh': return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
