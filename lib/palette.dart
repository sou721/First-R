// 予定に使える色パレット（100色以上）

import 'package:flutter/painting.dart';

import 'models.dart';

const int kPaletteColumns = 12;

/// 12色相 × 9段階 + 無彩色・アースカラー 12色 = 120色
final List<String> kPalette = _buildPalette();

List<String> _buildPalette() {
  final out = <String>[];
  const hues = [0.0, 25.0, 45.0, 60.0, 90.0, 140.0, 170.0, 195.0, 215.0, 245.0, 275.0, 320.0];
  const shades = [
    // (saturation, lightness)
    (0.85, 0.88),
    (0.80, 0.78),
    (0.75, 0.68),
    (0.70, 0.60),
    (0.68, 0.52),
    (0.65, 0.45),
    (0.60, 0.38),
    (0.55, 0.30),
    (0.50, 0.22),
  ];
  // 1行 = 同じ明るさ、1列 = 同じ色相 になるよう並べる
  for (final (s, l) in shades) {
    for (final h in hues) {
      out.add(colorToHex(HSLColor.fromAHSL(1, h, s, l).toColor()));
    }
  }
  const extra = [
    '#FFFFFF', '#E0E0E0', '#BDBDBD', '#9E9E9E', '#757575', '#424242', '#212121',
    '#D7CCC8', '#A1887F', '#795548', '#5D4037', '#3E2723', //
  ];
  out.addAll(extra);
  return out;
}

/// 取り込み時の自動の色：見分けやすい中間の明るさ（パレットの4・5・6行目）を、色相が散らばる順に並べたもの
final List<String> kAutoColors = [
  for (final row in const [4, 3, 5])
    for (final col in const [8, 0, 5, 2, 10, 6, 1, 9, 4, 11, 7, 3]) kPalette[row * kPaletteColumns + col],
];

/// 実行環境によらず同じ値になる文字列のハッシュ（String.hashCode は保証されないため）
int stableHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7FFFFFFF;
  }
  return h;
}

/// 背景色に対して読みやすい文字色
Color onColor(Color bg) => bg.computeLuminance() > 0.5 ? const Color(0xDD000000) : const Color(0xFFFFFFFF);
