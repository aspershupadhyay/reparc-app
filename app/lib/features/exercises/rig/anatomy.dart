/// Muscles the app can highlight on the body.
enum Muscle {
  chest('Mid chest'),
  upperChest('Upper chest'),
  lowerChest('Lower chest'),
  frontDelts('Front shoulders'),
  sideDelts('Side shoulders'),
  rearDelts('Rear shoulders'),
  lats('Lats'),
  upperBack('Upper back'),
  traps('Traps'),
  lowerBack('Lower back'),
  biceps('Biceps'),
  triceps('Triceps'),
  forearms('Forearms'),
  abs('Abs'),
  lowerAbs('Lower abs'),
  obliques('Obliques'),
  glutes('Glutes'),
  quads('Quads'),
  hamstrings('Hamstrings'),
  adductors('Inner thighs'),
  abductors('Outer hips'),
  calves('Calves'),
  hipFlexors('Hip flexors');

  const Muscle(this.label);
  final String label;
}
