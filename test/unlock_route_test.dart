import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_access/secure_access.dart';

void main() {
  test('不传路由参数时仍是全屏对话框', () {
    final Route<bool> route = buildUnlockRoute(page: const SizedBox.shrink());

    expect(route, isA<MaterialPageRoute<bool>>());
    expect((route as PageRoute<bool>).fullscreenDialog, isTrue);
  });

  test('传入路由参数时使用调用方给的路由', () {
    final Route<bool> provided = MaterialPageRoute<bool>(
      builder: (_) => const Text('caller'),
    );

    final Route<bool> route = buildUnlockRoute(
      page: const SizedBox.shrink(),
      authRouteBuilder: (_) => provided,
    );

    expect(identical(route, provided), isTrue);
  });
}
