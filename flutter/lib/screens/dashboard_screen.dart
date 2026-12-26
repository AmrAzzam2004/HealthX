import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../main.dart';
import '../widgets/common.dart';
import '../widgets/line_chart.dart';

/// Live vitals, refreshed every 5 seconds while the tab is visible (same as the website).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.active});
  final bool active;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardData? _data;
  Object? _error;
  DateTime? _updated;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _syncTimer();
  }

  @override
  void didUpdateWidget(DashboardScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      _syncTimer();
      if (widget.active) _refresh();
    }
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = widget.active ? Timer.periodic(const Duration(seconds: 5), (_) => _refresh()) : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final data = await Api.instance.getDashboard();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
          _updated = DateTime.now();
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
    final d = _data;
    if (d == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _refresh, child: const Text('Retry')),
                ]),
              ),
      );
    }
    final ecgNormal = d.ecgStatus == 'Normal';
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hello, ${Api.instance.currentUser?['name'] ?? ''}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text(_error != null ? 'Offline – showing last data' : 'Last update: ${formatDateTime(_updated)}',
              style: TextStyle(color: _error != null ? AppColors.abnormal : Colors.black54, fontSize: 12)),
          const SizedBox(height: 12),
          if (d.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No readings yet. Connect the HealthX device and start scripts/read_serial.py with your user ID.'),
              ),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.6,
            children: [
              _VitalCard('Heart Rate', formatNumber(d.heartRate), 'BPM', Icons.favorite, Colors.red),
              _VitalCard('SpO₂', formatNumber(d.spo2), '%', Icons.water_drop, Colors.blue),
              _VitalCard('Temperature', formatNumber(d.temperature, digits: 1), '°C', Icons.thermostat, Colors.orange),
              _VitalCard('ECG Status', d.ecgStatus ?? '--', d.ecgClass ?? '', Icons.monitor_heart,
                  d.ecgStatus == null ? Colors.grey : (ecgNormal ? AppColors.normal : AppColors.abnormal)),
            ],
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'ECG Signal',
            icon: Icons.show_chart,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LineChart(series: [ChartSeries('ECG', d.ecgSamples, Colors.blue)], showLegend: false, height: 160),
              const SizedBox(height: 6),
              Text('Recorded: ${formatDateTime(d.ecgTime)}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Vitals History',
            icon: Icons.timeline,
            child: LineChart(
              xLabels: d.historyLabels,
              series: [
                ChartSeries('Heart Rate', d.historyHeartRate, Colors.red),
                ChartSeries('SpO₂', d.historySpo2, Colors.green),
                ChartSeries('Temperature', d.historyTemp, Colors.orange),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'ECG Analysis',
            icon: Icons.psychology_outlined,
            child: d.mlClass == null
                ? const Text('No analysis yet.')
                : _StatusTile(
                    normal: d.mlStatus == 'Normal',
                    title: d.mlClass!,
                    subtitle: d.mlAdvice ?? d.mlStatus ?? '',
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Health Alerts',
            icon: Icons.notifications_active_outlined,
            child: d.alerts.isEmpty
                ? const Text('No health alerts found.')
                : Column(children: [
                    for (final a in d.alerts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _StatusTile(normal: false, title: a.type, subtitle: formatDateTime(a.time)),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}

class _VitalCard extends StatelessWidget {
  const _VitalCard(this.label, this.value, this.unit, this.icon, this.color);
  final String label, value, unit;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ]),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              ),
              Text(unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
          ),
        ),
      );
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.normal, required this.title, required this.subtitle});
  final bool normal;
  final String title, subtitle;

  @override
  Widget build(BuildContext context) {
    final color = normal ? AppColors.normal : AppColors.abnormal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(normal ? Icons.check_circle : Icons.warning_amber_rounded, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}
