import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/core/config/app_config.dart';

void main() {
  test('accepts an absolute HTTP API URL', () {
    expect(AppConfig.fromRaw('http://localhost:3000').apiBaseUrl.port, 3000);
  });

  test('release builds require HTTPS', () {
    expect(
      () => AppConfig.fromRaw('http://pinus.example', requireHttps: true),
      throwsFormatException,
    );
    expect(
      AppConfig.fromRaw('https://pinus.example', requireHttps: true).apiBaseUrl,
      Uri.parse('https://pinus.example'),
    );
  });

  test('rejects missing API URL', () {
    expect(() => AppConfig.fromRaw(''), throwsFormatException);
  });

  test('rejects malformed API URL', () {
    expect(() => AppConfig.fromRaw('localhost:3000'), throwsFormatException);
  });
}
