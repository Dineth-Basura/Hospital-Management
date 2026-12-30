import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';
import '../network/api_client.dart';
import 'auth_user.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// A Google account without a patient account yet, waiting for the remaining patient details.
class PendingGoogle {
  const PendingGoogle({required this.credential, required this.email, required this.firstName, required this.lastName});

  final String credential;
  final String email;
  final String firstName;
  final String lastName;
}

/// Holds the signed-in user and tokens, restores sessions, refreshes tokens and
/// signs the user out automatically after a period of inactivity.
class AuthState extends ChangeNotifier {
  AuthState(this._api) {
    _api.onRefresh = _refresh;
    _api.onUnauthorized = () => _expire('Your session has expired. Please sign in again.');
  }

  static const _refreshKey = 'hms_refresh_token';

  final ApiClient _api;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  AuthStatus status = AuthStatus.unknown;
  AuthUser? user;
  String? _refreshToken;
  Timer? _idleTimer;

  /// Message shown on the login page after an automatic sign-out.
  String? signOutReason;

  /// Set while a first-time Google user completes the registration page.
  PendingGoogle? pendingGoogle;

  bool get isAuthenticated => status == AuthStatus.authenticated;

  Future<void> restore() async {
    try {
      _refreshToken = await _storage.read(key: _refreshKey);
    } catch (_) {
      _refreshToken = null;
    }
    if (_refreshToken != null && await _refresh()) {
      status = AuthStatus.authenticated;
      _resetIdle();
    } else {
      status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    final res = await _api.post<Map<String, dynamic>>('/auth/login',
        body: {'username': username.trim(), 'password': password}, noAuth: true);
    await startSession(res);
  }

  // ------------------------------------------------------------ Google (patients)

  /// Has the server verify Google's ID token. The answer's `status` is SIGNED_IN (with `auth`), LINK_REQUIRED or
  /// REGISTRATION_REQUIRED.
  Future<Map<String, dynamic>> checkGoogle(String credential) =>
      _api.post<Map<String, dynamic>>('/auth/google', body: {'credential': credential}, noAuth: true);

  /// Connects Google to the existing account with the same email. Pass the result to [startSession].
  Future<Map<String, dynamic>> linkGoogle(String credential, String password) => _api.post<Map<String, dynamic>>(
      '/auth/google/link', body: {'credential': credential, 'password': password}, noAuth: true);

  Future<void> registerWithGoogle(PendingGoogle google, Map<String, dynamic> details) async {
    final res = await _api.post<Map<String, dynamic>>('/auth/google/register',
        body: {...details, 'credential': google.credential}, noAuth: true);
    await startSession(res);
  }

  void setPendingGoogle(PendingGoogle? value) {
    pendingGoogle = value;
    notifyListeners();
  }

  /// Signs in with a session issued by the server.
  Future<void> startSession(Map<String, dynamic> res) async {
    await _apply(res);
    pendingGoogle = null;
    signOutReason = null;
    status = AuthStatus.authenticated;
    _resetIdle();
    notifyListeners();
  }

  Future<void> logout({String? reason}) async {
    final token = _refreshToken;
    _clear();
    signOutReason = reason;
    notifyListeners();
    if (token != null) {
      try {
        await _api.post('/auth/logout', body: {'refreshToken': token}, noAuth: true);
      } catch (_) {/* already signed out locally */}
    }
  }

  Future<void> changePassword(String current, String next) async {
    await _api.post('/auth/change-password', body: {'currentPassword': current, 'newPassword': next});
    final me = await _api.get<Map<String, dynamic>>('/auth/me');
    user = AuthUser.fromJson(me);
    notifyListeners();
  }

  /// Call on any user interaction to postpone the inactivity timeout.
  void touch() {
    if (isAuthenticated) _resetIdle();
  }

  Future<bool> _refresh() async {
    final token = _refreshToken;
    if (token == null) return false;
    try {
      final res = await _api.post<Map<String, dynamic>>('/auth/refresh', body: {'refreshToken': token}, noAuth: true);
      await _apply(res);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _apply(Map<String, dynamic> res) async {
    _api.accessToken = res['accessToken'] as String;
    _refreshToken = res['refreshToken'] as String;
    user = AuthUser.fromJson(res['user'] as Map<String, dynamic>);
    try {
      await _storage.write(key: _refreshKey, value: _refreshToken);
    } catch (_) {/* storage unavailable: session lasts for this tab only */}
  }

  void _resetIdle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(AppConfig.idleTimeout, () {
      logout(reason: 'You were signed out after ${AppConfig.idleTimeout.inMinutes} minutes of inactivity.');
    });
  }

  void _expire(String reason) {
    if (!isAuthenticated) return;
    _clear();
    signOutReason = reason;
    notifyListeners();
  }

  void _clear() {
    _idleTimer?.cancel();
    _api.accessToken = null;
    _refreshToken = null;
    user = null;
    status = AuthStatus.unauthenticated;
    _storage.delete(key: _refreshKey).catchError((_) {});
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }
}
