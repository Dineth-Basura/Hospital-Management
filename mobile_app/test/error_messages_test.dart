import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hms_mobile/core/network/api_exception.dart';
import 'package:hms_mobile/widgets/feedback.dart';

ApiException _from(Map<String, dynamic> body) {
  final req = RequestOptions(path: '/medical-records');
  return ApiException.fromDio(DioException(
    requestOptions: req,
    response: Response(requestOptions: req, statusCode: 400, data: body),
    type: DioExceptionType.badResponse,
  ));
}

void main() {
  test('server validation errors say which field is wrong', () {
    final e = _from({
      'message': 'Validation failed',
      'fieldErrors': {'prescription[0].quantity': 'must be greater than or equal to 1', 'temperature': 'must be less than or equal to 45.0'},
    });
    expect(e.message, contains('Prescription 1 quantity: must be greater than or equal to 1'));
    expect(e.message, contains('Temperature: must be less than or equal to 45.0'));
  });

  test('messages that are already sentences are kept', () {
    final e = _from({'message': 'Validation failed', 'fieldErrors': {'bloodPressure': 'Blood pressure must look like 120/80'}});
    expect(e.message, 'Blood pressure must look like 120/80');
  });

  test('form messages are shown to the user instead of a generic error', () {
    expect(errorText(const UserMessage('Medicine 1: pick a medicine')), 'Medicine 1: pick a medicine');
    expect(errorText(Exception('x')), 'Something went wrong. Please try again.');
  });
}
