import 'package:web/web.dart' as web;

const bool isWebPlatform = true;
const bool supportsLocalNotifications = false;
const bool isWebBackupNudgeEnabled = true;

/// iOS Safari outside an installed Home Screen web app.
bool get shouldShowIosInstallGuide {
  final ua = web.window.navigator.userAgent.toLowerCase();
  final isIpadDesktopUa =
      ua.contains('macintosh') && web.window.navigator.maxTouchPoints > 1;
  final isIos =
      ua.contains('iphone') ||
      ua.contains('ipad') ||
      ua.contains('ipod') ||
      isIpadDesktopUa;
  final isSafari =
      ua.contains('safari') &&
      !ua.contains('chrome') &&
      !ua.contains('crios') &&
      !ua.contains('fxios') &&
      !ua.contains('edgios');
  final standalone = web.window
      .matchMedia('(display-mode: standalone)')
      .matches;
  final dismissed =
      web.window.sessionStorage.getItem('finhealth_install_dismissed') == '1';
  return isIos && isSafari && !standalone && !dismissed;
}

void dismissIosInstallGuide() {
  web.window.sessionStorage.setItem('finhealth_install_dismissed', '1');
}
