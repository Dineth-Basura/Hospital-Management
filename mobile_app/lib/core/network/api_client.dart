import 'dart:async';

import 'package:dio/dio.dart';

import 'api_exception.dart';

/// Outcome of renewing the session: a rejected token ends the session, a network problem does not.
enum RefreshResult { renewed, rejected, unreachable }

typedef TokenRefresher = Future<RefreshResult> Function();

/// Thin wrapper around Dio that adds the bearer token, transparently refreshes an expired
/// access token once, and converts failures into [ApiException].
class ApiClient {
  ApiClient() : _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 30),
          headers: {'Accept': 'application/json'},
        )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = accessToken;
        if (token != null && options.extra['noAuth'] != true) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final req = error.requestOptions;
        final shouldRefresh = error.response?.statusCode == 401 &&
            req.extra['noAuth'] != true &&
            req.extra['retried'] != true &&
            onRefresh != null;
        if (shouldRefresh) {
          final result = await _refreshOnce();
          if (result == RefreshResult.renewed) {
            req.extra['retried'] = true;
            req.headers['Authorization'] = 'Bearer $accessToken';
            try {
              return handler.resolve(await _dio.fetch(req));
            } on DioException catch (e) {
              return handler.next(e);
            }
          }
          if (result == RefreshResult.unreachable) {
            // The phone lost its connection: keep the session and report the network problem.
            return handler.next(DioException(requestOptions: req, type: DioExceptionType.connectionError));
          }
          onUnauthorized?.call();
        }
        handler.next(error);
      },
    ));
  }

  final Dio _dio;
  String _server = '';

  /// Address of the hospital server without a path, e.g. http://192.168.1.20:8080.
  String get server => _server;
  set server(String value) {
    _server = value;
    _dio.options.baseUrl = '$value/api';
  }

  String? accessToken;
  TokenRefresher? onRefresh;
  void Function()? onUnauthorized;

  Completer<RefreshResult>? _refreshing;

  Future<RefreshResult> _refreshOnce() async {
    if (_refreshing != null) return _refreshing!.future;
    final c = Completer<RefreshResult>();
    _refreshing = c;
    try {
      c.complete(await onRefresh!());
    } catch (_) {
      c.complete(RefreshResult.unreachable);
    } finally {
      _refreshing = null;
    }
    return c.future;
  }

  Future<T> _wrap<T>(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      return res.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _wrap(() => _dio.get(path, queryParameters: _clean(query)));

  Future<T> post<T>(String path, {Object? body, bool noAuth = false, Map<String, dynamic>? query, Duration? timeout}) =>
      _wrap(() => _dio.post(path,
          data: body,
          queryParameters: _clean(query),
          options: Options(extra: {'noAuth': noAuth}, receiveTimeout: timeout)));

  Future<T> put<T>(String path, {Object? body}) => _wrap(() => _dio.put(path, data: body));

  Future<T> patch<T>(String path, {Object? body}) => _wrap(() => _dio.patch(path, data: body));

  Future<T> delete<T>(String path) => _wrap(() => _dio.delete(path));

  Future<List<int>> download(String path) async {
    try {
      final res = await _dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
      return res.data ?? const [];
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> upload<T>(String path, {required List<int> bytes, required String filename, Map<String, dynamic>? fields}) {
    final form = FormData.fromMap({
      ...?fields,
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });
    return _wrap(() => _dio.post(path, data: form));
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    final m = <String, dynamic>{};
    q.forEach((k, v) {
      if (v != null && !(v is String && v.trim().isEmpty)) m[k] = v;
    });
    return m;
  }
}
