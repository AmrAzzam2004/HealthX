import 'package:flutter_test/flutter_test.dart';
import 'package:healthx/main.dart';
import 'package:healthx/screens/bmi_screen.dart';

void main() {
  testWidgets('welcome screen shows title and buttons', (tester) async {
    await tester.pumpWidget(const HealthXApp());
    expect(find.text('HealthX'), findsOneWidget);
    expect(find.text('Sign Up'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);
  });

  test('BMI matches the presentation examples', () {
    final a = BmiResult.calculate(170, 70); // presentation: 24.2, Normal, 53.5 - 72.0 kg
    expect(a.bmi.toStringAsFixed(1), '24.2');
    expect(a.category, 'Normal');
    expect(a.minWeight.toStringAsFixed(1), '53.5');
    expect(a.maxWeight.toStringAsFixed(1), '72.0');
    final b = BmiResult.calculate(157, 70); // presentation: 28.4, Overweight, 45.6 - 61.4 kg
    expect(b.bmi.toStringAsFixed(1), '28.4');
    expect(b.category, 'Overweight');
    expect(b.minWeight.toStringAsFixed(1), '45.6');
    expect(b.maxWeight.toStringAsFixed(1), '61.4');
  });
}
