/// 设置里所有排版预览的示例文案，只在这里写一份。
///
/// 「字体与字号」的排版预览和「自定义显示 → 评论区样式」的楼层预览读同一组常量：
/// 两处显示的必须是同一句话，否则调字号时看到的和选样式时看到的不是一回事。
abstract final class PreviewSample {
  /// 主楼标题。
  static const title = '深思，快告诉我们答案！';

  /// 楼主昵称。
  static const lzName = 'Longquawl';

  /// 主楼正文。
  static const body = '快告诉我们，生命、宇宙以及一切的伟大问题答案！';

  /// 回复作者的昵称 / 用户名。
  static const replyAuthor = '深思';
  static const replyUserName = 'shensi';

  /// 回复正文。
  static const reply = '你们不会喜欢这个答案的。';

  /// 楼中楼预览两条。
  static const subName = 'Longquawl';
  static const subUserName = 'longquawl';
  static const subText = '我们必须知道！现在！';
  static const subName2 = '深思';
  static const subUserName2 = 'shensi';
  static const subText2 = '好吧，那个伟大问题的答案...42。';

  /// 楼层预览用的元信息：楼层、时间、IP属地、点赞数。
  ///
  /// 时间取「三小时前」而不是写死的时间戳：预览里的这行字用 [formatTiebaTime]
  /// 渲染，写死的日期过一年就会变成「2025-12-06」这种一眼假的旧日期。
  static const floor = 3;
  static const ipRegion = '北京';
  static const agreeCount = 12;
  static DateTime get timestampAt =>
      DateTime.now().subtract(const Duration(hours: 3));
}
