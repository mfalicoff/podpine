import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences({Future<SharedPreferences>? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance() {
    unawaited(_load());
  }

  static const _themeModeKey = 'appearance.theme_mode';
  static const _powerSavingAudioKey = 'playback.power_saving_audio';

  /// Read once at launch: the audio player is built with it.
  static Future<bool> readPowerSavingAudio() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(
            _powerSavingAudioKey,
          ) ??
          true;
    } catch (_) {
      return true;
    }
  }

  final Future<SharedPreferences> _preferences;
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  bool _powerSavingAudio = true;

  /// Whether Android may hand playback to the audio chip (audio offload).
  /// A change applies at the next launch.
  bool get powerSavingAudio => _powerSavingAudio;

  Future<void> _load() async {
    try {
      final preferences = await _preferences;
      final powerSaving = preferences.getBool(_powerSavingAudioKey) ?? true;
      if (powerSaving != _powerSavingAudio) {
        _powerSavingAudio = powerSaving;
        notifyListeners();
      }
      final stored = preferences.getString(_themeModeKey);
      final mode = ThemeMode.values.where((value) => value.name == stored);
      if (mode.isNotEmpty && mode.first != _themeMode) {
        _themeMode = mode.first;
        notifyListeners();
      }
    } catch (_) {
      // System theme remains a safe default when preferences are unavailable.
    }
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    try {
      await (await _preferences).setString(_themeModeKey, value.name);
    } catch (_) {
      // The in-memory choice still applies for this session.
    }
  }

  Future<void> setPowerSavingAudio(bool value) async {
    if (_powerSavingAudio == value) return;
    _powerSavingAudio = value;
    notifyListeners();
    try {
      await (await _preferences).setBool(_powerSavingAudioKey, value);
    } catch (_) {
      // Not saved; the next launch keeps the old choice.
    }
  }

  static String _podcastFilterKey(int podcastId) =>
      'podcast.$podcastId.episode_filter';

  /// The episode filter last chosen on a podcast's page, by name.
  Future<String?> podcastEpisodeFilter(int podcastId) async {
    try {
      return (await _preferences).getString(_podcastFilterKey(podcastId));
    } catch (_) {
      return null;
    }
  }

  Future<void> setPodcastEpisodeFilter(int podcastId, String filter) async {
    try {
      await (await _preferences).setString(
        _podcastFilterKey(podcastId),
        filter,
      );
    } catch (_) {
      // The filter still applies while the page is open.
    }
  }
}
