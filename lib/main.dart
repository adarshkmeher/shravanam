import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'audio/audio_handler.dart';
import 'core/lecture_links.dart';
import 'data/app_controller.dart';
import 'data/catalog.dart';
import 'data/database.dart';
import 'data/download_manager.dart';
import 'data/settings.dart';
import 'ui/browse_screen.dart';
import 'ui/home_screen.dart';
import 'ui/library_screen.dart';
import 'ui/player_screen.dart';
import 'ui/search_screen.dart';
import 'ui/stats_settings_screens.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Only what the first frame needs is awaited here; the index and downloads
  // load immediately afterwards so startup stays fast.
  final settings = await SettingsStore.load();
  final db = await AppDatabase.open();

  final handler = await AudioService.init(
    builder: LectureAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.shravanam.app.audio',
      androidNotificationChannelName: 'Lecture playback',
      androidNotificationChannelDescription:
          'Controls for the lecture you are hearing',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: true,
      androidNotificationIcon: 'drawable/ic_stat_hearing',
      fastForwardInterval: Duration(seconds: 30),
      rewindInterval: Duration(seconds: 15),
    ),
  );

  final catalog = CatalogRepository(db: db);
  final downloads = DownloadManager(db: db, settings: settings);
  final controller = AppController(
    db: db,
    catalog: catalog,
    settings: settings,
    downloads: downloads,
    handler: handler,
  );

  final ready = Completer<void>();
  runApp(ShravanamApp(controller: controller, ready: ready.future));

  unawaited(() async {
    try {
      await catalog.load();
      await downloads.load();
      await controller.init();
      ready.complete();
    } catch (error, stack) {
      ready.completeError(error, stack);
      return;
    }
    await Reminders.instance.configure(settings);
  }());
}

class ShravanamApp extends StatefulWidget {
  const ShravanamApp({super.key, required this.controller, this.ready});

  final Future<void>? ready;

  final AppController controller;

  @override
  State<ShravanamApp> createState() => _ShravanamAppState();
}

class _ShravanamAppState extends State<ShravanamApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Persist the exact position whenever the app leaves the foreground, so it
    // survives being swiped away or killed by the system.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      unawaited(widget.controller.flush());
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.controller.refreshLibraryState());
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.controller.settings;
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MaterialApp(
        title: 'Shravanam',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: switch (settings.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        builder: (context, child) {
          final media = MediaQuery.of(context);
          // Respect the system font scale, then apply the user's own factor.
          final scale = media.textScaler.scale(1.0) * settings.textScale;
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(scale.clamp(0.85, 2.0)),
            ),
            child: child!,
          );
        },
        home: AppShell(controller: widget.controller, ready: widget.ready),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller, this.ready});

  final Future<void>? ready;

  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _linksReady = false;
  bool _openingLink = false;
  String? _pendingLink;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.snack.addListener(_showSnack);
    LectureLinks.channel.setMethodCallHandler((call) async {
      if (call.method == 'linkAvailable') await _takeLink();
    });
    unawaited(_takeLink());
    unawaited(_waitForStartup());
  }

  @override
  void dispose() {
    LectureLinks.channel.setMethodCallHandler(null);
    c.snack.removeListener(_showSnack);
    super.dispose();
  }

  Future<void> _waitForStartup() async {
    try {
      await widget.ready;
      // Navigation requires the first MaterialApp frame to have completed.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      _linksReady = true;
      await _openPendingLink();
    } catch (_) {
      if (mounted) c.snack.value = 'Unable to load the library. Please reopen Shravanam.';
    }
  }

  Future<void> _takeLink() async {
    try {
      final value = await LectureLinks.channel.invokeMethod<String>('takeLink');
      if (!mounted || value == null) return;
      _pendingLink = value;
      await _openPendingLink();
    } catch (_) {
      // No Android channel in desktop/widget tests.
    }
  }

  Future<void> _openPendingLink() async {
    if (!_linksReady || _openingLink || !mounted) return;
    _openingLink = true;
    try {
      while (_pendingLink != null && mounted) {
        final path = LectureLinks.parse(_pendingLink!);
        _pendingLink = null;
        final lecture = path == null ? null : c.catalog.lecture(path);
        if (lecture == null) {
          c.snack.value = 'This shared lecture is not available in your library.';
          continue;
        }
        try {
          await c.play(lecture);
          if (!mounted) return;
          if (c.current?.path == path) {
            Navigator.of(context).popUntil((route) => route.isFirst);
            _openPlayer();
          }
        } catch (_) {
          if (mounted) c.snack.value = 'Unable to open this lecture. Please try again.';
        }
      }
    } finally {
      _openingLink = false;
    }
  }

  void _showSnack() {
    final message = c.snack.value;
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
    c.snack.value = null;
  }

  void _openPlayer() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => PlayerScreen(controller: c),
    ));
  }

  void _openSearch() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => SearchScreen(controller: c, onOpenPlayer: _openPlayer),
    ));
  }

  void _openStats() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => StatsScreen(controller: c),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([c, c.catalog]),
      builder: (context, _) {
        if (c.catalog.status == CatalogStatus.loading && c.catalog.isEmpty) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppLogo(size: 96),
                  SizedBox(height: 32),
                  SizedBox(
                    width: 120,
                    child: LinearProgressIndicator(),
                  ),
                ],
              ),
            ),
          );
        }

        final screens = [
          HomeScreen(
            controller: c,
            onOpenSearch: _openSearch,
            onOpenBrowse: () => setState(() => _index = 1),
            onOpenLibrary: () => setState(() => _index = 2),
            onOpenPlayer: _openPlayer,
            onOpenStats: _openStats,
          ),
          BrowseScreen(
            controller: c,
            onOpenPlayer: _openPlayer,
            onOpenSearch: _openSearch,
          ),
          LibraryScreen(controller: c, onOpenPlayer: _openPlayer),
          SettingsScreen(controller: c),
        ];

        return Scaffold(
          body: IndexedStack(index: _index, children: screens),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MiniPlayer(controller: c, onOpen: _openPlayer),
              NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.explore_outlined),
                    selectedIcon: Icon(Icons.explore),
                    label: 'Browse',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bookmarks_outlined),
                    selectedIcon: Icon(Icons.bookmarks),
                    label: 'Library',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings),
                    label: 'Settings',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Optional daily reminder. Nothing is scheduled unless the user turns it on,
/// and the wording never scolds a missed day.
class Reminders {
  Reminders._();
  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _ensureReady() async {
    if (_ready) return;
    tz.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_hearing'),
      ),
    );
    _ready = true;
  }

  Future<void> configure(SettingsStore settings) async {
    try {
      await _ensureReady();
      settings.addListener(() => unawaited(_apply(settings)));
      await _apply(settings);
    } catch (_) {
      // Reminders are a convenience; they must never break startup.
    }
  }

  Future<void> _apply(SettingsStore settings) async {
    try {
      await _ensureReady();
      await _plugin.cancelAll();
      if (!settings.reminderEnabled) return;

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();

      final now = tz.TZDateTime.now(tz.local);
      var when = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        settings.reminderHour,
        settings.reminderMinute,
      );
      if (!when.isAfter(now)) when = when.add(const Duration(days: 1));

      await _plugin.zonedSchedule(
        id: 1,
        title: 'Your hearing time',
        body: 'A few minutes of hearing, whenever you are ready.',
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'com.shravanam.app.reminder',
            'Daily reminder',
            channelDescription: 'An optional daily nudge to hear',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: '@drawable/ic_stat_hearing',
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Scheduling is best-effort.
    }
  }
}

