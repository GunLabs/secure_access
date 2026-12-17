import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'passcode_localization.dart';

/// 本次读到应用密码的钥匙串来源。
///
/// [own] 是当前服务；[legacyShared] 是覆盖服务名之后仍留在默认服务里的旧项。
enum PasscodeSlot { own, legacyShared }

typedef UnlockRouteBuilder = Route<bool> Function(Widget page);

Route<bool> buildUnlockRoute({
  required Widget page,
  UnlockRouteBuilder? authRouteBuilder,
}) {
  final UnlockRouteBuilder build =
      authRouteBuilder ??
      (Widget built) => MaterialPageRoute<bool>(
        builder: (_) => built,
        fullscreenDialog: true,
      );
  return build(page);
}

class SecureAccessManager {
  const SecureAccessManager._();

  static const String _passcodeStorageKey = 'secure_access.passcode';
  static const String _ownSlotClaimedKey = 'secure_access.own_slot_claimed';
  static const String _ownSlotClaimedValue = 'true';
  static const String _biometricEnabledKey = 'secure_access.biometric_enabled';

  /// integration_test / 部分模拟器上 Keychain 写读可能永久挂起，必须超时回退。
  static const Duration _secureStorageTimeout = Duration(seconds: 3);
  static const AndroidOptions _androidOptions = AndroidOptions();

  /// 非空时新密码只写入该服务。不把旧项抄进当前服务；
  /// 只有本次确实从旧项读到密码时，清除才会删旧项。
  /// 成功写入后再记一条 own_slot_claimed。清除不删它。
  /// 自己的项为空且标记是 true 时，不再读旧共用项。
  static String? keychainServiceOverride;

  /// 最近一次读到或成功写入的密码来源。读取开始时清空。
  /// 当前服务写入成功后改为 [PasscodeSlot.own]；写入失败不改，避免保存新密码后的清除误删旧共用项。
  static PasscodeSlot? lastLoadedPasscodeSlot;

  static FlutterSecureStorage _storageFor(String? service) {
    final accountName = service ?? AppleOptions.defaultAccountName;
    return FlutterSecureStorage(
      aOptions: _androidOptions,
      iOptions: IOSOptions(
        accountName: accountName,
        accessibility: KeychainAccessibility.first_unlock,
      ),
      mOptions: MacOsOptions(
        accountName: accountName,
        accessibility: KeychainAccessibility.first_unlock,
        usesDataProtectionKeychain: false,
      ),
    );
  }

  static FlutterSecureStorage get _secureStorage =>
      _storageFor(keychainServiceOverride);

  static final FlutterSecureStorage _legacyStorage = _storageFor(null);

  static Future<String?> loadPasscode({bool failOnReadError = false}) async {
    lastLoadedPasscodeSlot = null;
    final prefs = await SharedPreferences.getInstance();
    Exception? secureReadError;
    StackTrace? secureReadStackTrace;

    void recordReadError(Exception error, StackTrace stackTrace) {
      if (secureReadError != null) return;
      secureReadError = error;
      secureReadStackTrace = stackTrace;
    }

    final ownRead = await _readPasscode(
      _secureStorage,
      failOnReadError: failOnReadError,
      onError: recordReadError,
    );
    final securePasscode = ownRead.value;
    if (securePasscode != null && securePasscode.isNotEmpty) {
      if (prefs.containsKey(_passcodeStorageKey)) {
        await prefs.remove(_passcodeStorageKey);
      }
      lastLoadedPasscodeSlot = PasscodeSlot.own;
      await _repairOwnSlotClaim();
      return securePasscode;
    }

    // 只有当前服务确实读到空值才看旧项。读失败不能当成没有密码，也不再读一次。
    // 未覆盖时当前服务就是默认服务，同样不能再读一次。
    // 自己的槽记过标记时，空值不再读旧共用项。那一项可能是别的应用的密码。
    if (keychainServiceOverride != null &&
        !ownRead.failed &&
        !await _ownSlotIsClaimed()) {
      final legacyRead = await _readPasscode(
        _legacyStorage,
        failOnReadError: failOnReadError,
        onError: recordReadError,
      );
      final legacySecure = legacyRead.value;
      if (legacySecure != null && legacySecure.isNotEmpty) {
        if (prefs.containsKey(_passcodeStorageKey)) {
          await prefs.remove(_passcodeStorageKey);
        }
        // 旧项只记来源，不抄进当前服务。
        lastLoadedPasscodeSlot = PasscodeSlot.legacyShared;
        return legacySecure;
      }
    }

    final legacyPasscode = prefs.getString(_passcodeStorageKey);
    if (legacyPasscode == null || legacyPasscode.isEmpty) {
      final readError = secureReadError;
      final readStackTrace = secureReadStackTrace;
      if (readError != null && readStackTrace != null) {
        Error.throwWithStackTrace(readError, readStackTrace);
      }
      return legacyPasscode;
    }

    var wroteOwnPasscode = false;
    try {
      await _secureStorage
          .write(key: _passcodeStorageKey, value: legacyPasscode)
          .timeout(_secureStorageTimeout);
      await prefs.remove(_passcodeStorageKey);
      lastLoadedPasscodeSlot = PasscodeSlot.own;
      wroteOwnPasscode = true;
    } on TimeoutException {
      // Keychain 超时：保留 legacy prefs，避免启动死锁。
    } on PlatformException {
      // 迁移失败时保留旧值，避免现有用户被锁在外面。
    }
    if (wroteOwnPasscode) {
      await _writeOwnSlotClaim();
    }
    return legacyPasscode;
  }

  static Future<({String? value, bool failed})> _readPasscode(
    FlutterSecureStorage storage, {
    required bool failOnReadError,
    required void Function(Exception error, StackTrace stackTrace) onError,
  }) async {
    try {
      return (
        value: await storage
            .read(key: _passcodeStorageKey)
            .timeout(_secureStorageTimeout),
        failed: false,
      );
    } on TimeoutException catch (error, stackTrace) {
      if (failOnReadError) {
        onError(error, stackTrace);
      }
      return (value: null, failed: true);
    } on Exception catch (error, stackTrace) {
      onError(error, stackTrace);
      return (value: null, failed: true);
    }
  }

  static Future<bool> clearPasscode() async {
    final prefs = await SharedPreferences.getInstance();
    final deleteLegacy =
        lastLoadedPasscodeSlot == PasscodeSlot.legacyShared &&
        keychainServiceOverride != null;
    var deleted = true;
    try {
      if (!await _deletePasscode(_secureStorage)) {
        deleted = false;
      }
      if (deleteLegacy && !await _deletePasscode(_legacyStorage)) {
        deleted = false;
      }
    } finally {
      lastLoadedPasscodeSlot = null;
      await prefs.remove(_passcodeStorageKey);
    }
    return deleted;
  }

  /// 删除失败返回 false，不向外抛。prefs 仍由 [clearPasscode] 清掉。
  static Future<bool> _deletePasscode(FlutterSecureStorage storage) async {
    try {
      await storage
          .delete(key: _passcodeStorageKey)
          .timeout(_secureStorageTimeout);
      return true;
    } on TimeoutException {
      // Keychain 超时不算删掉，避免调用方把密码还在当成已清除。
      return false;
    } on PlatformException {
      // macOS / 模拟器 Keychain 权限异常（如 -25244）不算删掉，但仍清 prefs。
      return false;
    }
  }

  static Future<bool> isPasscodeSet({bool failOnReadError = false}) async {
    final code = await loadPasscode(failOnReadError: failOnReadError);
    return code != null && code.isNotEmpty;
  }

  static Future<bool> authenticateWithBiometrics({
    required String reason,
    bool throwOnError = false,
  }) async {
    final LocalAuthentication auth = LocalAuthentication();
    try {
      final bool isSupported = await auth.isDeviceSupported();
      final bool canCheck = await auth.canCheckBiometrics;
      if (!isSupported || !canCheck) {
        if (throwOnError) {
          throw PlatformException(
            code: 'NotSupported',
            message: 'Biometrics not supported or not available',
          );
        }
        return false;
      }
      return await auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      if (throwOnError) rethrow;
      return false;
    }
  }

  static Future<bool> configureBiometricEnrollment(
    BuildContext context, {
    required String reason,
    bool throwOnError = false,
  }) async {
    final bool success = await authenticateWithBiometrics(
      reason: reason,
      throwOnError: throwOnError,
    );
    if (success) {
      await _setBiometricEnabled(true);
    }
    if (!context.mounted) {
      return success;
    }
    return success;
  }

  static Future<void> _savePasscode(String passcode) async {
    try {
      await _secureStorage
          .write(key: _passcodeStorageKey, value: passcode)
          .timeout(_secureStorageTimeout);
      lastLoadedPasscodeSlot = PasscodeSlot.own;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_passcodeStorageKey)) {
        await prefs.remove(_passcodeStorageKey);
      }
    } on TimeoutException {
      // integration_test / 模拟器 Keychain 挂起时回退 legacy prefs，保证可启动。
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_passcodeStorageKey, passcode);
      return;
    } on PlatformException {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_passcodeStorageKey, passcode);
      return;
    }
    await _writeOwnSlotClaim();
  }

  /// 自己的服务里已有密码、但标记还不是 true 时补写。
  /// 标记读写失败不能把这次已经读到的密码变成失败。
  static Future<void> _repairOwnSlotClaim() async {
    if (keychainServiceOverride == null) return;
    if (await _ownSlotIsClaimed()) return;
    await _writeOwnSlotClaim();
  }

  static Future<bool> _ownSlotIsClaimed() async {
    if (keychainServiceOverride == null) return false;
    try {
      final value = await _secureStorage
          .read(key: _ownSlotClaimedKey)
          .timeout(_secureStorageTimeout);
      return value == _ownSlotClaimedValue;
    } on TimeoutException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> _writeOwnSlotClaim() async {
    if (keychainServiceOverride == null) return;
    try {
      await _secureStorage
          .write(key: _ownSlotClaimedKey, value: _ownSlotClaimedValue)
          .timeout(_secureStorageTimeout);
    } on TimeoutException {
      // 标记写失败不改密码结果，也不能落到偏好设置回退。下次读到自己的非空密码再补。
    } on PlatformException {
      // 同上。
    }
  }

  static Future<void> savePasscodeInternal(String passcode) =>
      _savePasscode(passcode);

  static Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricEnabledKey) ?? false;
  }

  static Future<void> clearBiometricEnrollment() async {
    await _setBiometricEnabled(false);
  }

  static Future<void> _setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricEnabledKey, enabled);
  }

  static Future<bool> isProtectionConfigured() async {
    final passcode = await isPasscodeSet();
    final biometric = await isBiometricEnabled();
    return passcode || biometric;
  }

  static Future<bool> requestUnlockWithOptions(
    BuildContext context, {
    bool allowFallbackToPasscode = true,
    String? biometricReason,
    String? passcodePromptTitle,
    String? passcodePromptSubtitle,
    required PasscodeLocalization localization,
    bool passcodeOnly = false,
    bool failOnReadError = false,
    required Widget Function(
      BuildContext context,
      bool Function(String) validator,
      PasscodeLocalization localization,
      String? title,
      String? subtitle,
      int passcodeLength,
    )
    customAuthPageBuilder,
    UnlockRouteBuilder? authRouteBuilder,
  }) async {
    final PasscodeLocalization texts = localization;
    final resolvedBiometricReason =
        biometricReason ?? 'Authenticate with Face ID or fingerprint';
    final resolvedPasscodeTitle = passcodePromptTitle ?? texts.authTitle;
    final resolvedPasscodeSubtitle =
        passcodePromptSubtitle ?? texts.authSubtitle;
    final bool passcodeSet = await isPasscodeSet(
      failOnReadError: failOnReadError,
    );
    final bool biometricEnabled = await isBiometricEnabled();
    if (!passcodeSet && !biometricEnabled) {
      return true;
    }

    if (passcodeOnly && !passcodeSet) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(texts.notConfiguredMessage)));
      }
      return false;
    }

    final bool canUseBiometric = !passcodeOnly && biometricEnabled;
    if (canUseBiometric) {
      final bool biometricSuccess = await authenticateWithBiometrics(
        reason: resolvedBiometricReason,
      );
      if (biometricSuccess) {
        return true;
      }
    }

    final bool passcodeAllowed =
        passcodeSet && (passcodeOnly || allowFallbackToPasscode);
    if (!passcodeAllowed) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(texts.verificationFailedMessage)),
        );
      }
      return false;
    }

    final String? storedPasscode = await loadPasscode(
      failOnReadError: failOnReadError,
    );
    if (storedPasscode == null || storedPasscode.isEmpty) {
      return false;
    }

    if (!context.mounted) {
      return false;
    }

    // Validator function to be used by the app-provided auth page
    bool validator(String candidate) => candidate == storedPasscode;

    return await Navigator.of(context).push<bool>(
          buildUnlockRoute(
            page: customAuthPageBuilder(
              context,
              validator,
              texts,
              resolvedPasscodeTitle,
              resolvedPasscodeSubtitle,
              storedPasscode.length,
            ),
            authRouteBuilder: authRouteBuilder,
          ),
        ) ??
        false;
  }
}
