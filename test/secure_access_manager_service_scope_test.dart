import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_access/secure_access.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// flutter test 会把目标平台固定成 Android，Apple 的 accountName 不会进入 options。
const TargetPlatform _appleTestPlatform = TargetPlatform.iOS;

class _FakeSecureStoragePlatform extends FlutterSecureStoragePlatform {
  final Map<String, String> _values = <String, String>{};

  /// 非空时，该 accountName 的读取直接失败，用来挡住回落到旧服务。
  String? throwOnReadAccount;

  void seed(String scopedKey, String value) {
    _values[scopedKey] = value;
  }

  String? valueAt(String scopedKey) => _values[scopedKey];

  String _scoped(String key, Map<String, String> options) =>
      '${options['accountName']}|$key';

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async => _values.containsKey(_scoped(key, options));

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    _values.remove(_scoped(key, options));
  }

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    final prefix = '${options['accountName']}|';
    _values.removeWhere((key, _) => key.startsWith(prefix));
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    if (options['accountName'] == throwOnReadAccount) {
      throw PlatformException(code: 'read_failed');
    }
    return _values[_scoped(key, options)];
  }

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async {
    final prefix = '${options['accountName']}|';
    return <String, String>{
      for (final entry in _values.entries)
        if (entry.key.startsWith(prefix))
          entry.key.substring(prefix.length): entry.value,
    };
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    _values[_scoped(key, options)] = value;
  }
}

void main() {
  late _FakeSecureStoragePlatform fake;

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    debugDefaultTargetPlatformOverride = _appleTestPlatform;
    fake = _FakeSecureStoragePlatform();
    FlutterSecureStoragePlatform.instance = fake;
    SharedPreferences.setMockInitialValues({});
    SecureAccessManager.keychainServiceOverride = null;
    SecureAccessManager.lastLoadedPasscodeSlot = null;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    SecureAccessManager.keychainServiceOverride = null;
    SecureAccessManager.lastLoadedPasscodeSlot = null;
  });

  test('未覆盖服务名时写入默认服务', () async {
    await SecureAccessManager.savePasscodeInternal('2468');
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '2468',
    );
  });

  test('覆盖后新密码只写自己的服务', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    await SecureAccessManager.savePasscodeInternal('2468');
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), '2468');
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '1111',
    );
  });

  test('自己的项优先，清除时不删旧项', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed('cn.gunlabs.gmemor|secure_access.passcode', '2468');
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    expect(await SecureAccessManager.loadPasscode(), '2468');
    expect(SecureAccessManager.lastLoadedPasscodeSlot, PasscodeSlot.own);
    await SecureAccessManager.clearPasscode();
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), isNull);
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '1111',
    );
  });

  test('只有旧项时，清除才删旧项', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    expect(await SecureAccessManager.loadPasscode(), '1111');
    expect(
      SecureAccessManager.lastLoadedPasscodeSlot,
      PasscodeSlot.legacyShared,
    );
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), isNull);
    await SecureAccessManager.clearPasscode();
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      isNull,
    );
  });

  test('保存新密码后清除不删旧项', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    expect(await SecureAccessManager.loadPasscode(), '1111');
    expect(
      SecureAccessManager.lastLoadedPasscodeSlot,
      PasscodeSlot.legacyShared,
    );
    await SecureAccessManager.savePasscodeInternal('2468');
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), '2468');
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '1111',
    );
    expect(SecureAccessManager.lastLoadedPasscodeSlot, PasscodeSlot.own);
    await SecureAccessManager.clearPasscode();
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), isNull);
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '1111',
    );
  });

  test('用过自己的密码槽后清除不再读旧密码', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed(
      'flutter_secure_storage_service|secure_access.passcode',
      'old-shared',
    );
    await SecureAccessManager.savePasscodeInternal('new-own');
    await SecureAccessManager.clearPasscode();
    expect(await SecureAccessManager.loadPasscode(), isNull);
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      'old-shared',
    );
    expect(
      fake.valueAt('cn.gunlabs.gmemor|secure_access.own_slot_claimed'),
      'true',
    );
  });

  test('读到旧项时清掉偏好设置里的密码', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    SharedPreferences.setMockInitialValues(<String, Object>{
      'secure_access.passcode': '9999',
    });
    expect(await SecureAccessManager.loadPasscode(), '1111');
    expect(
      SecureAccessManager.lastLoadedPasscodeSlot,
      PasscodeSlot.legacyShared,
    );
    expect(fake.valueAt('cn.gunlabs.gmemor|secure_access.passcode'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('secure_access.passcode'), isNull);
  });

  test('当前服务读取失败时不读旧项', () async {
    SecureAccessManager.keychainServiceOverride = 'cn.gunlabs.gmemor';
    fake.throwOnReadAccount = 'cn.gunlabs.gmemor';
    fake.seed('flutter_secure_storage_service|secure_access.passcode', '1111');
    await expectLater(
      SecureAccessManager.loadPasscode(),
      throwsA(isA<PlatformException>()),
    );
    expect(SecureAccessManager.lastLoadedPasscodeSlot, isNull);
    expect(
      fake.valueAt('flutter_secure_storage_service|secure_access.passcode'),
      '1111',
    );
  });
}
