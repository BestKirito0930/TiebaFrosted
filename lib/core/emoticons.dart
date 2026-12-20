/// 贴吧经典表情映射与远程图片 URL 解析（与 TiebaLite EmoticonManager 一致）。
class TiebaEmoticon {
  const TiebaEmoticon({required this.id, required this.name});

  final String id;
  final String name;

  String get insertText => '#($name)';
  String get imageUrl => TiebaEmoticons.urlForId(id);
}

abstract final class TiebaEmoticons {
  static const Map<String, String> nameToId = {
    '呵呵': 'image_emoticon1',
    '哈哈': 'image_emoticon2',
    '吐舌': 'image_emoticon3',
    '啊': 'image_emoticon4',
    '酷': 'image_emoticon5',
    '怒': 'image_emoticon6',
    '开心': 'image_emoticon7',
    '汗': 'image_emoticon8',
    '泪': 'image_emoticon9',
    '黑线': 'image_emoticon10',
    '鄙视': 'image_emoticon11',
    '不高兴': 'image_emoticon12',
    '真棒': 'image_emoticon13',
    '钱': 'image_emoticon14',
    '疑问': 'image_emoticon15',
    '阴险': 'image_emoticon16',
    '吐': 'image_emoticon17',
    '咦': 'image_emoticon18',
    '委屈': 'image_emoticon19',
    '花心': 'image_emoticon20',
    '呼~': 'image_emoticon21',
    '笑眼': 'image_emoticon22',
    '冷': 'image_emoticon23',
    '太开心': 'image_emoticon24',
    '滑稽': 'image_emoticon25',
    '勉强': 'image_emoticon26',
    '狂汗': 'image_emoticon27',
    '乖': 'image_emoticon28',
    '睡觉': 'image_emoticon29',
    '惊哭': 'image_emoticon30',
    '生气': 'image_emoticon31',
    '惊讶': 'image_emoticon32',
    '喷': 'image_emoticon33',
    '爱心': 'image_emoticon34',
    '心碎': 'image_emoticon35',
    '玫瑰': 'image_emoticon36',
    '礼物': 'image_emoticon37',
    '彩虹': 'image_emoticon38',
    '星星月亮': 'image_emoticon39',
    '太阳': 'image_emoticon40',
    '钱币': 'image_emoticon41',
    '灯泡': 'image_emoticon42',
    '茶杯': 'image_emoticon43',
    '蛋糕': 'image_emoticon44',
    '音乐': 'image_emoticon45',
    'haha': 'image_emoticon46',
    '胜利': 'image_emoticon47',
    '大拇指': 'image_emoticon48',
    '弱': 'image_emoticon49',
    'OK': 'image_emoticon50',
    '沙发': 'image_emoticon77',
    '手纸': 'image_emoticon78',
    '香蕉': 'image_emoticon79',
    '便便': 'image_emoticon80',
    '药丸': 'image_emoticon81',
    '红领巾': 'image_emoticon82',
    '蜡烛': 'image_emoticon83',
    '三道杠': 'image_emoticon84',
    '吃瓜': 'image_emoticon85',
    '狗头': 'image_emoticon86',
    '捂脸': 'image_emoticon87',
    '酸了': 'image_emoticon88',
    '噗': 'image_emoticon89',
    '困成狗': 'image_emoticon90',
    '微微一笑': 'image_emoticon91',
    '托腮': 'image_emoticon92',
    '摊手': 'image_emoticon93',
    '柯基暗中观察': 'image_emoticon94',
    '欢呼': 'image_emoticon95',
    '炸药': 'image_emoticon96',
    '突然兴奋': 'image_emoticon97',
    '紧张': 'image_emoticon98',
  };

  static final Map<String, String> idToName = {
    for (final e in nameToId.entries) e.value: e.key,
  };

  static final List<TiebaEmoticon> all = [
    for (final e in nameToId.entries) TiebaEmoticon(id: e.value, name: e.key),
  ];

  static final Map<String, TiebaEmoticon> _byName = {
    for (final emo in all) emo.name: emo,
  };

  static TiebaEmoticon? byName(String name) => _byName[name];

  static String? idForName(String name) => nameToId[name];

  static String? nameForId(String id) {
    final normalized = id == 'image_emoticon' ? 'image_emoticon1' : id;
    return idToName[normalized];
  }

  static String urlForId(String id) {
    final clean = id.trim();
    if (clean.isEmpty) return '';
    final normalized = clean == 'image_emoticon' ? 'image_emoticon1' : clean;
    return 'https://tb2.bdstatic.com/tb/editor/images/client/$normalized.png';
  }
}
