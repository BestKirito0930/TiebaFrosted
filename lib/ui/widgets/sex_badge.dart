import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 性别标识：男 ♂ / 女 ♀，做成小药丸跟在昵称后面。
///
/// 贴吧的 `sex` 只有三个值：1=男、2=女、0=未设置。0 一律不画——空药丸比没有
/// 更难看，也容易让人以为资料没加载出来。
class SexBadge extends StatelessWidget {
  const SexBadge({super.key, required this.sex, this.size = 11});

  /// 1=男，2=女，其余值不显示。
  final int sex;

  /// 药丸里符号的字号。
  final double size;

  /// 男用偏冷的蓝，女用偏暖的粉；两者都在深浅色主题下保持足够对比。
  static const Color maleColor = Color(0xFF4C8BF5);
  static const Color femaleColor = Color(0xFFE05C96);

  static bool supports(int sex) => sex == 1 || sex == 2;

  @override
  Widget build(BuildContext context) {
    if (!supports(sex)) return const SizedBox.shrink();
    final male = sex == 1;
    final color = male ? maleColor : femaleColor;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.55, vertical: 1),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.14),
        shape: AppShape.full,
      ),
      child: Text(
        male ? '♂' : '♀',
        style: AppTextStyle.caption1.of(context).copyWith(
          fontSize: size,
          height: 1.25,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
