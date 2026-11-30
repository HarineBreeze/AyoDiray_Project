/// App 版本信息（单一来源）。
///
/// 发版时同时更新：
/// - 这里 [displayVersion]（设置页底部展示，形如 `V4.4.9`）
/// - `pubspec.yaml` 的 `version:`（构建号）
/// 两者保持一致，避免设置页显示的版本与安装包不符。
class AppVersion {
  AppVersion._();

  /// 展示用版本号（设置页底部灰色小字）
  static const String displayVersion = 'V5.0.26';
}
