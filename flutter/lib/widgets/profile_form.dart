import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Holds the controllers for the user fields shared by Register and Edit Profile.
class ProfileFormData {
  ProfileFormData([Map<String, dynamic>? user]) {
    String s(String k) => user?[k]?.toString() ?? '';
    firstName.text = s('first_name');
    lastName.text = s('last_name');
    email.text = s('email');
    phone.text = s('phone');
    address.text = s('address');
    height.text = s('height_cm');
    weight.text = s('weight_kg');
    dateOfBirth = DateTime.tryParse(s('date_of_birth'));
    gender = user?['gender'] as String?;
  }

  final firstName = TextEditingController();
  final lastName = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final height = TextEditingController();
  final weight = TextEditingController();
  DateTime? dateOfBirth;
  String? gender;

  String get dateText =>
      dateOfBirth == null ? '' : '${dateOfBirth!.year}-${two(dateOfBirth!.month)}-${two(dateOfBirth!.day)}';

  double? get bmi {
    final h = double.tryParse(height.text), w = double.tryParse(weight.text);
    if (h == null || w == null || h <= 0 || w <= 0) return null;
    return w / ((h / 100) * (h / 100));
  }

  Map<String, dynamic> toJson() => {
        'first_name': firstName.text.trim(),
        'last_name': lastName.text.trim(),
        'email': email.text.trim(),
        'phone': phone.text.trim(),
        'address': address.text.trim(),
        'height_cm': double.tryParse(height.text),
        'weight_kg': double.tryParse(weight.text),
        'date_of_birth': dateText,
        'gender': gender,
      };
}

String? _required(String? v) => v == null || v.trim().isEmpty ? 'Required' : null;
String? _positive(String? v) {
  final n = double.tryParse(v ?? '');
  return n == null || n <= 0 ? 'Must be above 0' : null;
}

/// The personal-information and health-metric fields.
class ProfileFields extends StatefulWidget {
  const ProfileFields({super.key, required this.data});
  final ProfileFormData data;

  @override
  State<ProfileFields> createState() => _ProfileFieldsState();
}

class _ProfileFieldsState extends State<ProfileFields> {
  ProfileFormData get d => widget.data;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: d.dateOfBirth ?? DateTime(now.year - 25),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null) setState(() => d.dateOfBirth = picked);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    return Column(
      children: [
        Row(children: [
          Expanded(child: TextFormField(controller: d.firstName, decoration: const InputDecoration(labelText: 'First Name *'), validator: _required)),
          const SizedBox(width: 12),
          Expanded(child: TextFormField(controller: d.lastName, decoration: const InputDecoration(labelText: 'Last Name *'), validator: _required)),
        ]),
        gap,
        FormField<DateTime>(
          validator: (_) {
            if (d.dateOfBirth == null) return 'Required';
            final age = DateTime.now().difference(d.dateOfBirth!).inDays / 365.25;
            return age < 13 ? 'You must be at least 13 years old' : null;
          },
          builder: (field) => InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Date of Birth *',
                suffixIcon: const Icon(Icons.calendar_today_outlined),
                errorText: field.errorText,
              ),
              child: Text(d.dateText.isEmpty ? 'Select date' : d.dateText),
            ),
          ),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: d.gender,
          decoration: const InputDecoration(labelText: 'Gender *'),
          items: const [
            DropdownMenuItem(value: 'Male', child: Text('Male')),
            DropdownMenuItem(value: 'Female', child: Text('Female')),
          ],
          onChanged: (v) => d.gender = v,
          validator: (v) => v == null ? 'Required' : null,
        ),
        gap,
        Row(children: [
          Expanded(
            child: TextFormField(
              controller: d.height,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Height *', suffixText: 'cm'),
              validator: _positive,
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: d.weight,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Weight *', suffixText: 'kg'),
              validator: _positive,
              onChanged: (_) => setState(() {}),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Text('Your BMI: ${formatNumber(d.bmi, digits: 1)}', style: const TextStyle(color: Colors.black54)),
        ),
        gap,
        TextFormField(
          controller: d.email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email Address *'),
          validator: (v) => v == null || !v.contains('@') ? 'Enter a valid email' : null,
        ),
        gap,
        TextFormField(controller: d.phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number')),
        gap,
        TextFormField(controller: d.address, maxLines: 2, decoration: const InputDecoration(labelText: 'Address')),
      ],
    );
  }
}
