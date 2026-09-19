import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences. Kept deliberately small and synchronous to read, so the
/// first frame never waits on I/O beyond one `SharedPreferences` load.
class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsStore> load() async =>
      SettingsStore._(await SharedPreferences.getInstance());

  static const _kGoalMinutes = 'goal_minutes';
  static const _kStreakEnabled = 'streak_enabled';
  static const _kSpeed = 'playback_speed';
  static const _kSkipForward = 'skip_forward';
  static const _kSkipBack = 'skip_back';
  static const _kWifiOnly = 'downloads_wifi_only';
  static const _kReminderEnabled = 'reminder_enabled';
  static const _kReminderHour = 'reminder_hour';
  static const _kReminderMinute = 'reminder_minute';
  static const _kThemeMode = 'theme_mode';
  static const _kTextScale = 'text_scale';
  static const _kLastPlayed = 'last_played_path';
  static const _kCatalogSyncedAt = 'catalog_synced_at';
  static const _kCatalogVersion = 'catalog_version';
  static const _kAutoPlayNext = 'auto_play_next';

  /// Daily hearing goal in minutes. 0 means "no goal".
  int get goalMinutes => _prefs.getInt(_kGoalMinutes) ?? 30;
  int get goalMs => goalMinutes * 60000;
  Future<void> setGoalMinutes(int v) => _set(_kGoalMinutes, v);

  bool get streakEnabled => _prefs.getBool(_kStreakEnabled) ?? true;
  Future<void> setStreakEnabled(bool v) => _set(_kStreakEnabled, v);

  double get speed => _prefs.getDouble(_kSpeed) ?? 1.0;
  Future<void> setSpeed(double v) => _set(_kSpeed, v);

  int get skipForward => _prefs.getInt(_kSkipForward) ?? 30;
  Future<void> setSkipForward(int v) => _set(_kSkipForward, v);

  int get skipBack => _prefs.getInt(_kSkipBack) ?? 15;
  Future<void> setSkipBack(int v) => _set(_kSkipBack, v);

  bool get wifiOnlyDownloads => _prefs.getBool(_kWifiOnly) ?? true;
  Future<void> setWifiOnlyDownloads(bool v) => _set(_kWifiOnly, v);

  bool get autoPlayNext => _prefs.getBool(_kAutoPlayNext) ?? true;
  Future<void> setAutoPlayNext(bool v) => _set(_kAutoPlayNext, v);

  bool get reminderEnabled => _prefs.getBool(_kReminderEnabled) ?? false;
  Future<void> setReminderEnabled(bool v) => _set(_kReminderEnabled, v);

  int get reminderHour => _prefs.getInt(_kReminderHour) ?? 6;
  int get reminderMinute => _prefs.getInt(_kReminderMinute) ?? 30;
  Future<void> setReminderTime(int hour, int minute) async {
    await _prefs.setInt(_kReminderHour, hour);
    await _prefs.setInt(_kReminderMinute, minute);
    notifyListeners();
  }

  /// 'system' | 'light' | 'dark'
  String get themeMode => _prefs.getString(_kThemeMode) ?? 'system';
  Future<void> setThemeMode(String v) => _set(_kThemeMode, v);

  double get textScale => _prefs.getDouble(_kTextScale) ?? 1.0;
  Future<void> setTextScale(double v) => _set(_kTextScale, v);

  String? get lastPlayedPath => _prefs.getString(_kLastPlayed);
  Future<void> setLastPlayedPath(String? v) async {
    if (v == null) {
      await _prefs.remove(_kLastPlayed);
    } else {
      await _prefs.setString(_kLastPlayed, v);
    }
  }

  int get catalogSyncedAt => _prefs.getInt(_kCatalogSyncedAt) ?? 0;
  Future<void> setCatalogSyncedAt(int v) => _set(_kCatalogSyncedAt, v);

  int get catalogVersion => _prefs.getInt(_kCatalogVersion) ?? 0;
  Future<void> setCatalogVersion(int v) => _set(_kCatalogVersion, v);

  Future<void> _set(String key, Object value) async {
    if (value is int) await _prefs.setInt(key, value);
    if (value is bool) await _prefs.setBool(key, value);
    if (value is double) await _prefs.setDouble(key, value);
    if (value is String) await _prefs.setString(key, value);
    notifyListeners();
  }
}
