import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/platform.dart';

/// 桌面快捷键要触发的动作。
enum DesktopCommand {
  /// 刷新当前主标签页（等价于双击底栏那一格）。
  refreshTab,

  /// 切到第 1–4 个主标签（对应 Ctrl+1…4）。
  tab1,
  tab2,
  tab3,
  tab4,
}

/// 快捷键 → 主壳的单向通道。
///
/// 快捷键挂在应用顶层（`DesktopShortcuts`），但「切标签 / 刷新当前页」只有
/// `FrostedShell` 知道怎么做，所以用一条广播流把命令递过去。
class DesktopShortcutBus {
  DesktopShortcutBus._();

  static final DesktopShortcutBus instance = DesktopShortcutBus._();

  final StreamController<DesktopCommand> _controller =
      StreamController<DesktopCommand>.broadcast();

  Stream<DesktopCommand> get commands => _controller.stream;

  void send(DesktopCommand command) {
    if (!_controller.isClosed) _controller.add(command);
  }
}

/// 桌面窗口的全局快捷键。
///
/// - **Esc / Alt+← / 浏览器后退键**：返回上一页（侧滑返回在桌面是关掉的，
///   这是主要的返回方式之一）；
/// - **Ctrl+R**：刷新当前主标签页；
/// - **Ctrl+1…4**：切到第 1–4 个主标签。
///
/// 用 `HardwareKeyboard` 的全局 handler 而不是 `Shortcuts`：本应用的列表项大多是
/// 手势而不是按钮，点完不一定拿到焦点，`Shortcuts` 会时灵时不灵。
/// 正在输入文字时不抢键（Esc / Alt+← 在输入框里有它们自己的语义）。
class DesktopShortcuts extends StatefulWidget {
  const DesktopShortcuts({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<DesktopShortcuts> createState() => _DesktopShortcutsState();
}

class _DesktopShortcutsState extends State<DesktopShortcuts> {
  @override
  void initState() {
    super.initState();
    if (frostedIsDesktop) {
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  @override
  void dispose() {
    if (frostedIsDesktop) {
      HardwareKeyboard.instance.removeHandler(_onKey);
    }
    super.dispose();
  }

  /// 焦点在文本输入框里时，这些键留给输入框自己。
  bool get _isEditingText {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    if (context.widget is EditableText) return true;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onKey(KeyEvent event) {
    if (!frostedIsDesktop) return false;
    if (event is! KeyDownEvent) return false;
    if (_isEditingText) return false;

    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.browserBack ||
        (key == LogicalKeyboardKey.arrowLeft && keyboard.isAltPressed)) {
      final navigator = widget.navigatorKey.currentState;
      if (navigator == null || !navigator.canPop()) return false;
      unawaited(navigator.maybePop());
      return true;
    }

    if (!keyboard.isControlPressed) return false;

    if (key == LogicalKeyboardKey.keyR) {
      DesktopShortcutBus.instance.send(DesktopCommand.refreshTab);
      return true;
    }
    final tabIndex = switch (key) {
      LogicalKeyboardKey.digit1 => 0,
      LogicalKeyboardKey.digit2 => 1,
      LogicalKeyboardKey.digit3 => 2,
      LogicalKeyboardKey.digit4 => 3,
      _ => null,
    };
    if (tabIndex != null) {
      DesktopShortcutBus.instance.send(
        switch (tabIndex) {
          0 => DesktopCommand.tab1,
          1 => DesktopCommand.tab2,
          2 => DesktopCommand.tab3,
          _ => DesktopCommand.tab4,
        },
      );
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
