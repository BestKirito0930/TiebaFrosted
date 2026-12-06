// 「右键 = 长按」的真机探针。
//
// widget 测试里我们直接往 binding 里塞合成事件，和真实鼠标输入不是一回事
// （真实右键会带 hover / 按钮状态 / 系统级路由）。这里起一个最小页面，
// 用外部脚本发真实右键（SendInput）来验证：
//   按住右键 700ms → 应打印 LONGPRESS
//   右键快点点一下 → 期望也打印 LONGPRESS（桌面习惯：右键就该出菜单）
//   左键单击       → 打印 TAP

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:tieba_frosted/ui/right_click_long_press.dart';

void _log(String message) => stdout.writeln('[RIGHTCLICK-PROBE] $message');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Directionality(
    textDirection: TextDirection.ltr,
    child: _Probe(),
  ));
}

class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) {
    return RightClickLongPress(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _log('TAP'),
        onLongPress: () => _log('LONGPRESS'),
        child: const ColoredBox(
          color: Color(0xFF202124),
          child: Center(
            child: Text(
              '右键探针',
              style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 28),
            ),
          ),
        ),
      ),
    );
  }
}
