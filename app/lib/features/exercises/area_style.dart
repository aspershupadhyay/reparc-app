import 'package:flutter/widgets.dart';

import '../../core/palette.dart';
import 'catalog/model.dart';

/// One colour per body area, from the shared palette.
(Color, Color) areaColors(Palette p, BodyArea a) => switch (a) {
  BodyArea.chest => (p.tone1, p.toneSoft),
  BodyArea.back => (p.tone2, p.toneSoft),
  BodyArea.shoulders => (p.tone3, p.toneSoft),
  BodyArea.arms => (p.brand, p.brandSoft),
  BodyArea.legs => (p.tone4, p.toneSoft),
  BodyArea.glutes => (p.tone4, p.toneSoft),
  BodyArea.core => (p.tone3, p.toneSoft),
};
