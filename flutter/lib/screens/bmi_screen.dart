import 'package:material_ui/material_ui.dart';

import '../main.dart';

/// BMI calculator, matching the presentation's mobile design.
class BmiScreen extends StatefulWidget {
  const BmiScreen({super.key});

  @override
  State<BmiScreen> createState() => _BmiScreenState();
}

class BmiResult {
  BmiResult(this.bmi, this.category, this.minWeight, this.maxWeight);
  final double bmi, minWeight, maxWeight;
  final String category;

  /// WHO adult categories; healthy range = BMI 18.5–24.9 at this height.
  static BmiResult calculate(double heightCm, double weightKg) {
    final m = heightCm / 100;
    final bmi = weightKg / (m * m);
    final category = bmi < 18.5
        ? 'Underweight'
        : bmi < 25
            ? 'Normal'
            : bmi < 30
                ? 'Overweight'
                : 'Obese';
    return BmiResult(bmi, category, 18.5 * m * m, 24.9 * m * m);
  }
}

class _BmiScreenState extends State<BmiScreen> {
  final _form = GlobalKey<FormState>();
  final _age = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  String _gender = 'Male';
  BmiResult? _result;

  String? _number(String? v, double min, double max) {
    final n = double.tryParse(v ?? '');
    return n == null || n < min || n > max ? 'Enter a value between ${min.toInt()} and ${max.toInt()}' : null;
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() => _result = BmiResult.calculate(double.parse(_height.text), double.parse(_weight.text)));
  }

  Color _categoryColor(String c) => switch (c) {
        'Normal' => AppColors.normal,
        'Underweight' || 'Overweight' => Colors.orange.shade800,
        _ => AppColors.abnormal,
      };

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final r = _result;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(children: [
                DropdownButtonFormField<String>(
                  initialValue: _gender,
                  items: const [
                    DropdownMenuItem(value: 'Male', child: Text('Male')),
                    DropdownMenuItem(value: 'Female', child: Text('Female')),
                  ],
                  onChanged: (v) => setState(() => _gender = v!),
                ),
                gap,
                TextFormField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'Age', suffixText: 'years'),
                  validator: (v) => _number(v, 2, 120),
                ),
                gap,
                TextFormField(
                  controller: _height,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(hintText: 'Height', suffixText: 'cm'),
                  validator: (v) => _number(v, 50, 250),
                ),
                gap,
                TextFormField(
                  controller: _weight,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(hintText: 'Weight', suffixText: 'kg'),
                  validator: (v) => _number(v, 10, 300),
                ),
                const SizedBox(height: 18),
                FilledButton(onPressed: _calculate, child: const Text('CALCULATE BMI')),
              ]),
            ),
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 20),
          Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                child: Column(children: [
                  Text('BMI: ${r.bmi.toStringAsFixed(1)} kg/m²', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Category: '),
                    TextSpan(text: r.category, style: TextStyle(color: _categoryColor(r.category), fontWeight: FontWeight.bold)),
                  ])),
                  const SizedBox(height: 6),
                  Text('Healthy Weight Range: ${r.minWeight.toStringAsFixed(1)} kg - ${r.maxWeight.toStringAsFixed(1)} kg'),
                  if (double.tryParse(_age.text) != null && double.parse(_age.text) < 20) ...[
                    const SizedBox(height: 8),
                    const Text('For children and teens, BMI should be compared with age- and sex-specific growth charts.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ]),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        const Card(
          child: ExpansionTile(
            title: Text('What is BMI?'),
            childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BMI (Body Mass Index) uses height and weight to estimate body fat. It is a quick screening tool, '
                  'not a diagnosis.'),
              SizedBox(height: 10),
              Text('BMI = weight (kg) / height (m)²', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 10),
              Text('• Underweight: below 18.5\n• Normal: 18.5 – 24.9\n• Overweight: 25 – 29.9\n• Obese: 30 or above'),
              SizedBox(height: 10),
              Text('A high BMI can indicate a higher risk of heart disease, diabetes and other conditions.'),
            ],
          ),
        ),
      ],
    );
  }
}
