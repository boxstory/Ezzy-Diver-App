import 'package:flutter/material.dart';

const ezzyYellow = Color(0xFFF5D64C);
const ezzyYellowDark = Color(0xFFE0C13B);

final ezzyTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: ezzyYellow, primary: ezzyYellow, onPrimary: Colors.black),
  scaffoldBackgroundColor: const Color(0xFFF3F4F6),
  appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Colors.black87, elevation: 1),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(backgroundColor: ezzyYellow, foregroundColor: Colors.black),
  ),
);
