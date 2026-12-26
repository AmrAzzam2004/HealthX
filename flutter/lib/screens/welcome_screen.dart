import 'package:material_ui/material_ui.dart';

import '../main.dart';
import 'login_screen.dart';
import 'register_screen.dart';

/// First screen, as designed in the presentation: light-blue background,
/// "HealthX" title, six health icons and Sign Up / Log In buttons.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const _icons = [
    Icons.thermostat,
    Icons.medical_services_outlined,
    Icons.vaccines_outlined,
    Icons.monitor_heart_outlined,
    Icons.medication_outlined,
    Icons.water_drop_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final buttonStyle = OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: Colors.black87,
      side: BorderSide.none,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
    );
    return Scaffold(
      backgroundColor: AppColors.welcomeBackground,
      body: SafeArea(
        // Scrolls only when the screen is too short (landscape / small phones).
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 64),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const SizedBox(height: 24),
                    const Text('HealthX', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 6),
                    const Text('Precision in every beat', style: TextStyle(color: Colors.black54)),
                    const Spacer(),
                    const SizedBox(height: 32),
                    for (final row in [_icons.sublist(0, 3), _icons.sublist(3)])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [for (final icon in row) Icon(icon, size: 64, color: AppColors.iconBlue)],
                        ),
                      ),
                    const SizedBox(height: 32),
                    const Spacer(),
                    OutlinedButton(
                      style: buttonStyle,
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                      child: const Text('Sign Up'),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton(
                      style: buttonStyle,
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                      child: const Text('Log In'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
