import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../main.dart';
import '../widgets/common.dart';
import '../widgets/line_chart.dart';

/// Health reports: one card per problem episode (what happened, when, readings, ECG, advice).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.active});
  final bool active;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<HealthReport>? _reports;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ReportsScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load(); // refresh each time the tab is opened
  }

  Future<void> _load() async {
    try {
      final reports = await Api.instance.getReports();
      if (mounted) {
        setState(() {
          _reports = reports;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.isUnauthorized) return handleApiError(context, e);
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports = _reports;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Health Reports', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Text('A short report is created automatically whenever something goes wrong.',
              style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          if (reports == null)
            Center(child: _error == null ? const CircularProgressIndicator() : Text(_error.toString()))
          else if (reports.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.check_circle, color: AppColors.normal),
                title: Text('No problems recorded'),
                subtitle: Text('Reports appear here automatically when a reading is abnormal.'),
              ),
            )
          else
            for (final r in reports) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ReportCard(report: r)),
          const SizedBox(height: 8),
          const Text('Reports come from sensor readings and a machine-learning model. They are not a medical diagnosis.',
              style: TextStyle(fontSize: 11, color: Colors.black45)),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});
  final HealthReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final when = r.occurrences > 1
        ? '${formatDateTime(r.startedAt)} → ${two(r.endedAt.hour)}:${two(r.endedAt.minute)} (${r.occurrences} readings)'
        : formatDateTime(r.startedAt);
    final hrOk = r.heartRate == null || (r.heartRate! >= 60 && r.heartRate! <= 100);
    final spo2Ok = r.spo2 == null || r.spo2! >= 95;
    final tempOk = r.temperature == null || (r.temperature! >= 36.1 && r.temperature! <= 37.2);
    final ecgOk = !RegExp('Ectopic|Fusion|No heartbeat|Error').hasMatch(r.ecgClass ?? '');

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.abnormal, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.abnormal),
            const SizedBox(width: 6),
            Text('Report #${r.id}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.abnormal, fontSize: 16)),
          ]),
          const SizedBox(height: 4),
          Text(when, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (r.deviceKey != null)
            Text('Device: ${r.deviceName ?? r.deviceKey} (${r.deviceKey})', style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 10),
          const Text('What happened', style: TextStyle(fontWeight: FontWeight.w600)),
          for (final p in r.problems)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('•  '),
                Expanded(child: Text(p)),
              ]),
            ),
          const SizedBox(height: 10),
          const Text('Readings at that time', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Value('Heart rate', r.heartRate == null ? '--' : '${r.heartRate!.round()} BPM', hrOk),
            _Value('SpO₂', r.spo2 == null ? '--' : '${r.spo2!.round()}%', spo2Ok),
            _Value('Temperature', r.temperature == null ? '--' : '${r.temperature!.toStringAsFixed(1)} °C', tempOk),
            _Value('ECG', r.ecgClass ?? '--', ecgOk),
          ]),
          if (r.ecg.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('ECG at that time', style: TextStyle(fontWeight: FontWeight.w600)),
            LineChart(series: [ChartSeries('ECG', r.ecg, AppColors.abnormal)], showLegend: false, height: 90),
          ],
          if (r.advice != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(8)),
              child: Text(r.advice!, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ]),
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.label, this.value, this.ok);
  final String label, value;
  final bool ok;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
          Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: ok ? Colors.black87 : AppColors.abnormal)),
        ]),
      );
}
