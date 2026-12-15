import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 「上次刷到这里」分隔条：贴在续看位置那条帖子的上面。
///
/// 左右各一条 1px 细线，中间一行小字。样式与作者另一个项目 hobo 的同名组件
/// 保持一致，两个 App 里同一条提示长得一样。
class LastReadDivider extends StatelessWidget {
  const LastReadDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final line = scheme.outlineVariant.withValues(alpha: 0.55);
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: line)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '上次刷到这里',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(child: Container(height: 1, color: line)),
        ],
      ),
    );
  }
}
