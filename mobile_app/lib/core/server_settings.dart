import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'config.dart';
import 'network/api_client.dart';

/// The address of the hospital's server, kept on the phone.
class ServerSettings extends ChangeNotifier {
  ServerSettings(this._api) {
    _api.server = address;
  }

  static const _key = 'hms_server';

  final ApiClient _api;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  String address = AppConfig.defaultServer;

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved != null) address = normalise(saved);
    } catch (_) {/* unreadable or no longer allowed: keep the built-in address */}
    _api.server = address;
  }

  Future<void> save(String value) async {
    address = normalise(value);
    _api.server = address;
    await _storage.write(key: _key, value: address);
    notifyListeners();
  }

  /// "192.168.1.5:8080" -> "http://192.168.1.5:8080". Throws a [FormatException] with a message for the user.
  /// Plain http is only accepted inside the hospital's own network: over the internet passwords and medical data
  /// must travel encrypted.
  static String normalise(String input) {
    var text = input.trim();
    if (text.isEmpty) throw const FormatException('Enter the server address');
    if (!text.contains('://')) {
      final host = Uri.tryParse('http://$text')?.host ?? '';
      text = '${isLocalHost(host) ? 'http' : 'https'}://$text';
    }
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty || !const {'http', 'https'}.contains(uri.scheme) || uri.userInfo.isNotEmpty) {
      throw const FormatException('This is not a valid address. Example: 192.168.1.20:8080');
    }
    if (uri.scheme == 'http' && !isLocalHost(uri.host)) {
      throw const FormatException('An address on the internet must start with https://');
    }
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null).toString();
  }

  /// Whether [host] is this device, a computer name, or an address of a private network.
  static bool isLocalHost(String host) {
    final h = host.toLowerCase();
    if (h.isEmpty) return false;
    final ip = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
    if (ip != null) {
      final a = int.parse(ip[1]!), b = int.parse(ip[2]!);
      return a == 10 || a == 127 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 169 && b == 254);
    }
    if (h.contains(':')) return h == '::1' || h.startsWith('fe80') || h.startsWith('fc') || h.startsWith('fd');
    return !h.contains('.') || h.endsWith('.local') || h.endsWith('.localhost');
  }
}
