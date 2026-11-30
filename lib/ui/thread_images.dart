import '../core/html_text.dart';
import '../data/models.dart';

/// 一条帖子里的图片按「楼层顺序」摊平：主楼在前，后面跟着各楼层。
///
/// 看图页拿这一份列表就能左右滑动连着看，不用再关心某张图原本在哪一层；
/// 列表里的节点和楼层内容里的是同一批实例，点图时按下标就能对上。
List<RichImageNode> imagesInPosts(Iterable<TiebaPost> posts) => [
  for (final post in posts) ...post.content.whereType<RichImageNode>(),
];

/// 楼中楼页的图片顺序：被点开的那层楼在前，后面跟着各条楼中楼。
///
/// 楼中楼里经常是「一层一张图」的接龙，按这个顺序摊平后，看图页左滑一下
/// 就是下一层楼的那张图。
List<RichImageNode> imagesInSubPosts(
  TiebaPost? parent,
  Iterable<TiebaSubPost> subPosts,
) => [
  if (parent != null) ...parent.content.whereType<RichImageNode>(),
  for (final sub in subPosts) ...sub.content.whereType<RichImageNode>(),
];

/// 把「某条内容里的第 [index] 张图」换算成整条帖子图片列表里的下标。
///
/// 内容里的图片节点和摊平列表里的是同一批实例，按身份找即可；万一找不到
/// 就退回 0，至少不会把用户丢到越界的位置。
int threadImageIndex(
  List<RichImageNode> all,
  List<RichImageNode> local,
  int index,
) {
  if (all.isEmpty || local.isEmpty) return 0;
  final target = local[index.clamp(0, local.length - 1)];
  for (var i = 0; i < all.length; i++) {
    if (identical(all[i], target)) return i;
  }
  final fallback = all.indexOf(target);
  return fallback >= 0 ? fallback : 0;
}
