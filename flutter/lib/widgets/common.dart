import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../screens/welcome_screen.dart';

/// "Health Monitoring System" title with a stethoscope icon, as in the presentation.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key});

  @override
  Widget build(BuildContext context) => const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Health Monitoring System'),
          SizedBox(width: 6),
          Icon(Icons.medical_services_outlined, size: 20),
        ],
      );
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(error.toString()), backgroundColor: Colors.red.shade700),
  );
}

/// Sends the user back to the welcome screen when the session has expired.
void handleApiError(BuildContext context, Object error) {
  if (error is ApiException && error.isUnauthorized) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
    return;
  }
  showError(context, error);
}

String two(int n) => n.toString().padLeft(2, '0');
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String formatDateTime(DateTime? t) =>
    t == null ? '--' : '${_months[t.month - 1]} ${t.day}, ${two(t.hour)}:${two(t.minute)}';

String formatNumber(double? v, {int digits = 0}) => v == null ? '--' : v.toStringAsFixed(digits);

/// White card with a title row, used across the dashboard and profile.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.icon, this.trailing});
  final String title;
  final IconData? icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (icon != null) ...[Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8)],
                Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                ?trailing,
              ]),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      );
}
