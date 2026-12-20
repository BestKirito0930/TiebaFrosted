import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 排版的分类：每类可以单独调字号与字重，预览面板与实际帖子页共用同一套。
enum FontCategory {
  title('标题', '帖子标题与列表标题'),
  author('楼主名', '楼主、楼层与楼中楼作者'),
  body('正文', '主楼正文'),
  reply('回复', '各楼层回复内容'),
  subpost('楼中楼', '楼中楼对话内容');

  const FontCategory(this.label, this.hint);

  final String label;
  final String hint;

  static FontCategory? byName(String? name) {
    for (final category in values) {
      if (category.name == name) return category;
    }
    return null;
  }
}

/// 字重档位；[inherit] 表示沿用各处设计好的字重。
enum FontWeightChoice {
  inherit('默认', null),
  regular('常规', FontWeight.w400),
  medium('中等', FontWeight.w500),
  semibold('加粗', FontWeight.w600),
  bold('特粗', FontWeight.w700);

  const FontWeightChoice(this.label, this.weight);

  final String label;
  final FontWeight? weight;

  static FontWeightChoice byName(String? name) {
    for (final choice in values) {
      if (choice.name == name) return choice;
    }
    return FontWeightChoice.inherit;
  }
}

/// 分类字号的调节范围与步进。
const double minFontTuning = 0.85;
const double maxFontTuning = 1.35;
const double fontTuningStep = 0.05;

/// 单个分类的字号倍数与字重档位。
@immutable
class FontTuning {
  const FontTuning({
    this.scale = 1.0,
    this.weight = FontWeightChoice.inherit,
  });

  final double scale;
  final FontWeightChoice weight;

  bool get isNeutral => (scale - 1.0).abs() < 0.001 && weight == FontWeightChoice.inherit;

  FontTuning copyWith({double? scale, FontWeightChoice? weight}) => FontTuning(
    scale: scale == null ? this.scale : stepFontTuning(scale, 0),
    weight: weight ?? this.weight,
  );

  Map<String, Object?> toJson() => {'scale': scale, 'weight': weight.name};

  static FontTuning fromJson(Object? json) {
    if (json is! Map) return const FontTuning();
    final rawScale = json['scale'];
    final scale = rawScale is num ? rawScale.toDouble() : 1.0;
    return FontTuning(
      scale: stepFontTuning(scale, 0),
      weight: FontWeightChoice.byName(json['weight']?.toString()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FontTuning && other.scale == scale && other.weight == weight;

  @override
  int get hashCode => Object.hash(scale, weight);
}

const Map<FontCategory, FontTuning> defaultFontTuning = {
  FontCategory.title: FontTuning(),
  FontCategory.author: FontTuning(),
  FontCategory.body: FontTuning(),
  FontCategory.reply: FontTuning(),
  FontCategory.subpost: FontTuning(),
};

/// 夹住范围并吸附到最近的 5% 档位，消除滑块拖动留下的浮点尾差。
double stepFontTuning(double value, int steps) {
  if (!value.isFinite) return 1.0;
  final raw = steps == 0 ? value : value + fontTuningStep * steps;
  final clamped = raw.clamp(minFontTuning, maxFontTuning);
  final ticks = (clamped * 100 / 5).round() * 5;
  return ticks / 100;
}

/// 补齐缺失分类、丢掉非法值，保证每个分类都有一份可直接使用的配置。
Map<FontCategory, FontTuning> normalizeFontTuning(
  Map<FontCategory, FontTuning> input,
) {
  return {
    for (final category in FontCategory.values)
      category: input[category] ?? const FontTuning(),
  };
}

String encodeFontTuning(Map<FontCategory, FontTuning> tuning) => jsonEncode({
  for (final entry in tuning.entries) entry.key.name: entry.value.toJson(),
});

Map<FontCategory, FontTuning> decodeFontTuning(String? raw) {
  if (raw == null || raw.trim().isEmpty) return defaultFontTuning;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return defaultFontTuning;
    final parsed = <FontCategory, FontTuning>{};
    for (final entry in decoded.entries) {
      final category = FontCategory.byName(entry.key.toString());
      if (category == null) continue;
      parsed[category] = FontTuning.fromJson(entry.value);
    }
    return normalizeFontTuning(parsed);
  } on Object {
    return defaultFontTuning;
  }
}

bool isDefaultFontTuning(Map<FontCategory, FontTuning> tuning) =>
    tuning.entries.every((entry) => entry.value.isNeutral);
