import 'package:prism_ui/icons/icons.dart';

import '../data/dock_tabs.dart';
import 'widgets/glyphs.dart';

/// 底栏格子与排序页共用一份图标 / 说明，避免两处各写一遍。
extension DockTabPresentation on DockTab {
  Glyph get glyph => switch (this) {
    DockTab.home => FrostedGlyphs.home,
    DockTab.feed => FrostedGlyphs.explore,
    DockTab.notifications => FrostedGlyphs.bell,
    DockTab.me => FrostedGlyphs.person,
  };

  String get hint => switch (this) {
    DockTab.home => '关注的贴吧与首页推荐',
    DockTab.feed => '推荐、关注与热榜信息流',
    DockTab.notifications => '回复我的、@我 与系统消息',
    DockTab.me => '个人主页、收藏与设置入口',
  };
}
