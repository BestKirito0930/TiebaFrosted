import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:flutter/widgets.dart';

import '../core/platform.dart';

/// 桌面：把**鼠标右键**当成一次「长按」。
///
/// 为什么用合成事件而不是给每个控件加 `onSecondaryTap`：全应用有三十多处
/// `onLongPress`（帖子卡片、楼中楼、底栏切号、看长图、私信气泡、侧栏、设置行…），
/// 还有 `prism_ui` 里的一批；逐处加既改一堆文件，也管不住以后新增的。
/// 这里在根节点接住右键，往命中位置**合成一次触摸按下**，让长按识别器照常
/// 在 `kLongPressTimeout` 后触发 `onLongPress`。
///
/// 行为约定（和桌面习惯对齐）：
/// - **右键点一下**就出菜单：按下时就开始计时，松手不取消，菜单在 500ms 后弹出
///   （真实长按也是这个延迟；桌面用户不会按满半秒）；
/// - **右键拖动**不算长按：位移超过 `kTouchSlop` 立刻取消；
/// - **右键之后又按左键**：取消这次挂起的合成按压，避免「已经点别处了，菜单才弹出来」；
/// - 我们发的是 `PointerCancelEvent` 而不是抬起，所以只挂了 `onTap` 的控件
///   不会被右键误触发；
/// - 命中文本编辑框时完全不动手，右键留给系统的「复制 / 粘贴」菜单。
///
/// 只在桌面平台生效（`frostedIsDesktop`）。
class RightClickLongPress extends StatefulWidget {
  const RightClickLongPress({super.key, required this.child});

  final Widget child;

  /// 合成指针的 id：真实指针 id 都很小，这里用一个不会撞的常量。
  static const int syntheticPointer = 9001;

  /// 比 `kLongPressTimeout`（500ms）多留一点余量，保证长按已经触发。
  static const Duration holdDuration = Duration(milliseconds: 650);

  @override
  State<RightClickLongPress> createState() => _RightClickLongPressState();
}

class _RightClickLongPressState extends State<RightClickLongPress> {
  Timer? _releaseTimer;
  Offset? _pressPosition;
  int _pressViewId = 0;
  bool _syntheticDown = false;

  @override
  void dispose() {
    _releaseTimer?.cancel();
    super.dispose();
  }

  /// 右键落在文本编辑框上时不动手——那里右键是系统文本菜单。
  bool _overEditable(Offset position, int viewId) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, position, viewId);
    for (final entry in result.path) {
      if (entry.target is RenderEditable) return true;
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!frostedIsDesktop) return;
    if (event.kind != PointerDeviceKind.mouse) return;

    // 左键按下时先收掉还没触发的合成按压：用户已经去点别处了。
    if (event.buttons == kPrimaryMouseButton) {
      _cancelSynthetic();
      return;
    }
    if (event.buttons != kSecondaryMouseButton) return;
    if (_overEditable(event.position, event.viewId)) return;

    // 上一次还没收尾就先收干净，避免两条合成指针叠在一起。
    _cancelSynthetic();
    _pressPosition = event.position;
    _pressViewId = event.viewId;
    // 等这一轮事件分发结束再合成，别在分发过程中重入命中测试。
    scheduleMicrotask(_sendDown);
    _releaseTimer = Timer(RightClickLongPress.holdDuration, _cancelSynthetic);
  }

  void _sendDown() {
    final position = _pressPosition;
    if (position == null) return;
    _syntheticDown = true;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        pointer: RightClickLongPress.syntheticPointer,
        position: position,
        kind: PointerDeviceKind.touch,
        buttons: kPrimaryButton,
        viewId: _pressViewId,
      ),
    );
  }

  void _cancelSynthetic() {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    final position = _pressPosition;
    _pressPosition = null;
    if (!_syntheticDown || position == null) return;
    _syntheticDown = false;
    GestureBinding.instance.handlePointerEvent(
      PointerCancelEvent(
        pointer: RightClickLongPress.syntheticPointer,
        position: position,
        kind: PointerDeviceKind.touch,
        // 取消事件也要带按钮状态：长按识别器在 deadline 那一刻会读
        // `event.buttons` 做断言（Flutter 会报 "Unhandled button null"）。
        buttons: kPrimaryButton,
        viewId: _pressViewId,
      ),
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_syntheticDown) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    final origin = _pressPosition;
    if (origin == null) return;
    // 右键拖动（比如拖选、拖窗口）不是长按。
    if ((event.position - origin).distance > kTouchSlop) {
      _cancelSynthetic();
    }
  }

  // 右键松手**不**取消：桌面用户是「点」出来的菜单，不是按住不放。
  // 长按识别器会在 500ms 时自己触发，随后由 [_releaseTimer] 收掉合成指针。

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      child: widget.child,
    );
  }
}
