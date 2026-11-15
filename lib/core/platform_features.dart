import 'platform_features_stub.dart'
    if (dart.library.js_interop) 'platform_features_web.dart'
    as impl;

bool get isWebPlatform => impl.isWebPlatform;
bool get supportsLocalNotifications => impl.supportsLocalNotifications;
bool get isWebBackupNudgeEnabled => impl.isWebBackupNudgeEnabled;
bool get shouldShowIosInstallGuide => impl.shouldShowIosInstallGuide;
void dismissIosInstallGuide() => impl.dismissIosInstallGuide();
