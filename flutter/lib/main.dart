import 'package:material_ui/material_ui.dart';

import 'screens/welcome_screen.dart';

/// Colors taken from the presentation's mobile screens.
class AppColors {
  static const primary = Color(0xFF1565C0); // app bar / buttons (BMI screen)
  static const welcomeBackground = Color(0xFFA9DCE6); // welcome screen
  static const iconBlue = Color(0xFF1E88E5);
  static const normal = Color(0xFF2E7D32);
  static const abnormal = Color(0xFFC62828);
  static const background = Color(0xFFF4F5FA);
}

void main() => runApp(const HealthXApp());

class HealthXApp extends StatelessWidget {
  const HealthXApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary, primary: AppColors.primary);
    return MaterialApp(
      title: 'HealthX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
          ),
        ),
        cardTheme: const CardThemeData(color: Colors.white, elevation: 2, margin: EdgeInsets.zero),
      ),
      home: const WelcomeScreen(),
    );
  }
}
