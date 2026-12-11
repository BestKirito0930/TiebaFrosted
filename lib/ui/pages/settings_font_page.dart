import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/font_scale.dart';
import '../../data/settings.dart';
import '../font_tuning.dart';
import '../widgets/common.dart';
import '../widgets/preview_sample.dart';
import '../widgets/remote_image.dart';
import '../widgets/segmented_capsule.dart';

/// 字体与字号：整体缩放 + 标题 / 楼主名 / 正文 / 回复 / 楼中楼 分类微调，附实时预览。
class SettingsFontPage extends StatelessWidget {
  const SettingsFontPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;
    final scalePercent = (settings.fontScale * 100).round();
    final untouched =
        isDefaultFontTuning(settings.fontTuning) && (settings.fontScale - 1).abs() < 0.001;

    return FrostedPage(
      title: '字体与字号',
      actions: [
        if (!untouched)
          TextButton(
            onPressed: () {
              Haptics.selectionClick();
              settings.resetFontTuning();
              settings.setFontScale(1);
            },
            child: const Text('全部重置'),
          ),
      ],
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('预览'),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: _FontPreview(),
          ),
          const FrostedSectionTitle('整体字号'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('全局缩放', style: AppTextStyle.subheadline.of(context)),
                      const Spacer(),
                      if (scalePercent != 100) ...[
                        FrostedTapSurface(
                          onPressed: () {
                            Haptics.selectionClick();
                            settings.setFontScale(1.0);
                          },
                          pill: true,
                          fill: scheme.primary.withValues(alpha: 0.12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              '重置 100%',
                              style: AppTextStyle.caption2.of(context).copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        '$scalePercent%',
                        style: AppTextStyle.footnote.of(context).copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Slider(
                    value: settings.fontScale.clamp(0.85, 1.3),
                    min: 0.85,
                    max: 1.3,
                    divisions: 9,
                    label: '$scalePercent%',
                    onChanged: settings.setFontScale,
                  ),
                ],
              ),
            ),
          ),
          const FrostedSectionTitle('分类微调'),
          for (final category in FontCategory.values)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: _CategoryCard(category: category),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
            child: Text(
              '分类字号与全局缩放相乘生效；字重选「默认」时沿用各处原有设计。',
              style: AppTextStyle.caption1.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category});

  final FontCategory category;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;
    final tuning = settings.tuningOf(category);
    return FrostedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.label,
                      style: AppTextStyle.body.of(context).copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.hint,
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _ScaleStepper(
                label: category.label,
                value: tuning.scale,
                onStep: (steps) => settings.adjustFontTuning(
                  category,
                  scaleSteps: steps,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FrostedSegmentedControl<FontWeightChoice>(
            value: tuning.weight,
            onChanged: (choice) =>
                settings.adjustFontTuning(category, weight: choice),
            segments: const [
              (FontWeightChoice.inherit, '默认'),
              (FontWeightChoice.regular, '常规'),
              (FontWeightChoice.medium, '中等'),
              (FontWeightChoice.semibold, '加粗'),
              (FontWeightChoice.bold, '特粗'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScaleStepper extends StatelessWidget {
  const _ScaleStepper({
    required this.label,
    required this.value,
    required this.onStep,
  });

  final String label;
  final double value;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          label: '−',
          semanticsLabel: '减小$label字号',
          onPressed: value > minFontTuning + 0.001
              ? () => onStep(-1)
              : null,
        ),
        SizedBox(
          width: 52,
          child: Text(
            '${(value * 100).round()}%',
            textAlign: TextAlign.center,
            style: AppTextStyle.footnote.of(context).copyWith(
              color: value == 1.0 ? scheme.onSurfaceVariant : scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _StepButton(
          label: '+',
          semanticsLabel: '增大$label字号',
          onPressed: value < maxFontTuning - 0.001 ? () => onStep(1) : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: FrostedTapSurface(
        onPressed: onPressed == null
            ? null
            : () {
                Haptics.selectionClick();
                onPressed!();
              },
        pill: true,
        fill: SurfaceLevel.card.colorOf(scheme),
        child: SizedBox.square(
          dimension: 30,
          child: Center(
            child: Text(
              label,
              style: AppTextStyle.headline.of(context).copyWith(
                color: enabled ? scheme.onSurface : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 排版预览：用示例对话把五类文字同时摆出来，改哪一类立刻能看到。
///
/// 示例文案来自 [PreviewSample]：「自定义显示 → 评论区样式」的楼层预览读的是
/// 同一组常量，两处不会各说各话。
class _FontPreview extends StatelessWidget {
  const _FontPreview();

  static const _title = PreviewSample.title;
  static const _lzName = PreviewSample.lzName;
  static const _body = PreviewSample.body;
  static const _replyAuthor = PreviewSample.replyAuthor;
  static const _reply = PreviewSample.reply;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final titleStyle = context
        .tuneText(AppTextStyle.headline, FontCategory.title)
        .copyWith(color: scheme.onSurface);
    final authorStyle = context
        .tuneText(AppTextStyle.headline, FontCategory.author)
        .copyWith(color: scheme.onSurface);
    final bodyStyle = context
        .tuneText(AppTextStyle.body, FontCategory.body)
        .copyWith(color: scheme.onSurface);
    final replyStyle = context
        .tuneText(AppTextStyle.subheadline, FontCategory.reply)
        .copyWith(color: scheme.onSurface);
    final metaStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: scheme.onSurfaceVariant);

    return FrostedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_title, style: titleStyle),
          const SizedBox(height: 10),
          Row(
            children: [
              const Avatar(url: '', size: 26),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _lzName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: authorStyle,
                ),
              ),
              const SizedBox(width: 6),
              const FrostedTag(label: '楼主'),
            ],
          ),
          const SizedBox(height: 8),
          Text(_body, style: bodyStyle),
          const SizedBox(height: 12),
          Container(
            height: 0.5,
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('2楼', style: metaStyle),
              const SizedBox(width: 6),
              Text(_replyAuthor, style: authorStyle),
            ],
          ),
          const SizedBox(height: 6),
          Text(_reply, style: replyStyle),
          const SizedBox(height: 10),
          Builder(
            builder: (innerContext) {
              final blockLevel = innerContext.surfaceLevel.next;
              return SurfaceScope(
                level: blockLevel,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: ShapeDecoration(
                    color: blockLevel.colorOf(scheme),
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(context.corner(AppCorner.md)),
                    ),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PreviewSubLine(
                        name: PreviewSample.subName,
                        text: PreviewSample.subText,
                      ),
                      SizedBox(height: 6),
                      _PreviewSubLine(
                        name: PreviewSample.subName2,
                        text: PreviewSample.subText2,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PreviewSubLine extends StatelessWidget {
  const _PreviewSubLine({required this.name, required this.text});

  final String name;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final subStyle = context
        .tuneText(AppTextStyle.subheadline, FontCategory.subpost)
        .copyWith(color: scheme.onSurface);
    final nameStyle = context
        .tuneText(AppTextStyle.subheadline, FontCategory.author)
        .copyWith(color: scheme.primary);
    return Text.rich(
      TextSpan(
        style: subStyle,
        children: [
          TextSpan(text: name, style: nameStyle),
          const TextSpan(text: '：'),
          TextSpan(text: text),
        ],
      ),
    );
  }
}
