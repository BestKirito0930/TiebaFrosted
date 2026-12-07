import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/core/cuid.dart';
import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/core/links.dart';
import 'package:tieba_frosted/core/proto_wire.dart';
import 'package:tieba_frosted/core/signer.dart';
import 'package:tieba_frosted/ui/pages/web_page.dart';
import 'package:tieba_frosted/ui/widgets/profile_header.dart';

void main() {
  group('Tieba Signer (Kotlin SortAndSignInterceptor parity)', () {
    test('MD5 uppercase matches Kotlin MD5Util.toMd5', () {
      expect(md5Upper('hello'), '5D41402ABC4B2A76B9719D911017C592');
    });

    test('signFormParams sorts by full key=value and appends tiebaclient!!!', () {
      final params = {
        'kz': '123456',
        '_client_version': '12.52.1.0',
        'pn': '1',
        'BDUSS': 'test_bduss',
      };
      final result = signFormParams(params);
      final expectedRaw =
          'BDUSS=test_bduss_client_version=12.52.1.0kz=123456pn=1tiebaclient!!!';
      expect(result.sign, md5Upper(expectedRaw));
      expect(result.sorted.map((e) => e.key).toList(), [
        'BDUSS',
        '_client_version',
        'kz',
        'pn',
      ]);
    });

    test('signMultipartFields sorts by field name', () {
      final res = signMultipartFields({
        'z_id': 'abc',
        '_client_version': '12.52.1.0',
        'stoken': 'xyz',
      });
      expect(
        res.sign,
        md5Upper('_client_version=12.52.1.0stoken=xyzz_id=abctiebaclient!!!'),
      );
    });

    test('Helios CUID / Base32 / Hasher produces deterministic valid format', () {
      const aid = '0123456789abcdef';
      const uuid = '12345678-1234-4123-8123-123456789abc';
      final base = TiebaCuid.baseCuid(aid);
      expect(base.length, 32);
      expect(base, base.toUpperCase());

      final newCuid = TiebaCuid.newCuid(aid);
      expect(newCuid, startsWith('$base|V'));
      expect(newCuid.split('|V').last.length, 8);

      final c3Aid = TiebaCuid.aid(androidId: aid, uuid: uuid);
      expect(c3Aid, startsWith('A00-'));
      final parts = c3Aid.split('-');
      expect(parts.length, 3);
      expect(parts[1].length, 32);
      expect(parts[2].length, 8);
    });

    test('RC442 encrypt/decrypt is symmetric', () {
      final plain = utf8.encode('1234567890abcdef');
      final key = utf8.encode('0123456789abcdef0123456789abcdef');
      final enc = rc442Crypt(plain, key);
      final dec = rc442Crypt(enc, key);
      expect(dec, plain);
    });
  });

  group('ProtoWire encoder/decoder', () {
    test('round-trips scalars, negative int32, double, and nested messages', () {
      final w = ProtoWriter()
        ..writeInt32(1, 42)
        ..writeInt64(2, 9876543210123)
        ..writeString(3, '贴吧测试')
        ..writeBool(4, true)
        ..writeDouble(5, 2.75)
        ..writeInt32(6, -1)
        ..writeSubMessage(7, (sub) {
          sub.writeString(1, 'inner');
          sub.writeInt32(2, 99);
        });

      int f1 = 0;
      int f2 = 0;
      String f3 = '';
      bool f4 = false;
      double f5 = 0;
      int f6 = 0;
      String inner1 = '';
      int inner2 = 0;

      ProtoReader(w.toBytes()).forEachField((tag, wire, r) {
        switch (tag) {
          case 1:
            f1 = r.readInt32();
            return true;
          case 2:
            f2 = r.readInt64();
            return true;
          case 3:
            f3 = r.readString();
            return true;
          case 4:
            f4 = r.readBool();
            return true;
          case 5:
            f5 = r.readDouble();
            return true;
          case 6:
            f6 = r.readInt32();
            return true;
          case 7:
            r.readSubReader().forEachField((st, sw, sr) {
              if (st == 1) {
                inner1 = sr.readString();
                return true;
              }
              if (st == 2) {
                inner2 = sr.readInt32();
                return true;
              }
              return false;
            });
            return true;
          default:
            return false;
        }
      });

      expect(f1, 42);
      expect(f2, 9876543210123);
      expect(f3, '贴吧测试');
      expect(f4, isTrue);
      expect(f5, closeTo(2.75, 1e-9));
      expect(f6, -1);
      expect(inner1, 'inner');
      expect(inner2, 99);
    });
  });

  group('Tieba links & rich text parser', () {
    test('parses thread, forum, user, and web links', () {
      final t = parseTiebaLink('https://tieba.baidu.com/p/88990011?pid=123&cid=456');
      expect(t, isA<TiebaThreadLink>());
      final tl = t as TiebaThreadLink;
      expect(tl.threadId, 88990011);
      expect(tl.postId, 123);
      expect(tl.subPostId, 456);

      final f = parseTiebaLink('https://tieba.baidu.com/f?kw=flutter');
      expect((f as TiebaForumLink).forumName, 'flutter');

      final u = parseTiebaLink('https://tieba.baidu.com/home/main?id=tb.1.abc');
      expect((u as TiebaUserLink).portrait, 'tb.1.abc');
    });

    test('parses emoticons and urls in plain text', () {
      final nodes = parseTiebaPlainText('你好#(滑稽)看看 https://tieba.baidu.com/p/123');
      expect(nodes.length, 4);
      expect((nodes[0] as RichTextNode).text, '你好');
      expect((nodes[1] as RichEmoticonNode).id, 'image_emoticon25');
      expect((nodes[2] as RichTextNode).text, '看看 ');
      expect((nodes[3] as RichLinkNode).url, 'https://tieba.baidu.com/p/123');
    });

    test('unwraps the checkurl redirect to the real target', () {
      final link = parseTiebaLink(
        'https://tieba.baidu.com/mo/q/checkurl?url=https%3A%2F%2Fexample.com%2Fa',
      );
      expect((link as TiebaWebLink).url, 'https://example.com/a');
    });

    test('repairs the doubled scheme checkurl sometimes carries', () {
      final link = parseTiebaLink(
        'https://tieba.baidu.com/mo/q/checkurl?url=http%3A%2F%2Fhttps%3A%2F%2Fexample.com',
      );
      expect((link as TiebaWebLink).url, 'https://example.com');
    });

    test('checkurl pointing at a thread opens the thread', () {
      final link = parseTiebaLink(
        'https://tieba.baidu.com/mo/q/checkurl?url=https%3A%2F%2Ftieba.baidu.com%2Fp%2F777',
      );
      expect((link as TiebaThreadLink).threadId, 777);
    });

    test('tiebaclient preview_file unwraps to its url', () {
      final link = parseTiebaLink(
        'tiebaclient://action/preview_file?url=https%3A%2F%2Fexample.com%2Fimg.png',
      );
      expect((link as TiebaWebLink).url, 'https://example.com/img.png');
    });

    test('other tiebaclient actions fall back to a web link', () {
      final link = parseTiebaLink('tiebaclient://action/unknown');
      expect(link, isA<TiebaWebLink>());
    });

    test('unidispatch /pb opens the thread the web page points at', () {
      final link = parseTiebaLink(
        'com.baidu.tieba://unidispatch/pb?obj_locate=p_w_app_uniCall'
        '&obj_source=wise&obj_name=a0-bpb-c2742240650-d0-e0'
        '&obj_param2=android_chrome&has_token=1&qd=scheme&fr=bpush'
        '&tid=2742240650',
      );
      expect((link as TiebaThreadLink).threadId, 2742240650);
    });

    test('unidispatch /pb carries the anchor post id', () {
      final link = parseTiebaLink(
        'com.baidu.tieba://unidispatch/pb?tid=2742240650'
        '&hightlight_anchor_pid=998877&is_anchor_to_comment=1',
      );
      final thread = link as TiebaThreadLink;
      expect(thread.threadId, 2742240650);
      expect(thread.postId, 998877);
    });

    test('unidispatch /frs opens the forum', () {
      final link = parseTiebaLink(
        'com.baidu.tieba://unidispatch/frs?kw=oricon&obj_source=wise',
      );
      expect((link as TiebaForumLink).forumName, 'oricon');
    });

    test('unidispatch without a usable target falls back to a web link', () {
      expect(
        parseTiebaLink('com.baidu.tieba://unidispatch/pb?tid=abc'),
        isA<TiebaWebLink>(),
      );
      expect(
        parseTiebaLink('com.baidu.tieba://unidispatch/unknown'),
        isA<TiebaWebLink>(),
      );
    });
  });

  group('复制文字（富文本 → 纯文本，规则对齐 TiebaLite plainText）', () {
    test('文字与 @ 原样保留，表情还原成贴吧标记且不换行', () {
      final text = richTextToPlainText(const [
        RichTextNode('楼主说得对 '),
        RichAtNode(text: '@某吧友', uid: 42),
        RichEmoticonNode(id: 'image_emoticon25', name: '滑稽'),
        RichTextNode('了'),
      ]);
      expect(text, '楼主说得对 @某吧友#(滑稽)了');
    });

    test('链接只留显示文字，文字为空时退回地址', () {
      expect(
        richTextToPlainText(const [
          RichLinkNode(label: '点这里', url: 'https://a.com/x'),
        ]),
        '点这里',
      );
      expect(
        richTextToPlainText(const [
          RichLinkNode(label: 'https://a.com/x', url: 'https://a.com/x'),
        ]),
        'https://a.com/x',
      );
      expect(
        richTextToPlainText(const [
          RichLinkNode(label: '', url: 'https://b.com'),
        ]),
        'https://b.com',
      );
    });

    test('图片 / 视频 / 语音各自单独成行（TiebaLite 用换行拼 render）', () {
      final text = richTextToPlainText(const [
        RichTextNode('看这个'),
        RichImageNode(url: 'u', originUrl: 'o'),
        RichVideoNode(coverUrl: 'c', videoUrl: 'v'),
        RichVoiceNode(md5: 'm', durationMs: 3000),
        RichTextNode('好看'),
      ]);
      expect(text, '看这个\n[图片]\n[视频]\n[语音]\n好看');
    });

    test('纯空白内容得到空串，调用方据此提示「没有可复制的文字」', () {
      expect(richTextToPlainText(const [RichTextNode('   ')]), isEmpty);
      expect(richTextToPlainText(const []), isEmpty);
    });
  });

  group('ProfileHeaderLayout geometry regression', () {
    test('elements never clip outside header extent across progress 0..1', () {
      for (final coverHeight in const [
        ProfileHeaderDelegate.defaultCoverHeight,
        80.0,
      ]) {
        for (final topInset in const [0.0, 24.0, 44.0]) {
          for (final textScale in const [0.85, 1.0, 1.3]) {
            final nameLine = 22.0 * textScale * 1.3;
            for (var step = 0; step <= 100; step++) {
              final p = step / 100.0;
              final layout = ProfileHeaderLayout.at(
                progress: p,
                topInset: topInset,
                nameLine: nameLine,
                textScale: textScale,
                showBack: true,
                onSurface: const Color(0xFFFFFFFF),
                coverHeight: coverHeight,
              );
              expect(
                layout.extent,
                greaterThanOrEqualTo(topInset + 56.0 - 1e-6),
              );
              expect(
                layout.nameTop + layout.nameHeight,
                lessThanOrEqualTo(layout.extent + 1e-6),
                reason: 'name clips at p=$p top=$topInset '
                    'scale=$textScale cover=$coverHeight',
              );
              expect(
                layout.avatarTop + layout.avatarSize,
                lessThanOrEqualTo(layout.extent + 1e-6),
                reason: 'avatar clips at p=$p top=$topInset '
                    'scale=$textScale cover=$coverHeight',
              );
            }
          }
        }
      }
    });

    test('a shorter cover keeps the avatar clear of the status bar', () {
      for (final topInset in const [0.0, 24.0, 44.0]) {
        final layout = ProfileHeaderLayout.at(
          progress: 0,
          topInset: topInset,
          nameLine: 28.0,
          textScale: 1.0,
          showBack: true,
          onSurface: const Color(0xFFFFFFFF),
          coverHeight: 80,
        );
        expect(
          layout.avatarTop,
          greaterThanOrEqualTo(topInset + 56.0 - layout.avatarSize),
          reason: 'avatar must not ride up over the collapsed bar',
        );
      }
    });
  });

  group('External app schemes & WebView navigation policy', () {
    test('classifies web, blocked local, and external app schemes accurately', () {
      expect(isWebViewNativeScheme('https://pan.baidu.com/s/1abc'), isTrue);
      expect(isWebViewNativeScheme('about:blank'), isTrue);
      expect(isWebViewNativeScheme('javascript:void(0)'), isTrue);
      expect(isWebViewNativeScheme('bdnetdisk://n/action.SHARE_LINK?surl=abc'), isFalse);

      expect(isBlockedLocalScheme('file:///etc/passwd'), isTrue);
      expect(isBlockedLocalScheme('content://com.example/a'), isTrue);
      expect(isBlockedLocalScheme('bdnetdisk://n/action.SHARE_LINK'), isFalse);

      expect(
        isExternalAppScheme('bdnetdisk://n/action.SHARE_LINK?m_n_v=8.3.0&surl=zbop2TUAqAxfcVliGmw3sg'),
        isTrue,
      );
      expect(isExternalAppScheme('intent://share#Intent;scheme=bdnetdisk;end'), isTrue);
      expect(isExternalAppScheme('mailto:a@b.com'), isTrue);
      expect(isExternalAppScheme('https://pan.baidu.com/s/1abc'), isFalse);
      expect(isExternalAppScheme('file:///sdcard/a.txt'), isFalse);
    });

    test('extracts intent browser_fallback_url and netdisk mobile web fallback', () {
      const intentUrl =
          'intent://share#Intent;scheme=bdnetdisk;package=com.baidu.netdisk;'
          'S.browser_fallback_url=https%3A%2F%2Fpan.baidu.com%2Fwap%2Finit%3Fsurl%3Dzbop2TUAqAxfcVliGmw3sg;end';
      expect(
        extractIntentFallbackUrl(intentUrl),
        'https://pan.baidu.com/wap/init?surl=zbop2TUAqAxfcVliGmw3sg',
      );
      expect(
        extractIntentFallbackUrl(
          'intent://x#Intent;S.browser_fallback_url=javascript%3Aalert(1);end',
        ),
        isNull,
      );

      expect(
        netdiskWebFallbackUrl(
          'bdnetdisk://n/action.SHARE_LINK?m_n_v=8.3.0&surl=zbop2TUAqAxfcVliGmw3sg&pwd=66Vb',
        ),
        'https://pan.baidu.com/wap/init?surl=zbop2TUAqAxfcVliGmw3sg&pwd=66Vb',
      );
      expect(netdiskWebFallbackUrl('https://pan.baidu.com/s/1abc'), isNull);
    });

    test('intercepts bdnetdisk:// in both main frame and iframe even when useWebView is true', () {
      const netdiskScheme =
          'bdnetdisk://n/action.SHARE_LINK?m_n_v=8.3.0&surl=zbop2TUAqAxfcVliGmw3sg';
      expect(
        decideWebNavigation(
          url: netdiskScheme,
          isMainFrame: true,
          useWebView: true,
        ),
        WebNavAction.openExternalScheme,
      );
      expect(
        decideWebNavigation(
          url: netdiskScheme,
          isMainFrame: false,
          useWebView: true,
        ),
        WebNavAction.openExternalScheme,
      );
      expect(
        decideWebNavigation(
          url: 'https://pan.baidu.com/wap/init?surl=zbop2TUAqAxfcVliGmw3sg',
          isMainFrame: true,
          useWebView: true,
        ),
        WebNavAction.allow,
      );
      expect(
        decideWebNavigation(
          url: 'https://pan.baidu.com/wap/init?surl=zbop2TUAqAxfcVliGmw3sg',
          isMainFrame: true,
          useWebView: false,
        ),
        WebNavAction.openExternalBrowser,
      );
      expect(
        decideWebNavigation(
          url: 'https://pan.baidu.com/static/iframe.html',
          isMainFrame: false,
          useWebView: false,
        ),
        WebNavAction.allow,
      );
      expect(
        decideWebNavigation(
          url: 'com.baidu.tieba://unidispatch/pb?tid=123456',
          isMainFrame: true,
          useWebView: true,
        ),
        WebNavAction.openInTiebaApp,
      );
      expect(
        decideWebNavigation(
          url: 'file:///sdcard/test.html',
          isMainFrame: true,
          useWebView: true,
        ),
        WebNavAction.blockSilently,
      );
    });
  });
}
