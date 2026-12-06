import 'package:flutter/material.dart';

import 'screens/fonts_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/placeholder_screens.dart';

void main() {
  runApp(const CalligraphyApp());
}

class CalligraphyApp extends StatelessWidget {
  const CalligraphyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CalligraphyNotes',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.brown,
        useMaterial3: false,
      ),
      home: const AppShell(),
    );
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
