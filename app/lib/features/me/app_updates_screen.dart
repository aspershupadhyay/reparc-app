import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/chalk.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../updates/apk_installer.dart';
import '../../updates/update_check.dart';
import '../../updates/update_controller.dart';

export '../../updates/update_controller.dart' show packageInfoProvider;

/// Me → App updates (handbook 17.3, D-029).
///
/// Checks GitHub for a newer published build. On Android, Download and
/// install fetches the APK in the app, checks its SHA-256, and opens
/// Android's installer, which asks the user to confirm. The app never
/// installs anything by itself. iPhone opens the release page.
class AppUpdatesScreen extends ConsumerStatefulWidget {
  const AppUpdatesScreen({super.key});

  @override
  ConsumerState<AppUpdatesScreen> createState() => _AppUpdatesScreenState();
}

class _AppUpdatesScreenState extends ConsumerState<AppUpdatesScreen> {
  bool _checking = false;
  String? _message;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _message = null;
    });
    final r = await ref.read(updateControllerProvider).check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _message = switch (r) {
        UpToDate(:final latest) => 'You have the latest version (${latest.version}).',
        UpdateFound(:final release) => 'Version ${release.version} is ready to install.',
        CheckFailed(:final message) => message,
      };
    });
  }

  /// The download itself runs in [apkDownloadProvider], so it keeps going
  /// when the user leaves this screen.
  Future<void> _download(ReleaseInfo r, {bool browser = false}) async {
    final android = defaultTargetPlatform == TargetPlatform.android;
    if (!android || browser) {
      final ok = await ref.read(updateControllerProvider).openDownload(r);
      if (!ok && mounted) setState(() => _message = 'Could not open the browser. Open ${r.page} yourself.');
      return;
    }
    setState(() => _message = null);
    await ref.read(apkDownloadProvider.notifier).start(r);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final installed = ref.watch(installedVersionProvider);
    final settings = ref.watch(currentSettingsProvider);
    final latest = ReleaseInfo.fromJson(settings.updatesLatest);
    final update = ref.watch(availableUpdateProvider);
    final android = defaultTargetPlatform == TargetPlatform.android;
    final checked = settings.updatesCheckedAt?.toLocal();
    final download = ref.watch(apkDownloadProvider);
    final message = _message ?? download.message;

    return AppPage(
      title: 'App updates',
      back: true,
      children: [
        const PageTitle('App updates', bottom: Space.s),
        LineRow(title: 'On this phone', value: installed.value ?? missingText),
        LineRow(
          title: 'Latest',
          sub: checked == null ? 'Not checked yet' : 'Checked ${_when(checked, DateTime.now())}',
          value: latest?.version ?? missingText,
          last: true,
        ),
        if (update != null)
          _Update(
            release: update,
            android: android,
            progress: download.progress,
            onDownload: () => _download(update),
            onBrowser: download.failed ? () => _download(update, browser: true) : null,
          ),
        const SizedBox(height: Space.l),
        OutlinedButton(
          onPressed: _checking ? null : _check,
          style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
          child: Text(_checking ? 'Checking' : 'Check for updates'),
        ),
        if (message != null) ...[
          const SizedBox(height: Space.m),
          Semantics(liveRegion: true, child: Text(message, style: t.titleSmall)),
        ],
        const SizedBox(height: Space.l),
        SwitchRow(
          title: 'Check automatically',
          sub: 'Once a day, when you open the app',
          value: settings.updatesAuto,
          onChanged: (v) => ref.read(settingsRepoProvider).setUpdatesAuto(v),
          last: true,
        ),
        const SectionTitle('How updates work'),
        Text(
          android
              ? 'Tap Download and install. RepArc downloads the new version, checks that the file is exactly '
                    'the published one, and opens Android\'s installer. Tap Update there. The first time, Android '
                    'asks you to allow installs from RepArc. Your workouts and meals stay, because every build is '
                    'signed with the same key.'
              : 'Tap Download to open the release page. Save the IPA and install it with AltStore or Sideloadly, '
                    'like the first time. Your workouts and meals stay on the phone.',
          style: t.bodyLarge?.copyWith(color: p.inkSoft),
        ),
        const SizedBox(height: Space.m),
        Text(
          'A check asks GitHub for the latest release. It sends no records, account, or device data. '
          'GitHub sees your IP address, as with any website. The app never installs anything by itself: '
          'Android always asks you first.',
          style: t.bodySmall,
        ),
      ],
    );
  }
}

/// "today 6:00 PM", "yesterday", or "4 Mar": short enough for one line.
String _when(DateTime t, DateTime now) {
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  return switch (days) {
    0 => 'today ${fmtTime(t)}',
    1 => 'yesterday',
    _ => DateFormat('d MMM').format(t),
  };
}

/// The version that waits, and its one button.
class _Update extends StatelessWidget {
  const _Update({
    required this.release,
    required this.android,
    required this.onDownload,
    this.progress,
    this.onBrowser,
  });
  final ReleaseInfo release;
  final bool android;
  final VoidCallback onDownload;
  final ApkProgress? progress;
  final VoidCallback? onBrowser;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Version ${release.version} is ready',
          top: Space.xl,
          sub: release.publishedAt == null ? null : 'Published ${fmtDayShort(release.publishedAt!.toLocal())}',
        ),
        if (release.summary.isNotEmpty) ...[
          const SizedBox(height: Space.s),
          Text(release.summary, style: t.bodyLarge?.copyWith(color: p.inkSoft)),
        ],
        const SizedBox(height: Space.l),
        if (progress case final ApkDownloading d)
          Semantics(
            liveRegion: true,
            label: d.fraction == null ? 'Downloading' : 'Downloading, ${(d.fraction! * 100).round()} percent',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: Radii.small,
                  child: LinearProgressIndicator(value: d.fraction, minHeight: 8),
                ),
                const SizedBox(height: Space.s),
                ExcludeSemantics(
                  child: Text(
                    d.total == null
                        ? 'Downloading ${_mb(d.received)}'
                        : 'Downloading ${_mb(d.received)} of ${_mb(d.total!)}',
                    style: t.bodySmall?.tabular,
                  ),
                ),
              ],
            ),
          )
        else if (progress is ApkVerifying)
          Text('Checking the file', style: t.titleSmall)
        else
          FilledButton(
            onPressed: onDownload,
            child: OneLine(
              android ? (progress is ApkReady ? 'Open installer' : 'Download and install') : 'Download',
            ),
          ),
        if (onBrowser != null) ...[
          const SizedBox(height: Space.s),
          TextButton(onPressed: onBrowser, child: const Text('Download in the browser instead')),
        ],
      ],
    );
  }
}

String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
