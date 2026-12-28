import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 已经发出去过的最高构建号。
///
/// 1.4.2 的 arm64 包当年是从一个把 `version:` 临时写成 `1.4.2+2025` 的工作区
/// 打出来的（同版本的 all.apk 是 25）。Google Play 与 Android 的安装器只认这个
/// 整数：新包的 code 比已安装的小，就当成**降级安装**直接拒掉，用户既装不上
/// 新版本，也没法覆盖升级。
///
/// 所以这里钉一条下限：pubspec 里的构建号永远不许再回到已发布的号以下。
///
/// 发版后记得把本版的构建号写进来（见 `docs/版本号与发布规则.md`）。
///
/// 1.5.1 重发包用掉的是 2037（`1.5.1+2037`），1.6.0 用 2038，2.0.0 用 2040，
/// 2.0.1 用 2042（2041 是 2.0.0 的预测性返回测试包，没有公开发布），
/// 2.0.2 用 2043，2.0.3 用 2044，2.0.4 用 2045。
const int highestShippedBuildNumber = 2044;

RegExp _versionLine = RegExp(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$',
    multiLine: true);

({int major, int minor, int patch, int build})? parsePubspecVersion(
  String yaml,
) {
  final match = _versionLine.firstMatch(yaml);
  if (match == null) return null;
  return (
    major: int.parse(match.group(1)!),
    minor: int.parse(match.group(2)!),
    patch: int.parse(match.group(3)!),
    build: int.parse(match.group(4)!),
  );
}

void main() {
  test('解析 pubspec 的 version 行', () {
    final parsed = parsePubspecVersion('name: app\nversion: 1.4.5+2026\n');
    expect(parsed, isNotNull);
    expect(parsed!.major, 1);
    expect(parsed.minor, 4);
    expect(parsed.patch, 5);
    expect(parsed.build, 2026);
    expect(parsePubspecVersion('name: app\n'), isNull);
  });

  test('构建号必须高于已发布过的最大值，否则老用户会被判成降级安装', () {
    final version = parsePubspecVersion(File('pubspec.yaml').readAsStringSync());
    expect(version, isNotNull, reason: 'pubspec.yaml 里找不到 version 行');
    expect(
      version!.build,
      greaterThan(highestShippedBuildNumber),
      reason: '构建号不能低于已经发出去的 2025（1.4.2 的 arm64 包），'
          '否则那批用户会收到「应用未安装：无法降级」',
    );
  });
}
