import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/predictive_back.dart' as prism;
import 'package:provider/provider.dart';

import '../core/platform.dart';
import '../data/settings.dart';

/// 与 Android `MainActivity` 协作，在 ColorOS / HyperOS / OriginOS 等可能
/// 不派发 `onBackStarted` / `onBackProgressed` 的国产 ROM 上启用可自动退让的
/// 左边缘 200dp 拇指区手势避让，使页内跟手返回（缩放 / 圆角 / 侧移）可用。
abstract final class PredictiveBackCompat {
  static const MethodChannel _channel = MethodChannel(
    'frosted/predictive_back',
  );
  static bool? _lastEnabled;
  static bool? _lastCanPop;
  static bool _reportedNative = false;

  static void sync({required bool enabled, required bool canPop}) {
    if (!frostedIsAndroid) return;
    if (_lastEnabled == enabled && _lastCanPop == canPop) return;
    _lastEnabled = enabled;
    _lastCanPop = canPop;
    unawaited(
      _channel
          .invokeMethod<void>('setState', {
            'enabled': enabled,
            'canPop': canPop,
          })
          .catchError((Object _) {}),
    );
  }

  /// 一旦收到系统下发的真实非零返回进度，立即通知原生侧撤销边缘避让。
  static void reportNativeProgress() {
    if (!frostedIsAndroid || _reportedNative) return;
    _reportedNative = true;
    unawaited(
      _channel
          .invokeMethod<void>('nativeProgressDetected')
          .catchError((Object _) {}),
    );
  }
}

/// 复用 `prism_ui` 统一 Android 14+ 预测性返回宿主，并自动绑定 TiebaFrosted 设置开关。
class PredictiveBackHost extends StatelessWidget {
  const PredictiveBackHost({super.key, required this.child, this.enabled});

  final Widget child;

  /// 为空时跟随设置里的「预测性返回手势」开关。
  final bool? enabled;

  @override
  Widget build(BuildContext context) {
    return prism.PredictiveBackHost(
      enabled: enabled,
      enabledResolver: (ctx) =>
          ctx.read<FrostedSettings?>()?.predictiveBack ?? true,
      onNativeBackProgress: PredictiveBackCompat.reportNativeProgress,
      child: child,
    );
  }
}
