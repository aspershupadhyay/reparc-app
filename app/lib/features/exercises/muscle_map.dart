import 'catalog/model.dart';
import 'rig/anatomy.dart';

/// Where each muscle sits in the browse tree, and which side of the body
/// shows it.
extension MuscleGroups on Muscle {
  BodyArea get area => switch (this) {
    Muscle.chest || Muscle.upperChest || Muscle.lowerChest => BodyArea.chest,
    Muscle.lats || Muscle.upperBack || Muscle.traps || Muscle.lowerBack => BodyArea.back,
    Muscle.frontDelts || Muscle.sideDelts || Muscle.rearDelts => BodyArea.shoulders,
    Muscle.biceps || Muscle.triceps || Muscle.forearms => BodyArea.arms,
    Muscle.quads || Muscle.hamstrings || Muscle.calves || Muscle.adductors || Muscle.hipFlexors => BodyArea.legs,
    Muscle.glutes || Muscle.abductors => BodyArea.glutes,
    Muscle.abs || Muscle.lowerAbs || Muscle.obliques => BodyArea.core,
  };

  /// True when the muscle shows best from behind.
  bool get onBack => const {
    Muscle.lats,
    Muscle.upperBack,
    Muscle.traps,
    Muscle.lowerBack,
    Muscle.rearDelts,
    Muscle.triceps,
    Muscle.glutes,
    Muscle.abductors,
    Muscle.hamstrings,
    Muscle.calves,
  }.contains(this);
}

/// Muscles shown under each body area, in the order a coach would teach.
const areaMuscles = <BodyArea, List<Muscle>>{
  BodyArea.chest: [Muscle.upperChest, Muscle.chest, Muscle.lowerChest],
  BodyArea.back: [Muscle.lats, Muscle.upperBack, Muscle.traps, Muscle.lowerBack],
  BodyArea.shoulders: [Muscle.frontDelts, Muscle.sideDelts, Muscle.rearDelts],
  BodyArea.arms: [Muscle.biceps, Muscle.triceps, Muscle.forearms],
  BodyArea.legs: [Muscle.quads, Muscle.hamstrings, Muscle.calves, Muscle.adductors],
  BodyArea.glutes: [Muscle.glutes, Muscle.abductors],
  BodyArea.core: [Muscle.abs, Muscle.lowerAbs, Muscle.obliques],
};

/// Body icon artwork: a realistic muscle illustration with only the
/// target muscle, or the whole area, in a vivid colour. Made in Figma; see
/// `tool/body_icons/README.md`.
String bodyIconAsset({BodyArea? area, Muscle? muscle}) =>
    'assets/body/icons/${muscle != null ? muscle.name : 'area_${area!.name}'}.webp';
