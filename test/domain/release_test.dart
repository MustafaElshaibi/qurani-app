import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qurani/config.dart';
import 'package:qurani/ui/features/settings_page.dart';

void main() {
  test('the version in Settings is the one that is built', () {
    final version = RegExp(r'^version: (\S+)\+\d+$', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, version);
  });

  test('the privacy policy is a page of the site', () {
    expect(const AppConfig().privacy, 'https://quran.elshaibi.com/privacy');
  });

  test('git keeps the signing key out', () {
    for (final file in ['android/key.properties', 'key.properties', 'android/app/upload.jks', 'upload.jks', 'my.keystore']) {
      expect(Process.runSync('git', ['check-ignore', '-q', file]).exitCode, 0, reason: file);
    }
    expect(Process.runSync('git', ['check-ignore', '-q', 'android/key.properties.example']).exitCode, 1);
  });
}
