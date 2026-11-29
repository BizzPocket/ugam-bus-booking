import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:occubusbooking/design/group_color.dart';
import 'package:occubusbooking/design/price_band_color.dart';
import 'package:occubusbooking/design/tokens.dart';

/// The accent is cobalt (~222 deg). Nothing painted on a seat chart as a group
/// ring or a price-band wash may sit in its hue band, or it would read as the
/// "my seat" accent.
const double _cobaltLow = 205;
const double _cobaltHigh = 240;

double _hue(Color c) => HSLColor.fromColor(c).hue;

bool _inCobalt(Color c) {
  final h = _hue(c);
  return h > _cobaltLow && h < _cobaltHigh;
}

double _gap(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

void main() {
  test('the accent really is in the guarded cobalt band', () {
    expect(_inCobalt(Brand.cobalt), isTrue);
    expect(_inCobalt(Brand.cobaltDeep), isTrue);
  });

  test('no group colour falls in the cobalt band', () {
    for (var i = 0; i < 5000; i++) {
      final c = groupColor(i);
      expect(_inCobalt(c), isFalse, reason: 'index $i hue ${_hue(c)}');
    }
  });

  test('no price-band colour falls in the cobalt band', () {
    for (var i = 0; i < 12; i++) {
      final c = priceBandColor(i);
      expect(_inCobalt(c), isFalse, reason: 'band $i hue ${_hue(c)}');
    }
  });

  test('band 0 is clearly apart from cobalt, mint, rose and red', () {
    final h = _hue(priceBandColor(0));
    for (final MapEntry(:key, :value) in {
      'cobalt': 222.0,
      'mint': _hue(const Color(0xFF4ADE9A)),
      'rose': _hue(const Color(0xFFF58BB8)),
      'red': _hue(const Color(0xFFFF6B60)),
    }.entries) {
      expect(_gap(h, value), greaterThan(30), reason: 'too near $key');
    }
  });

  test('each price band stays distinguishable from its neighbours', () {
    for (var i = 0; i < 6; i++) {
      final a = _hue(priceBandColor(i));
      final b = _hue(priceBandColor(i + 1));
      expect(_gap(a, b), greaterThan(25), reason: 'bands $i and ${i + 1}');
    }
  });
}
