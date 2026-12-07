import 'package:flutter/material.dart';

import 'custom_font_store.dart';
import 'custom_poem_store.dart';
import 'draft_store.dart';
import 'models.dart';
import 'screens/fonts_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/settings_screen.dart';
import 'settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await settings.load();
  await draftStore.load();
  await customFontStore.load();
  await customPoemStore.load();
  runApp(const CalligraphyApp());
}

class CalligraphyApp extends StatelessWidget {
  const CalligraphyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          title: 'CalligraphyNotes',
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          themeMode: _materialThemeMode(settings.themeMode),
          home: child,
        );
      },
      child: const AppShell(),
    );
  }

  static ThemeData _buildTheme(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    return ThemeData(
      primarySwatch: Colors.brown,
      brightness: brightness,
      useMaterial3: false,
      scaffoldBackgroundColor:
          dark ? const Color(0xFF171310) : const Color(0xFFFAF6EE),
      cardColor: dark ? const Color(0xFF241E19) : Colors.white,
    );
  }

  static ThemeMode _materialThemeMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const List<BottomNavigationBarItem> _tabs =
      <BottomNavigationBarItem>[
    BottomNavigationBarItem(icon: Icon(Icons.home), label: '首页'),
    BottomNavigationBarItem(icon: Icon(Icons.auto_stories), label: '文库'),
    BottomNavigationBarItem(icon: Icon(Icons.brush), label: '字体'),
    BottomNavigationBarItem(icon: Icon(Icons.image), label: '作品'),
    BottomNavigationBarItem(icon: Icon(Icons.settings), label: '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const <Widget>[
          // 状态栏留白，避免内容顶入系统栏
          SafeArea(
            bottom: false,
            child: HomeScreen(),
          ),
          SafeArea(
            bottom: false,
            child: LibraryScreen(),
          ),
          SafeArea(
            bottom: false,
            child: FontsScreen(),
          ),
          SafeArea(child: HistoryScreen()),
          SafeArea(child: SettingsScreen()),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        type: BottomNavigationBarType.fixed,
        items: _tabs,
        onTap: (int index) => setState(() => _index = index),
      ),
    );
  }
}
