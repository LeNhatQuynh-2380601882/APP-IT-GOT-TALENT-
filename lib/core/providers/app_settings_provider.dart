import 'package:flutter/material.dart';

import '../database/database_helper.dart';

enum AppLanguage {
  vi('vi', 'Tiếng Việt', 'VI'),
  en('en', 'English', 'EN');

  const AppLanguage(this.code, this.displayName, this.shortLabel);

  final String code;
  final String displayName;
  final String shortLabel;
}

typedef SettingReader = Future<String?> Function(String key);
typedef SettingWriter = Future<void> Function(String key, String value);

/// Quản lý trạng thái toàn cục bằng Provider:
/// - Chế độ sáng / tối (`ThemeMode`) — lưu bền vững vào SQLite.
/// - Đa ngôn ngữ Việt / Anh (`AppLanguage`) — lưu bền vững vào SQLite.
class AppSettingsProvider extends ChangeNotifier {
  AppSettingsProvider({
    SettingReader? reader,
    SettingWriter? writer,
  })  : _reader = reader ?? DatabaseHelper.instance.getSetting,
        _writer = writer ?? DatabaseHelper.instance.setSetting;

  static const String _keyTheme = 'theme_mode';
  static const String _keyLanguage = 'app_language';

  final SettingReader _reader;
  final SettingWriter _writer;

  ThemeMode _themeMode = ThemeMode.light;
  AppLanguage _language = AppLanguage.vi;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  AppLanguage get language => _language;
  bool get isEnglish => _language == AppLanguage.en;

  Future<void> loadFromStorage() async {
    try {
      final savedTheme = await _reader(_keyTheme);
      final savedLang = await _reader(_keyLanguage);
      var changed = false;

      if (savedTheme == 'dark' && _themeMode != ThemeMode.dark) {
        _themeMode = ThemeMode.dark;
        changed = true;
      } else if (savedTheme == 'light' && _themeMode != ThemeMode.light) {
        _themeMode = ThemeMode.light;
        changed = true;
      }

      if (savedLang == 'en' && _language != AppLanguage.en) {
        _language = AppLanguage.en;
        changed = true;
      } else if (savedLang == 'vi' && _language != AppLanguage.vi) {
        _language = AppLanguage.vi;
        changed = true;
      }

      if (changed) notifyListeners();
    } catch (e) {
      debugPrint('Đọc cài đặt giao diện/ngôn ngữ thất bại: $e');
    }
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _persist(_keyTheme, mode == ThemeMode.dark ? 'dark' : 'light');
  }

  void toggleTheme() {
    setThemeMode(
      _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }

  void setLanguage(AppLanguage lang) {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
    _persist(_keyLanguage, lang.code);
  }

  void toggleLanguage() {
    setLanguage(
      _language == AppLanguage.vi ? AppLanguage.en : AppLanguage.vi,
    );
  }

  Future<void> _persist(String key, String value) async {
    try {
      await _writer(key, value);
    } catch (e) {
      debugPrint('Lưu cài đặt $key thất bại: $e');
    }
  }
}
