import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('public package metadata is ready for release', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final readme = File('README.md').readAsStringSync();
    final license = File('LICENSE').readAsStringSync();
    expect(pubspec, contains('name: secure_access'));
    expect(pubspec, contains('version: 0.1.0'));
    expect(pubspec, contains('publish_to: none'));
    expect(license, contains('MIT License'));
    expect(license, contains('Copyright (c) 2026 GunLabs'));
    expect(readme, isNot(contains('../packages/secure_access')));
    expect(readme, isNot(contains('docs/')));
  });
}
