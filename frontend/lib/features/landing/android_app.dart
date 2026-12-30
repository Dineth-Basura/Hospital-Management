import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/browser_nav.dart';

/// Starts the download of the Android app and explains how to install it.
void downloadAndroidApp(BuildContext context) {
  // The server sends the file as an attachment: the browser saves it and this page stays open.
  openInSameTab('${AppConfig.apiBaseUrl}/public/mobile-app/download');
  showDialog<void>(context: context, builder: (_) => AndroidAppDialog(serverAddress: appOrigin));
}

/// Install steps, with the address the app asks for.
class AndroidAppDialog extends StatelessWidget {
  const AndroidAppDialog({super.key, required this.serverAddress});

  /// The address this website was opened on, e.g. http://192.168.1.20:8080.
  final String serverAddress;

  /// "localhost" is only this computer: a phone cannot use it.
  bool get _thisComputerOnly =>
      const {'', 'localhost', '127.0.0.1', '[::1]', '::1'}.contains(Uri.tryParse(serverAddress)?.host ?? '');

  /// A hosted website. Its app is built with this address, so nobody has to join a Wi-Fi or type an address.
  bool get _hosted => serverAddress.startsWith('https://');

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.install_mobile_rounded, color: AppColors.primary, size: 36),
        title: const Text('Your download has started', textAlign: TextAlign.center),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _Step(1, 'Your browser may warn about the file, as it does for apps from outside Google Play. '
                  'Choose Keep or Download anyway.'),
              const _Step(2, 'Open MediCare-HMS.apk on your Android phone. If you downloaded it on a computer, copy it '
                  'to the phone first.'),
              const _Step(3, 'Android may ask you to allow installing apps from your browser. Allow it only if you '
                  'downloaded the file from this website.'),
              if (!_hosted)
                const _Step(4, 'Connect the phone to the same Wi-Fi as the hospital server and open the app.'),
              if (_hosted)
                const _Step(4, 'Open the app and sign in or register. Only if it cannot reach the hospital, press '
                    '"Change server address" and enter:')
              else
                _Step(
                  5,
                  _thisComputerOnly
                      ? 'Press "Change server address" in the app and enter the address of the hospital server. Ask '
                          'the hospital for it.'
                      : 'Press "Change server address" in the app and enter:'),
              if (!_thisComputerOnly)
                Container(
                  margin: const EdgeInsets.only(left: 38),
                  padding: const EdgeInsets.only(left: 14),
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Expanded(
                      child: SelectableText(serverAddress, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      tooltip: 'Copy address',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () => Clipboard.setData(ClipboardData(text: serverAddress)),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        ],
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: AppColors.primaryLight,
            child: Text('$number',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(height: 1.5))),
        ]),
      );
}
