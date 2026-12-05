import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'features/timetable/schedule_page.dart';

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static const _themeKey = 'campus_dark_mode';
  static final _light = campusTheme(Brightness.light);
  static final _dark = campusTheme(Brightness.dark);
  bool? _darkMode;

  @override
  void initState() {
    super.initState();
    _restoreTheme();
  }

  Future<void> _restoreTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_themeKey);
    if (mounted && _darkMode == null && saved != null) {
      setState(() => _darkMode = saved);
    }
  }

  Future<void> _toggleTheme() async {
    final next = !(_darkMode ?? false);
    setState(() => _darkMode = next);
    final prefs = await SharedPreferences.getInstance();
    if (_darkMode == next) await prefs.setBool(_themeKey, next);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '课程助手',
      theme: _light,
      darkTheme: _dark,
      themeMode: _darkMode == true ? ThemeMode.dark : ThemeMode.light,
      home: SchedulePage(onToggleTheme: _toggleTheme),
    );
  }
}
