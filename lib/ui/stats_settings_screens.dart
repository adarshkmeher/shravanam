import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_info.dart';

import '../core/format.dart';
import '../data/app_controller.dart';
import '../data/catalog.dart';
import '../data/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Personal statistics. The purpose is to help the user hear regularly and
/// remember what they have heard, so the tone stays factual: no scores,
/// no comparisons, no pressure.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final stats = controller.stats;
        final goalMinutes = controller.settings.goalMinutes;

        return Scaffold(
          appBar: AppBar(title: const Text('Your hearing')),
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        GoalRing(
                          fraction: goalMinutes > 0 ? controller.goalFraction : 0,
                          size: 78,
                          strokeWidth: 7,
                          child: Text(
                            goalMinutes > 0
                                ? '${(controller.goalFraction * 100).round()}%'
                                : '—',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Gaps.wM,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Today',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  )),
                              Text(
                                fmtMinutes(stats.todayMs),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (goalMinutes > 0)
                                Text(
                                  controller.goalReached
                                      ? "Today's hearing complete."
                                      : 'Goal $goalMinutes min',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SectionHeader('Last two weeks'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _WeekChart(
                  days: stats.last14Days,
                  goalMs: goalMinutes * 60000,
                ),
              ),
              const SectionHeader('Totals'),
              _StatRow(label: 'This week', value: fmtMinutes(stats.weekMs)),
              _StatRow(label: 'This month', value: fmtHours(stats.monthMs)),
              _StatRow(label: 'All time', value: fmtHours(stats.totalMs)),
              _StatRow(label: 'Lectures completed', value: '${stats.completedCount}'),
              _StatRow(label: 'Lectures started', value: '${stats.startedCount}'),
              if (controller.settings.streakEnabled) ...[
                const SectionHeader('Regularity'),
                _StatRow(
                  label: 'Current run of days',
                  value: stats.currentStreak == 0 ? '—' : '${stats.currentStreak}',
                ),
                _StatRow(
                  label: 'Longest run',
                  value: stats.longestStreak == 0 ? '—' : '${stats.longestStreak}',
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    goalMinutes > 0
                        ? 'A day counts once you hear $goalMinutes minutes. '
                            'Missing a day simply starts a new run.'
                        : 'A day counts once you hear a minute.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (stats.topKinds.isNotEmpty) ...[
                const SectionHeader('Most heard'),
                for (final entry in stats.topKinds)
                  _StatRow(label: entry.key, value: fmtMinutes(entry.value)),
              ],
              const SizedBox(height: 32),
            ],
          ),
        );
      },
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.days, required this.goalMs});

  final List<MapEntry<DateTime, int>> days;
  final int goalMs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (days.isEmpty) return const SizedBox.shrink();
    final maxValue = days.map((d) => d.value).fold<int>(goalMs, (a, b) => a > b ? a : b);

    return Semantics(
      label: 'Listening over the last fourteen days',
      child: SizedBox(
        height: 110,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final day in days)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final fraction =
                                maxValue == 0 ? 0.0 : day.value / maxValue;
                            final height =
                                (constraints.maxHeight * fraction).clamp(2.0, constraints.maxHeight);
                            final met = goalMs > 0 && day.value >= goalMs;
                            return Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                height: height,
                                decoration: BoxDecoration(
                                  color: met
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.primary
                                          .withValues(alpha: day.value > 0 ? 0.45 : 0.14),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${day.key.day}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = c.settings;

    return AnimatedBuilder(
      animation: Listenable.merge([settings, c.catalog, c.downloads]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(
          children: [
            const SectionHeader('Hearing'),
            ListTile(
              leading: const Icon(Icons.self_improvement),
              title: const Text('Daily hearing goal'),
              subtitle: Text(settings.goalMinutes == 0
                  ? 'No goal set'
                  : '${settings.goalMinutes} minutes'),
              onTap: _pickGoal,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.local_fire_department_outlined),
              title: const Text('Track consecutive days'),
              subtitle: const Text('Counts days you reach your goal'),
              value: settings.streakEnabled,
              onChanged: (value) async {
                await settings.setStreakEnabled(value);
                await c.refreshLibraryState();
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.notifications_none),
              title: const Text('Daily reminder'),
              subtitle: Text(settings.reminderEnabled
                  ? 'At ${fmtTimeOfDay(settings.reminderHour, settings.reminderMinute)}'
                  : 'Off'),
              value: settings.reminderEnabled,
              onChanged: (value) => settings.setReminderEnabled(value),
            ),
            if (settings.reminderEnabled)
              ListTile(
                leading: const SizedBox(width: 24),
                title: const Text('Reminder time'),
                trailing: Text(
                  fmtTimeOfDay(settings.reminderHour, settings.reminderMinute),
                  style: theme.textTheme.bodyMedium,
                ),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: settings.reminderHour,
                      minute: settings.reminderMinute,
                    ),
                  );
                  if (picked != null) {
                    await settings.setReminderTime(picked.hour, picked.minute);
                  }
                },
              ),
            const SectionHeader('Playback'),
            ListTile(
              leading: const Icon(Icons.speed),
              title: const Text('Default speed'),
              trailing: Text('${settings.speed.toStringAsFixed(2)}×'),
              onTap: () => _pickFromList<double>(
                title: 'Default speed',
                options: const [0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0],
                current: settings.speed,
                label: (v) => '${v.toStringAsFixed(2)}×',
                onPick: c.setSpeed,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fast_forward),
              title: const Text('Skip forward'),
              trailing: Text('${settings.skipForward}s'),
              onTap: () => _pickFromList<int>(
                title: 'Skip forward',
                options: const [10, 15, 30, 45, 60],
                current: settings.skipForward,
                label: (v) => '$v seconds',
                onPick: settings.setSkipForward,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fast_rewind),
              title: const Text('Skip back'),
              trailing: Text('${settings.skipBack}s'),
              onTap: () => _pickFromList<int>(
                title: 'Skip back',
                options: const [10, 15, 30, 45, 60],
                current: settings.skipBack,
                label: (v) => '$v seconds',
                onPick: settings.setSkipBack,
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.playlist_play),
              title: const Text('Continue to the next lecture'),
              value: settings.autoPlayNext,
              onChanged: settings.setAutoPlayNext,
            ),
            const SectionHeader('Downloads'),
            SwitchListTile(
              secondary: const Icon(Icons.wifi),
              title: const Text('Download on Wi-Fi only'),
              value: settings.wifiOnlyDownloads,
              onChanged: settings.setWifiOnlyDownloads,
            ),
            ListTile(
              leading: const Icon(Icons.storage),
              title: const Text('Storage used'),
              subtitle: Text(
                '${c.downloads.downloadedCount} lectures · ${fmtBytes(c.downloads.usedBytes)}',
              ),
            ),
            const SectionHeader('Appearance'),
            ListTile(
              leading: const Icon(Icons.contrast),
              title: const Text('Theme'),
              trailing: Text(switch (settings.themeMode) {
                'light' => 'Light',
                'dark' => 'Dark',
                _ => 'System',
              }),
              onTap: () => _pickFromList<String>(
                title: 'Theme',
                options: const ['system', 'light', 'dark'],
                current: settings.themeMode,
                label: (v) => switch (v) {
                  'light' => 'Light',
                  'dark' => 'Dark',
                  _ => 'Follow system',
                },
                onPick: settings.setThemeMode,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.format_size),
              title: const Text('Text size'),
              subtitle: Slider(
                value: settings.textScale,
                min: 0.85,
                max: 1.5,
                divisions: 13,
                label: '${(settings.textScale * 100).round()}%',
                onChanged: settings.setTextScale,
              ),
            ),
            const SectionHeader('Library'),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Update lecture index'),
              subtitle: Text(
                c.catalog.isRefreshing
                    ? 'Checking the source… ${c.catalog.refreshDone} pages read'
                    : '${c.catalog.lectureCount} lectures · '
                        '${describeSync(settings.catalogSyncedAt)}',
              ),
              trailing: c.catalog.isRefreshing
                  ? const SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : null,
              onTap: c.catalog.isRefreshing
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      messenger.showSnackBar(const SnackBar(
                        content: Text('Reading the source index. This takes a few minutes.'),
                      ));
                      final ok = await c.catalog.refreshFromSource();
                      if (ok) {
                        await settings.setCatalogSyncedAt(
                          DateTime.now().millisecondsSinceEpoch,
                        );
                      }
                      messenger.showSnackBar(SnackBar(
                        content: Text(ok
                            ? 'Index updated: ${c.catalog.lectureCount} lectures'
                            : c.catalog.errorMessage ?? 'Update failed'),
                      ));
                    },
            ),
            ListTile(
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('Clear listening history'),
              subtitle: const Text('Removes progress, statistics and streaks'),
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Clear listening history?'),
                    content: const Text(
                      'Your favourites, playlists, bookmarks and downloads are kept.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                );
                if (confirmed ?? false) {
                  await c.db.clearHistory();
                  await c.refreshLibraryState();
                }
              },
            ),
            const SectionHeader('About'),
            const _AboutSection(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Future<void> _pickGoal() async {
    await _pickFromList<int>(
      title: 'Daily hearing goal',
      options: const [0, 15, 30, 45, 60, 90],
      current: c.settings.goalMinutes,
      label: (v) => v == 0 ? 'No goal' : '$v minutes',
      onPick: (v) async {
        await c.settings.setGoalMinutes(v);
        await c.refreshLibraryState();
      },
    );
  }

  Future<void> _pickFromList<T>({
    required String title,
    required List<T> options,
    required T current,
    required String Function(T) label,
    required Future<void> Function(T) onPick,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(title, style: Theme.of(sheetContext).textTheme.titleSmall),
            ),
            RadioGroup<T>(
              groupValue: current,
              onChanged: (value) async {
                Navigator.pop(sheetContext);
                if (value != null) await onPick(value);
                if (mounted) setState(() {});
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in options)
                    RadioListTile<T>(
                      value: option,
                      title: Text(label(option)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Row(
            children: [
              const AppLogo(size: 56),
              Gaps.wM,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shravanam',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Version $kAppVersion',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'All audio in this app is streamed directly from ISKCON Desire Tree '
            '(audio.iskcondesiretree.com), which hosts these lectures of His Divine '
            'Grace A. C. Bhaktivedanta Swami Prabhupāda as a free service. Nothing is '
            'copied into this app: it only indexes what the site publishes, and files '
            'you download are fetched from that server for your own offline hearing.',
            style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'The lectures are the property of their respective rights holders, '
            'including the Bhaktivedanta Book Trust. This app is a personal listening '
            'companion and is not affiliated with, endorsed by, or operated by ISKCON '
            'Desire Tree or ISKCON.',
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.open_in_new),
          title: const Text('Visit the source library'),
          subtitle: const Text('audio.iskcondesiretree.com'),
          onTap: () => launchUrl(
            Uri.parse(Source.browseUrl),
            mode: LaunchMode.externalApplication,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.favorite_outline),
          title: const Text('Support ISKCON Desire Tree'),
          subtitle: const Text('The site is free and donation-supported'),
          onTap: () => launchUrl(
            Uri.parse('http://donate.iskcondesiretree.com/'),
            mode: LaunchMode.externalApplication,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Privacy'),
          subtitle: const Text('No account, no tracking, no ads'),
          onTap: () => showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Privacy'),
              content: const SingleChildScrollView(
                child: Text(kPrivacyPolicy, style: TextStyle(height: 1.5)),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('Open-source licences'),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'Shravanam',
            applicationVersion: kAppVersion,
            applicationIcon: const Padding(
              padding: EdgeInsets.all(12),
              child: AppLogo(size: 64),
            ),
          ),
        ),
      ],
    );
  }
}
