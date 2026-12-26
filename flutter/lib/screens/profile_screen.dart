import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../widgets/common.dart';
import 'doctors_screen.dart';
import 'edit_profile_screen.dart';
import 'welcome_screen.dart';

/// Profile page, styled like the website's profile (gradient header, info sections).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _user;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final user = await Api.instance.getProfile();
      if (mounted) {
        setState(() {
          _user = user;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.isUnauthorized) return handleApiError(context, e);
      setState(() => _error = e);
    }
  }

  Future<void> _edit() async {
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user!)),
    );
    if (updated != null) setState(() => _user = updated);
  }

  Future<void> _logout() async {
    try {
      await Api.instance.logout();
    } catch (_) {
      // logging out locally is enough if the server can't be reached
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;
    if (u == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ]),
      );
    }
    final name = '${u['first_name']} ${u['last_name']}';
    String v(String k, [String suffix = '']) => u[k] == null || u[k].toString().isEmpty ? '--' : '${u[k]}$suffix';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF4338CA)]),
            ),
            child: Row(children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: Colors.white,
                child: CircleAvatar(
                  radius: 31,
                  backgroundColor: const Color(0xFF3730A3),
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 26, color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 20, color: Colors.white, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.email, size: 14, color: Colors.white70),
                    const SizedBox(width: 6),
                    Flexible(child: Text(v('email'), style: const TextStyle(color: Colors.white70), overflow: TextOverflow.ellipsis)),
                  ]),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Personal Information',
            icon: Icons.info,
            child: Column(children: [
              _InfoRow('Full Name', name),
              _InfoRow('Date of Birth', v('date_of_birth')),
              _InfoRow('Gender', v('gender')),
              _InfoRow('Phone Number', v('phone')),
              _InfoRow('Address', v('address')),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Health Metrics',
            icon: Icons.favorite,
            child: Column(children: [
              _InfoRow('Height', v('height_cm', ' cm')),
              _InfoRow('Weight', v('weight_kg', ' kg')),
              _InfoRow('BMI', v('bmi')),
            ]),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.edit), label: const Text('EDIT PROFILE')),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DoctorsScreen())),
            icon: const Icon(Icons.medical_information_outlined),
            label: const Text('MY DOCTORS'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('LOG OUT'),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
