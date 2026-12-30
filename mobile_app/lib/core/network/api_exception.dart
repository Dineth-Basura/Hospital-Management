import 'package:dio/dio.dart';

/// User-presentable API error, built from the backend's ApiError body.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.fieldErrors = const {}});

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  factory ApiException.fromDio(DioException e) {
    final data = e.response?.data;
    final status = e.response?.statusCode;
    if (data is Map) {
      final fields = <String, String>{};
      final raw = data['fieldErrors'];
      if (raw is Map) {
        raw.forEach((k, v) => fields['$k'] = '$v');
      }
      var msg = (data['message'] ?? 'Request failed').toString();
      if (fields.isNotEmpty) {
        msg = fields.entries.map((f) => _describe(f.key, f.value)).toSet().join('\n');
      }
      return ApiException(msg, statusCode: status, fieldErrors: fields);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiException('The server took too long to respond. Please try again.', statusCode: status);
      case DioExceptionType.connectionError:
        return ApiException('Cannot reach the hospital server. Check your connection and try again.', statusCode: status);
      default:
        return ApiException(status == null ? 'Network error' : 'Request failed ($status)', statusCode: status);
    }
  }

  /// "prescription[0].quantity" + "must be greater than or equal to 1" -> "Prescription 1 quantity: must be ...".
  /// Messages that already read as a sentence (start with a capital letter) are kept as they are.
  static String _describe(String field, String message) {
    if (message.isNotEmpty && message[0] == message[0].toUpperCase() && message[0] != message[0].toLowerCase()) {
      return message;
    }
    final label = field
        .replaceAllMapped(RegExp(r'\[(\d+)\]'), (m) => ' ${int.parse(m[1]!) + 1}')
        .replaceAll('.', ' ')
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]!.toLowerCase()}');
    return '${label[0].toUpperCase()}${label.substring(1)}: $message';
  }

  @override
  String toString() => message;
}
