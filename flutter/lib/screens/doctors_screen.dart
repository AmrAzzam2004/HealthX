import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../main.dart';
import '../widgets/common.dart';

/// My Doctors: find a doctor by name and give them access to your reports, or remove it.
class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  final _query = TextEditingController();
  List<Doctor>? _mine;
  List<Doctor>? _results;
  String? _searchMessage;

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  Future<void> _loadMine() async {
    try {
      final mine = await Api.instance.getMyDoctors();
      if (mounted) setState(() => _mine = mine);
    } catch (e) {
      if (mounted) handleApiError(context, e);
    }
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    try {
      final results = await Api.instance.searchDoctors(_query.text.trim());
      if (mounted) {
        setState(() {
          _results = results;
          _searchMessage = results.isEmpty
              ? 'No doctor found with that name. Ask your doctor to create an account in the HealthX doctor portal.'
              : null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 400) {
        setState(() {
          _results = [];
          _searchMessage = e.message;
        });
      } else {
        handleApiError(context, e);
      }
    }
  }

  Future<bool> _confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes')),
          ],
        ),
      ) ==
      true;

  Future<void> _give(Doctor d) async {
    if (!await _confirm('Give access?', '${d.name} will be able to see your name, age, gender and health reports.')) return;
    try {
      final mine = await Api.instance.giveDoctorAccess(d.id);
      if (!mounted) return;
      setState(() => _mine = mine);
      if (_results != null) await _search();
    } catch (e) {
      if (mounted) handleApiError(context, e);
    }
  }

  Future<void> _remove(Doctor d) async {
    if (!await _confirm('Remove access?', '${d.name} will no longer see your reports.')) return;
    try {
      await Api.instance.removeDoctorAccess(d.id);
      await _loadMine();
      if (_results != null && _query.text.trim().length >= 2) await _search();
    } catch (e) {
      if (mounted) handleApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    return Scaffold(
      appBar: AppBar(title: const Text('My Doctors')),
      body: RefreshIndicator(
        onRefresh: _loadMine,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Find your doctor by name and give them access to your health reports.',
                style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Doctors with access',
              icon: Icons.verified_user_outlined,
              child: mine == null
                  ? const Center(child: CircularProgressIndicator())
                  : mine.isEmpty
                      ? const Text('No doctor has access yet. Search for your doctor below.')
                      : Column(children: [
                          for (final d in mine)
                            _DoctorTile(
                              doctor: d,
                              trailing: TextButton.icon(
                                onPressed: () => _remove(d),
                                icon: const Icon(Icons.person_remove_outlined, size: 18),
                                label: const Text('Remove'),
                                style: TextButton.styleFrom(foregroundColor: AppColors.abnormal),
                              ),
                            ),
                        ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Find a doctor',
              icon: Icons.search,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    labelText: "Doctor's name",
                    hintText: 'e.g. Ahmed',
                    suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search),
                  ),
                ),
                if (_searchMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(_searchMessage!, style: const TextStyle(color: Colors.black54)),
                ],
                for (final d in _results ?? <Doctor>[])
                  _DoctorTile(
                    doctor: d,
                    trailing: d.hasAccess
                        ? const Text('Has access', style: TextStyle(color: AppColors.normal, fontWeight: FontWeight.bold))
                        : FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                            onPressed: () => _give(d),
                            child: const Text('Give access'),
                          ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            const Text(
              'A doctor sees only your name, age, gender and health reports, and only after you give access. '
              'You can remove access at any time.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoctorTile extends StatelessWidget {
  const _DoctorTile({required this.doctor, required this.trailing});
  final Doctor doctor;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final info = [doctor.specialization, ?doctor.hospital].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        Icon(Icons.medical_information_outlined, size: 30, color: doctor.hasAccess ? AppColors.normal : AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doctor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(info, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ]),
        ),
        trailing,
      ]),
    );
  }
}
