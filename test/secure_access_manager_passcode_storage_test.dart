import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_access/secure_access.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSecureStoragePlatform extends FlutterSecureStoragePlatform {
  _FakeSecureStoragePlatform({
    Map<String, String>? seed,
    this.throwOnRead = false,
    this.throwOnWrite = false,
    this.throwOnDelete = false,
    this.hangOnRead = false,
  }) : _values = Map<String, String>.from(seed ?? <String, String>{});

  final Map<String, String> _values;
  final bool throwOnRead;
  final bool throwOnWrite;
  final bool throwOnDelete;
  final bool hangOnRead;

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async => _values.containsKey(key);

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    if (throwOnDelete) {
      throw PlatformException(code: 'delete_failed');
    }
    _values.remove(key);
  }

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    _values.clear();
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    if (hangOnRead) return Completer<String?>().future;
    if (throwOnRead) {
      throw PlatformException(code: 'read_failed');
    }
    return _values[key];
  }

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async => Map<String, String>.from(_values);

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    if (throwOnWrite) {
      throw PlatformException(code: 'write_failed');
    }
    _values[key] = value;
  }
}

void main() {
  const secureStorage = FlutterSecureStorage();
  const legacyKey = 'secure_access.passcode';
  const unrelatedKey = 'secure_access.biometric_enabled';
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform();
  });

  group('SecureAccessManager passcode storage', () {
    test('timeout_without_legacy_is_failure', () async {
      FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
        hangOnRead: true,
      );
      await expectLater(
        SecureAccessManager.loadPasscode(failOnReadError: true),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('default timeout keeps existing unconfigured behavior', () async {
      FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
        hangOnRead: true,
      );
      expect(await SecureAccessManager.loadPasscode(), isNull);
    });

    test('strict timeout uses a trusted legacy value', () async {
      SharedPreferences.setMockInitialValues({legacyKey: '123456'});
      FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
        hangOnRead: true,
      );
      expect(
        await SecureAccessManager.loadPasscode(failOnReadError: true),
        '123456',
      );
    });

    test('strict isPasscodeSet propagates timeout', () async {
      FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
        hangOnRead: true,
      );
      await expectLater(
        SecureAccessManager.isPasscodeSet(failOnReadError: true),
        throwsA(isA<TimeoutException>()),
      );
    });

    test(
      'savePasscodeInternal stores passcode outside legacy shared preferences',
      () async {
        SharedPreferences.setMockInitialValues({unrelatedKey: true});

        await SecureAccessManager.savePasscodeInternal('246810');

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
        expect(await secureStorage.read(key: legacyKey), '246810');
      },
    );

    test(
      'loadPasscode migrates legacy shared preferences value and clears old key',
      () async {
        SharedPreferences.setMockInitialValues({
          legacyKey: '135790',
          unrelatedKey: true,
        });

        final passcode = await SecureAccessManager.loadPasscode();

        final prefs = await SharedPreferences.getInstance();
        expect(passcode, '135790');
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
        expect(await secureStorage.read(key: legacyKey), '135790');
      },
    );

    test(
      'clearPasscode removes secure storage value and legacy shared preferences key',
      () async {
        SharedPreferences.setMockInitialValues({
          legacyKey: '111111',
          unrelatedKey: true,
        });
        await secureStorage.write(key: legacyKey, value: '222222');

        expect(await SecureAccessManager.clearPasscode(), isTrue);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
        expect(await secureStorage.read(key: legacyKey), isNull);
      },
    );

    test(
      'loadPasscode prefers secure storage without recreating legacy shared preferences write',
      () async {
        SharedPreferences.setMockInitialValues({unrelatedKey: true});
        await secureStorage.write(key: legacyKey, value: '999999');

        final passcode = await SecureAccessManager.loadPasscode();

        final prefs = await SharedPreferences.getInstance();
        expect(passcode, '999999');
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
      },
    );

    test(
      'loadPasscode falls back to legacy prefs when secure read throws',
      () async {
        SharedPreferences.setMockInitialValues({
          legacyKey: '654321',
          unrelatedKey: true,
        });
        final platform = _FakeSecureStoragePlatform(throwOnRead: true);
        FlutterSecureStoragePlatform.instance = platform;

        final passcode = await SecureAccessManager.loadPasscode();

        final prefs = await SharedPreferences.getInstance();
        expect(passcode, '654321');
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
        expect(platform._values[legacyKey], '654321');
      },
    );

    test(
      'loadPasscode keeps legacy prefs and retries migration when secure write fails',
      () async {
        SharedPreferences.setMockInitialValues({
          legacyKey: '314159',
          unrelatedKey: true,
        });
        final failingPlatform = _FakeSecureStoragePlatform(throwOnWrite: true);
        FlutterSecureStoragePlatform.instance = failingPlatform;

        final passcode = await SecureAccessManager.loadPasscode();

        final prefs = await SharedPreferences.getInstance();
        expect(passcode, '314159');
        expect(prefs.getString(legacyKey), '314159');
        expect(prefs.getBool(unrelatedKey), isTrue);
        expect(failingPlatform._values[legacyKey], isNull);

        final retryPlatform = _FakeSecureStoragePlatform();
        FlutterSecureStoragePlatform.instance = retryPlatform;

        expect(await SecureAccessManager.loadPasscode(), '314159');
        expect(prefs.getString(legacyKey), isNull);
        expect(retryPlatform._values[legacyKey], '314159');
      },
    );

    test(
      'clearPasscode still clears legacy prefs when secure delete throws',
      () async {
        SharedPreferences.setMockInitialValues({
          legacyKey: '111111',
          unrelatedKey: true,
        });
        await secureStorage.write(key: legacyKey, value: '222222');
        FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
          seed: {legacyKey: '222222'},
          throwOnDelete: true,
        );

        expect(await SecureAccessManager.clearPasscode(), isFalse);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
      },
    );

    test(
      'loadPasscode fails closed when secure read throws and no legacy prefs exist',
      () async {
        SharedPreferences.setMockInitialValues({unrelatedKey: true});
        FlutterSecureStoragePlatform.instance = _FakeSecureStoragePlatform(
          throwOnRead: true,
        );

        await expectLater(
          SecureAccessManager.loadPasscode(),
          throwsA(isA<PlatformException>()),
        );

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(legacyKey), isNull);
        expect(prefs.getBool(unrelatedKey), isTrue);
      },
    );
  });
}
