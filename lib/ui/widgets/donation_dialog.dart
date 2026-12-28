import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 弹出赞赏码对话框：微信扫一扫即可赞赏，并注明捐赠是自愿赠予。
Future<void> showDonationDialog(BuildContext context) =>
    showFloatingDialog<void>(context: context, child: const _DonationDialog());

class _DonationDialog extends StatelessWidget {
  const _DonationDialog();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: '赞赏码',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Semantics(
              image: true,
              label: '赞赏码',
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(
                  'assets/donate/donate_qr.png',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '微信扫一扫，感谢支持',
            textAlign: TextAlign.center,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Text(
            '赞赏完全出于自愿，属于对作者的无偿赠予，不换取任何服务或权益。',
            textAlign: TextAlign.center,
            style: AppTextStyle.caption2
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
