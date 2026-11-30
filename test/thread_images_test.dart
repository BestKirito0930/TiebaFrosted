import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/ui/thread_images.dart';

RichImageNode _img(String url) => RichImageNode(url: url, originUrl: '');

void main() {
  test('帖子图片按楼层顺序摊平：主楼在前，楼层随后', () {
    final a = _img('a');
    final b = _img('b');
    final c = _img('c');
    final posts = [
      TiebaPost(id: 1, floor: 1, content: [const RichTextNode('主楼'), a]),
      TiebaPost(id: 2, floor: 2, content: [b, const RichTextNode('二层')]),
      TiebaPost(id: 3, floor: 3, content: [c]),
    ];

    expect(imagesInPosts(posts), [a, b, c]);
  });

  test('楼中楼图片：被点开的楼层在前，楼中楼按顺序跟上', () {
    final parent = _img('parent');
    final s1 = _img('s1');
    final s2 = _img('s2');
    final parentPost = TiebaPost(id: 1, floor: 2, content: [parent]);
    final subs = [
      TiebaSubPost(id: 11, content: [s1]),
      const TiebaSubPost(id: 12, content: [RichTextNode('纯文字')]),      TiebaSubPost(id: 13, content: [s2]),
    ];

    expect(imagesInSubPosts(parentPost, subs), [parent, s1, s2]);
    expect(imagesInSubPosts(null, subs), [s1, s2]);
  });

  test('点某层第几张图能换算成整条帖子的下标', () {
    final a = _img('a');
    final b = _img('b');
    final c = _img('c');
    final all = [a, b, c];

    expect(threadImageIndex(all, [b], 0), 1);
    expect(threadImageIndex(all, [a, b, c], 2), 2);
    expect(threadImageIndex(all, [b], 9), 1, reason: '越界时夹到最后一张');
    expect(threadImageIndex(all, [_img('x')], 0), 0, reason: '对不上时退回第一张');
    expect(threadImageIndex(const [], const [], 0), 0);
  });
}
