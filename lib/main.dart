import 'package:flutter/material.dart';

import 'features/door_sign/door_sign_screen.dart';
import 'features/door_sign/home_widget/door_sign_home_screen.dart';
import 'features/door_sign/home_widget/door_sign_widget_sync.dart';

void main() {
  runApp(DoorSignApp(sync: DoorSignWidgetSync()));
}

class DoorSignApp extends StatelessWidget {
  const DoorSignApp({
    super.key,
    required this.sync,
    this.homeScreen = const DoorSignHomeScreen(),
  });

  final DoorSignWidgetSync sync;
  final DoorSignHomeScreen homeScreen;

  static const _seed = Color(0xFF1E7A46);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Door sign',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: .fromSeed(seedColor: _seed)),
      darkTheme: ThemeData(
        colorScheme: .fromSeed(seedColor: _seed, brightness: .dark),
      ),
      home: DoorSignScreen(sync: sync, homeScreen: homeScreen),
    );
  }
}
