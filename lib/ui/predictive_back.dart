import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/predictive_back.dart' as prism;
import 'package:provider/provider.dart';

import '../core/platform.dart';
import '../data/settings.dart';

/// 与 Android `MainActivity` 协作，在 ColorOS / HyperOS / OriginOS 等可能
/// 不派发 `onBackStarted` / `onBackProgressed` 的国产 ROM 上保留一个可退让的
/// 左边缘拇指区手势避让：系统能给进度时由系统驱动，给不出时由应用内跟手接管。
///
/// 判据是**每次手势的真实结果**，不是一次成功后的永久标记：
/// - 连续 [nativeConfidence] 次拿到有效原生进度，才向原生撤销排除区；
/// - 连续 [fallbackConfidence] 次出现「只有提交没有进度」或「进度恒为 0」，
///   立即重新武装排除区，并把原生事件判为不可用、全部交给应用内跟手；
/// - 档位只在进程内自校准，不做永久落盘：ROM 更新或系统重置后自动回到保守档。
abstract final class PredictiveBackCompat {
  static const MethodChannel _channel = MethodChannel(
    'frosted/predictive_back',
  );

  /// 有效原生手势连续成功多少次后撤销排除区。
  static const int nativeConfidence = 2;

  /// 失败多少次后判定原生不可用、完全切到应用内跟手。
  static const int fallbackConfidence = 2;

  static int _nativeRun = 0;
  static int _failRun = 0;
  static bool _armed = true;
  static bool _nativeUsable = false;

  /// Mirrors [fallbackArmed] for widgets that must follow it, chiefly the
  /// in-app edge detector: while the host excuses an edge it has to be armed,
  /// or the edge becomes a strip no one handles.
  static final ValueNotifier<bool> armedListenable = ValueNotifier<bool>(true);
  static bool _domestic = true;
  static bool _reportedNative = false;
  static bool _enabled = true;
  static bool _canPop = false;

  /// 本机是否按国产 ROM 的保守策略处理（原生回传前默认保守）。
  static bool get domestic => _domestic;

  /// 原生进度是否已经拿到过有效样本。
  static bool get nativeDetected => _reportedNative;

  /// 当前是否仍武装着应用内兜底。
  static bool get fallbackArmed => _armed;

  /// 原生进度此时是否可信（可直接驱动跟手，不需要应用内模拟）。
  static bool get nativeUsable => _nativeUsable;

  /// 启动时向原生取 ROM 类型；真机把上次的档位一并回传。
  ///
  /// 返回值表示原生档是否已经可用，[installPredictiveBackProbes] 之前不生效。
  static Future<bool> probe() async {
    if (!frostedIsAndroid) return false;
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('probe');
      if (raw == null) {
        return false;
      }
      _domestic = raw['domestic'] as bool? ?? true;
      final savedUsable = raw['nativeUsable'] as bool? ?? false;
      // 只有上次确实可用、且这次仍能拿到进度才保留原生档；否则保守起步。
      _nativeUsable = savedUsable;
      _armed = !savedUsable;
      armedListenable.value = _armed;
      return _nativeUsable;
    } catch (_) {
      return false;
    }
  }

  /// 把开关与「能否返回」同步给原生，由原生维护排除区。
  static void sync({required bool enabled, required bool canPop}) {
    if (!frostedIsAndroid) return;
    _enabled = enabled;
    _canPop = canPop;
    unawaited(_pushState());
  }

  /// 每次手势结束后由协调器回调，用来校准 ROM 档位。
  static void onProbe(prism.PredictiveBackProbe probe) {
    if (!frostedIsAndroid) return;
    final verdict = probe.verdict;
    if (verdict == 'IGNORED') return;

    if (verdict == 'NATIVE_OK') {
      _nativeRun++;
      _failRun = 0;
      if (!_reportedNative) {
        _reportedNative = true;
        unawaited(_invoke('nativeProgressDetected'));
      }
      if (_nativeRun >= nativeConfidence && !_nativeUsable) {
        _nativeUsable = true;
        _armed = false;
        armedListenable.value = _armed;
      }
    } else {
      // COMMIT_ONLY / PROGRESS_STUCK_ZERO：系统有手势但没有可用进度。
      _failRun++;
      _nativeRun = 0;
      if (_failRun >= fallbackConfidence || _nativeUsable) {
        _nativeUsable = false;
        _armed = true;
        armedListenable.value = _armed;
      }
    }
    unawaited(_pushState());
  }

  /// 兼容旧调用：收到真实非零进度时通知原生撤销排除区。
  static void reportNativeProgress() {
    if (!frostedIsAndroid || _reportedNative) return;
    _reportedNative = true;
    unawaited(_invoke('nativeProgressDetected'));
  }

  static Future<void> _pushState() async {
    try {
      await _channel.invokeMethod<void>('setState', {
        'enabled': _enabled,
        'canPop': _canPop,
        'armed': _armed,
        'nativeUsable': _nativeUsable,
      });
    } catch (_) {}
  }

  static Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {}
  }
}

/// 把协调器的手势结果接到 ROM 校准；幂等，重复调用只装一次。
void installPredictiveBackProbes() {
  if (!frostedIsAndroid) return;
  prism.PredictiveBack.onProbe = PredictiveBackCompat.onProbe;
  prism.PredictiveBack.onNativeProgress =
      PredictiveBackCompat.reportNativeProgress;
}

/// 复用 `prism_ui` 统一预测性返回宿主，并把设置开关接到协调器。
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

/// 供测试与设置页读取当前档位。
@visibleForTesting
({bool domestic, bool armed, bool nativeUsable, bool nativeDetected})
predictiveBackCompatState() => (
  domestic: PredictiveBackCompat.domestic,
  armed: PredictiveBackCompat.fallbackArmed,
  nativeUsable: PredictiveBackCompat.nativeUsable,
  nativeDetected: PredictiveBackCompat.nativeDetected,
);
