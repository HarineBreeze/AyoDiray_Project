import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ayodiray/models/user_profile.dart';
import 'package:ayodiray/screens/asset_screen.dart';
import 'package:ayodiray/screens/asset_trend_screen.dart';
import 'package:ayodiray/services/asset_storage.dart';

/// v5.0.25：资产趋势纳入资产全景的加密访问范围。
///
/// 资产页开启「加密访问」后，未输入密码（未解锁）时点击设置抽屉里的
/// 「资产趋势」，必须先弹出密码验证；取消 / 密码错误都不得进入趋势页。
void main() {
  setUp(() {
    AssetStorage.hasPinOverride = () async => true;
    AssetStorage.verifyPinOverride = (pin) async => pin == '1234';
    AssetStorage.questionOverride = () async => '你的生日是哪天？';
  });
  tearDown(() {
    AssetStorage.hasPinOverride = null;
    AssetStorage.verifyPinOverride = null;
    AssetStorage.questionOverride = null;
  });

  Future<UserProfile> vipProfile() async =>
      UserProfile(badge: UserProfile.badgeVipForever);

  /// 进入页面时若已加密会先弹初始解锁弹窗（模态），先取消回到锁态主页
  Future<void> dismissInitialUnlockDialog(WidgetTester tester) async {
    if (find.text('输入资产密码').evaluate().isNotEmpty) {
      await tester.tap(find.text('取消'));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// 打开资产页设置抽屉并点击「资产趋势」
  Future<void> openTrendEntry(WidgetTester tester) async {
    await tester.tap(find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == '设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('资产趋势'));
    await tester.pump();
  }

  group('v5.0.25 资产趋势加密门槛', () {
    testWidgets('未解锁时点资产趋势 → 弹密码验证弹窗', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AssetScreen(loadProfileOverride: vipProfile),
        ),
      ));
      await tester.pumpAndSettle();
      // 加密未解锁：进入页面先弹解锁弹窗，取消后主页呈锁态
      await dismissInitialUnlockDialog(tester);
      expect(find.text('资产全景已加密'), findsOneWidget);

      await openTrendEntry(tester);
      // 应弹出密码弹窗而非直接进入趋势页
      expect(find.text('输入资产密码'), findsOneWidget,
          reason: '未解锁时必须先弹密码验证');
      expect(find.byType(AssetTrendScreen), findsNothing);
    });

    testWidgets('取消密码验证 → 不进入趋势页并提示先解锁', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AssetScreen(loadProfileOverride: vipProfile),
        ),
      ));
      await tester.pumpAndSettle();
      await dismissInitialUnlockDialog(tester);
      await openTrendEntry(tester);
      expect(find.text('输入资产密码'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('请先解锁资产全景'), findsOneWidget,
          reason: '取消后应有「请先解锁」提示');
      expect(find.byType(AssetTrendScreen), findsNothing);
      expect(find.text('资产全景已加密'), findsOneWidget,
          reason: '主页应保持锁态');
      // 让 Toast 的自动收回定时器走完，避免测试结束时 Timer 挂起
      await tester.pump(const Duration(milliseconds: 1700));
    });

    testWidgets('密码错误 → 校验失败不进入趋势页', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AssetScreen(loadProfileOverride: vipProfile),
        ),
      ));
      await tester.pumpAndSettle();
      await dismissInitialUnlockDialog(tester);
      await openTrendEntry(tester);

      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('确认'));
      await tester.pump(const Duration(milliseconds: 300));
      // 错误文案在输入框 errorText 与下方错误行各出现一次
      expect(find.text('密码不正确'), findsWidgets);
      expect(find.byType(AssetTrendScreen), findsNothing);
    });

    testWidgets('密码正确 → 解锁并进入趋势页；返回后本会话不再二次验证',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AssetScreen(loadProfileOverride: vipProfile),
        ),
      ));
      await tester.pumpAndSettle();
      await dismissInitialUnlockDialog(tester);
      await openTrendEntry(tester);

      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.byType(AssetTrendScreen), findsOneWidget,
          reason: '验证通过后应进入资产趋势页');

      // 返回资产页（本会话已解锁），再次点资产趋势 → 不再弹密码直接进入
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.text('资产全景已加密'), findsNothing, reason: '解锁后主页应退出锁态');

      await openTrendEntry(tester);
      await tester.pumpAndSettle();
      expect(find.text('输入资产密码'), findsNothing,
          reason: '本会话已解锁，不应再次要求输密码');
      expect(find.byType(AssetTrendScreen), findsOneWidget);
    });
  });

  group('v5.0.25 源码断言', () {
    test('门槛在 VIP 校验之前执行', () {
      final root = Directory.current.path;
      final src =
          File('$root/lib/screens/asset_screen.dart').readAsStringSync();
      final gate = src.indexOf('if (_hasPin && !_unlocked)');
      final vipCheck = src.indexOf('bool vip = _isVip;');
      expect(gate, greaterThan(-1), reason: '资产趋势入口应有加密门槛');
      expect(vipCheck, greaterThan(gate), reason: '加密门槛应在 VIP 校验之前');
      expect(src, contains('await _askUnlock();'));
      expect(src, contains("'请先解锁资产全景'"));
      expect(src, contains('await _load();'));
    });

    test('AssetStorage 密码方法有测试注入点', () {
      final root = Directory.current.path;
      final src =
          File('$root/lib/services/asset_storage.dart').readAsStringSync();
      expect(src, contains('static Future<bool> Function()? hasPinOverride;'));
      expect(src,
          contains('static Future<bool> Function(String pin)? verifyPinOverride;'));
      expect(src, contains('static Future<String> Function()? questionOverride;'));
    });
  });
}
