import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/chalk.dart';
import '../../core/distribution.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';

/// The full privacy policy. Google Play and Health Connect link to the same
/// address (handbook 17.10).
const privacyPolicyUrl = 'https://aspershupadhyay.github.io/reparc/privacy.html';

/// The data flows of this version, a heading and a few sentences each.
///
/// Keep this text true to the code and to site/privacy.html. Update both
/// when a data flow changes. `test/privacy_test.dart` checks the facts that
/// code can check.
const privacyFacts = <(String, String)>[
  (
    'Your records',
    'Workouts, meals, foods, weight, check-ins, and settings are saved in a database on this phone. '
        'RepArc has no account and no server of its own. It sends no usage data and no crash reports.',
  ),
  (
    'Health',
    'RepArc reads only the types you switch on in Me → Health: steps, distance, active energy, body weight, sleep, '
        'heart rate, resting heart rate, and heart rate variability. It uses them on this phone, does not copy them '
        'into its database, and never uses them for ads. If you switch writing on, it writes finished workouts and '
        'eaten meals. Sleep and heart data are never shared with AI connections.',
  ),
  (
    'Live steps',
    'Live steps, if you turn it on, reads the phone\'s step sensor while RepArc is open and saves nothing.',
  ),
  (
    'Runs, walks, and rides',
    'Location is used only while an activity records. A notification shows it on Android, and the location sign on iPhone. Routes stay on this phone. '
        'When a map shows, its images come from MapTiler, which sees the map area on screen and your IP address.',
  ),
  (
    'AI connections',
    'They are off until you turn one on, for a time you choose. An AI app then gets answers only from the data types '
        'you switched on, and its provider receives those answers. From Health that can be steps, distance, active '
        'energy, and body weight, and nothing else. AI plans are saved only if you approve them.',
  ),
  (
    'The online gateway',
    'If you set one up, it runs in your own Vercel account. Questions and answers pass through it encrypted with your key and expire '
        'within a minute. It keeps a list of the last 50 requests for up to 7 days: which app asked, for what kind of '
        'answer, and when. It never keeps the answer.',
  ),
  (
    'Backups',
    'Backups go to your own iCloud or Google account, through the phone\'s backup, or to a file encrypted with your '
        'passphrase. A restored backup file does not switch on AI or health access.',
  ),
  if (playBuild)
    ('Updates', 'Updates come from Google Play. RepArc does not check for updates itself.')
  else
    (
      'Updates',
      'Once a day RepArc asks GitHub for the latest release. You can turn this off in Me → App updates. It sends no '
          'records, account, or device data. GitHub sees your IP address, as with any website.',
    ),
  (
    'On this phone',
    'The database uses the phone\'s own storage protection, so protect your phone with a passcode. Records leave the '
        'phone only through the choices above or a file you export yourself.',
  ),
];

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppPage(
      title: 'Privacy',
      back: true,
      children: [
        const PageTitle('Privacy', sub: 'What this version does with your data.'),
        for (final (i, (title, text)) in privacyFacts.indexed) ...[
          SectionTitle(title, top: i == 0 ? Space.xl : Space.xxl),
          Text(text, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
        ],
        const SizedBox(height: Space.xxl),
        OutlinedButton(
          onPressed: () => launchUrl(Uri.parse(privacyPolicyUrl), mode: LaunchMode.externalApplication),
          style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
          child: const Text('Read the full privacy policy'),
        ),
        const SizedBox(height: Space.l),
        Text(
          'RepArc records fitness and food information. It is not a medical service and does not give '
          'medical or diet treatment advice.',
          style: t.bodySmall,
        ),
      ],
    );
  }
}
