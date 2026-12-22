import 'pose.dart';

/// Position in an exercise loop: the pose and the current phase name.
class LoopFrame {
  const LoopFrame(this.pose, this.label);
  final Pose pose;
  final String label;
}

double _ease(double t) => t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) * (-2 * t + 2) / 2;

/// Total loop length in seconds.
double loopSeconds(List<KeyPose> keys) => keys.fold(0.0, (a, k) => a + k.move + k.hold);

/// Pose at [seconds] into the loop. Each key moves in from the previous
/// key (the last key leads back to the first), then holds.
LoopFrame frameAt(List<KeyPose> keys, double seconds) {
  final total = loopSeconds(keys);
  var t = seconds % total;
  for (var i = 0; i < keys.length; i++) {
    final k = keys[i];
    final prev = keys[(i - 1 + keys.length) % keys.length];
    if (t < k.move) return LoopFrame(Pose.lerp(prev.pose, k.pose, _ease(t / k.move)), k.label);
    t -= k.move;
    if (t < k.hold) return LoopFrame(k.pose, k.label);
    t -= k.hold;
  }
  return LoopFrame(keys.first.pose, keys.first.label);
}
