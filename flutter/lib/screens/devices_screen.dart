import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../main.dart';
import '../widgets/common.dart';

/// "Connect your device": link a HealthX device by its ID and see whether it is
/// sending data. Status refreshes every 5 seconds while the tab is visible.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.active});
  final bool active;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Device>? _devices;
  Object? _error;
  Timer? _timer;
  final _key = TextEditingController();
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _syncTimer();
  }

  @override
  void didUpdateWidget(DevicesScreen old) {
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
      final devices = await Api.instance.getDevices();
      if (mounted) {
        setState(() {
          _devices = devices;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.isUnauthorized) return handleApiError(context, e);
      setState(() => _error = e);
    }
  }

  Future<void> _add() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final devices = await Api.instance.addDevice(_key.text.trim().toUpperCase(), _name.text.trim());
      if (!mounted) return;
      _key.clear();
      _name.clear();
      setState(() => _devices = devices);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Device linked.')));
    } catch (e) {
      if (mounted) handleApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Device d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove device?'),
        content: Text('${d.name} (${d.key}) will no longer send data to your account.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.removeDevice(d.id);
      await _refresh();
    } catch (e) {
      if (mounted) handleApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Connect Your Device', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Text('Link your HealthX device and check whether it is sending data.', style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          SectionCard(
            title: 'My devices',
            icon: Icons.link,
            trailing: const Text('updates every 5 s', style: TextStyle(fontSize: 11, color: Colors.black45)),
            child: devices == null
                ? (_error == null ? const Center(child: CircularProgressIndicator()) : Text(_error.toString()))
                : devices.isEmpty
                    ? const Text('No device linked yet. Add your device below.')
                    : Column(children: [for (final d in devices) _DeviceTile(device: d, onRemove: () => _remove(d))]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Add a device',
            icon: Icons.add_circle_outline,
            child: Form(
              key: _form,
              child: Column(children: [
                TextFormField(
                  controller: _key,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Device ID',
                    hintText: 'HX-1A2B3C',
                    prefixIcon: Icon(Icons.memory),
                    errorMaxLines: 2,
                  ),
                  validator: (v) => RegExp(r'^HX-[0-9A-F]{6}$').hasMatch((v ?? '').trim().toUpperCase())
                      ? null
                      : 'Looks like HX-1A2B3C (shown on the device screen)',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name (optional)', hintText: 'My monitor'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.link),
                  label: const Text('LINK DEVICE'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          const SectionCard(
            title: 'How to connect',
            icon: Icons.info_outline,
            child: Text(
              '1. Turn on the device. Its Device ID (e.g. HX-1A2B3C) appears on the LCD for a few seconds.\n'
              '2. Enter the ID above and tap Link device.\n'
              '3. Connect the device to the computer by USB and start the bridge: python scripts/read_serial.py --port COM9\n'
              '4. The status turns Connected as soon as readings arrive (data in the last 15 seconds).',
              style: TextStyle(height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.onRemove});
  final Device device;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final on = device.connected;
    final color = on ? AppColors.normal : Colors.grey.shade600;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: on ? AppColors.normal.withValues(alpha: 0.07) : Colors.white,
        border: Border.all(color: on ? AppColors.normal.withValues(alpha: 0.4) : Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Icon(Icons.memory, size: 30, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(device.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${device.key} · last data: ${device.lastSeen == null ? 'never' : formatDateTime(device.lastSeen)}',
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 4),
            Row(children: [
              Icon(on ? Icons.circle : Icons.circle_outlined, size: 10, color: color),
              const SizedBox(width: 4),
              Text(on ? 'Connected' : 'Not connected', style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ]),
        ),
        IconButton(onPressed: onRemove, icon: const Icon(Icons.delete_outline), color: Colors.red, tooltip: 'Remove device'),
      ]),
    );
  }
}
