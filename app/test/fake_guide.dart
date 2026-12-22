import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/features/workout/voice.dart';

/// Stand-ins for the coach's voice and the lock screen alerts, which need a
/// phone.
class FakeVoice implements VoicePlayer {
  final said = <String>[];
  var silenced = 0;
  @override
  void say(String voice, String clip, {bool now = false}) {
    if (voice == 'off') return;
    if (now) silence();
    said.add(clip);
  }

  @override
  void silence() => silenced++;

  @override
  void preload(String voice) {}

  @override
  void dispose() {}
}

class FakeAlerts implements LockAlerts {
  var cues = <AlertCue>[];
  LiveCard? card;
  var asked = 0;
  var cleared = 0;
  var exact = true;

  /// What the phone allows now, and what the user answers when asked.
  var on = false;
  var answer = true;

  @override
  Future<bool> askPermission() async {
    asked++;
    return on = answer;
  }

  @override
  Future<bool> allowed() async => on;

  @override
  Future<bool> onTime() async => exact;

  @override
  Future<void> askOnTime() async {}

  @override
  Future<void> show(List<AlertCue> cues, {required String voice, LiveCard? card}) async {
    this.cues = cues;
    this.card = card;
  }

  @override
  Future<void> showCard(LiveCard card) async => this.card = card;

  @override
  Future<void> clear() async {
    cleared++;
    cues = [];
    card = null;
  }
}
