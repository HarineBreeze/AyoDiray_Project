import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ayodiray/models/asset_history.dart';
import 'package:ayodiray/screens/asset_trend_screen.dart';
import 'package:ayodiray/services/asset_history_storage.dart';
import 'package:ayodiray/widgets/asset_trend_chart.dart';

AssetHistoryEntry _entry({
  required String id,
  required DateTime time,
  required double assets,
  double debt = 0,
}) =>
    AssetHistoryEntry(
      id: id,
      time: time,
      changes: [AssetChange(name: '微信', type: '银行储蓄', amount: assets)],
      totalAssets: assets,
      totalDebt: -debt,
      netWorth: assets - debt,
    );

/// 从图表 CustomPaint 里取出 painter 持有的点（验证窗口截取与等间距口径）。
List<TrendPoint> _painterPoints(WidgetTester tester) {
  final paints =
      tester.widgetList<CustomPaint>(find.byType(CustomPaint)).toList();
  for (final p in paints) {
    final painter = p.painter;
    if (painter != null &&
        painter.runtimeType.toString().contains('_TrendPainter')) {
      return ((painter as dynamic).points as List<TrendPoint>).toList();
    }
  }
  throw StateError('未找到趋势图 painter');
}

void main() {
  setUp(() => AssetHistoryStorage.resetForTest());
  tearDown(() => AssetHistoryStorage.resetForTest());

  group('v5.0.26 趋势图只显示最新 7 次调整', () {
    testWidgets('超过 7 个日快照时，图表只保留最新 7 个点', (tester) async {
      final now = DateTime.now();
      final entries = <AssetHistoryEntry>[];
      for (var i = 0; i < 10; i++) {
        final day = now.subtract(Duration(days: 9 - i)); // 升序 10 天
        entries.add(_entry(id: 'e$i', time: day, assets: 1000.0 + i * 100));
      }
      AssetHistoryStorage.loadOverride = entries;
      await tester.pumpWidget(MaterialApp(
        home: AssetTrendScreen(
          loadHistoryOverride: () async => AssetHistoryStorage.loadOverride!,
          loadAssetsOverride: () async => [],
        ),
      ));
      await tester.pumpAndSettle();

      final pts = _painterPoints(tester);
      expect(pts.length, 7, reason: '图表应只显示最新 7 次调整');
      // 最新 7 个 = 索引 3..9，起点为 now-6 天
      expect(pts.first.time.day, now.subtract(const Duration(days: 6)).day,
          reason: '窗口起点应为倒数第 7 天');
      expect(pts.last.time.day, now.day, reason: '窗口终点应为最新一天');
    });

    testWidgets('不足 7 个时全部显示', (tester) async {
      final now = DateTime.now();
      AssetHistoryStorage.loadOverride = [
        _entry(id: 'a', time: now.subtract(const Duration(days: 2)), assets: 100),
        _entry(id: 'b', time: now, assets: 300),
      ];
      await tester.pumpWidget(MaterialApp(
        home: AssetTrendScreen(
          loadHistoryOverride: () async => AssetHistoryStorage.loadOverride!,
          loadAssetsOverride: () async => [],
        ),
      ));
      await tester.pumpAndSettle();
      expect(_painterPoints(tester).length, 2);
    });

    testWidgets('时间筛选（近3月）下取该时段内最新 7 次', (tester) async {
      final now = DateTime.now();
      final entries = <AssetHistoryEntry>[
        // 400 天前的旧记录：近3月应先被过滤掉
        _entry(id: 'old', time: now.subtract(const Duration(days: 400)), assets: 50),
      ];
      for (var i = 0; i < 10; i++) {
        final day = now.subtract(Duration(days: 9 - i)); // 全部在近 90 天内
        entries.add(_entry(id: 'e$i', time: day, assets: 1000.0 + i * 100));
      }
      AssetHistoryStorage.loadOverride = entries;
      await tester.pumpWidget(MaterialApp(
        home: AssetTrendScreen(
          loadHistoryOverride: () async => AssetHistoryStorage.loadOverride!,
          loadAssetsOverride: () async => [],
        ),
      ));
      await tester.pumpAndSettle();
      // 默认近1年：旧记录在 1 年内，窗口为旧记录之外的最新 7 个
      expect(_painterPoints(tester).length, 7);

      // 切到近3月：旧记录被过滤，仍是最新 7 个
      await tester.tap(find.text('近3月'));
      await tester.pumpAndSettle();
      final pts = _painterPoints(tester);
      expect(pts.length, 7);
      expect(pts.first.time.day, now.subtract(const Duration(days: 6)).day);
    });
  });

  group('v5.0.26 等间距打点与点击详情', () {
    test('源码：painter 与点击定位均按索引等分（不再按真实时间拉开）', () {
      final root = Directory.current.path;
      final src =
          File('$root/lib/widgets/asset_trend_chart.dart').readAsStringSync();
      expect(src, contains('double xOf(int i) => n <= 1 ? right : left + i / (n - 1) * plotW'),
          reason: 'painter 应按索引等分 x 坐标');
      expect(src, contains('final x = n <= 1 ? right : left + i / (n - 1) * plotW;'),
          reason: '_nearestIndex 应与 painter 同口径等分');
      expect(src, isNot(contains('t.difference(first).inMilliseconds / span')),
          reason: '不应再按时间比例定位');
    });

    test('源码：中间日子也打点（每个点画三色圆点，最新点稍大）', () {
      final root = Directory.current.path;
      final src =
          File('$root/lib/widgets/asset_trend_chart.dart').readAsStringSync();
      expect(src, contains('for (var i = 0; i < points.length; i++)'),
          reason: '应循环全部打点日画圆点');
      expect(src, contains('i == points.length - 1 ? 4.5 : 3.0'),
          reason: '最新节点 4.5，中间节点 3.0');
    });

    test('源码：图表只保留最新 7 个点', () {
      final root = Directory.current.path;
      final src =
          File('$root/lib/widgets/asset_trend_chart.dart').readAsStringSync();
      expect(src, contains('inRange.length <= 7'));
      expect(src, contains('inRange.sublist(inRange.length - 7)'));
    });

    testWidgets('点击中间的点仍可查看该日详细数据', (tester) async {
      final now = DateTime.now();
      AssetHistoryStorage.loadOverride = [
        _entry(id: 'a', time: now.subtract(const Duration(days: 2)), assets: 111),
        _entry(id: 'b', time: now.subtract(const Duration(days: 1)), assets: 222),
        _entry(id: 'c', time: now, assets: 333),
      ];
      await tester.pumpWidget(MaterialApp(
        home: AssetTrendScreen(
          loadHistoryOverride: () async => AssetHistoryStorage.loadOverride!,
          loadAssetsOverride: () async => [],
        ),
      ));
      await tester.pumpAndSettle();

      // 三个点等间距：left=46，绘图宽约 800-32(页边)-24(卡内边)-60(pad) ≈ 684，
      // 中间点在绘图区中点附近；直接点图表横向中点即落在中间点。
      final chartCenter = tester.getCenter(find.byKey(const Key('asset_trend_chart_tap')));
      await tester.tapAt(Offset(chartCenter.dx, chartCenter.dy));
      await tester.pumpAndSettle();

      // tooltip 显示中间日的三行数据（净资产 222）
      expect(find.text('222'), findsWidgets,
          reason: '点击中间点应弹出该日详细数据');
      // 再次点击同一点取消选中（tooltip 的短日期随之消失；下方更新记录仍保留 222）
      await tester.tapAt(Offset(chartCenter.dx, chartCenter.dy));
      await tester.pumpAndSettle();
      expect(find.text('11-29'), findsNothing,
          reason: 'tooltip 应随再次点击关闭');
    });
  });
}
