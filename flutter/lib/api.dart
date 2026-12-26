import 'dart:convert';

import 'package:http/http.dart' as http;

/// Thrown when the server answers with an error or cannot be reached.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get isUnauthorized => statusCode == 401;
  @override
  String toString() => message;
}

/// Talks to the HealthX Flask backend.
///
/// The backend uses a session cookie, so the cookie from the login response
/// is kept and sent with every later request.
class Api {
  Api._();
  static final Api instance = Api._();

  /// Android emulator reaches the computer at 10.0.2.2.
  /// Override at build time: flutter run --dart-define=API_URL=http://192.168.1.10:5000
  String baseUrl = const String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:5000');
  String? _sessionCookie;
  Map<String, dynamic>? currentUser;

  http.Client client = http.Client();

  Uri _uri(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Cookie': ?_sessionCookie,
      };

  Future<Map<String, dynamic>> _send(String method, String path, [Map<String, dynamic>? body]) async {
    final http.Response res;
    try {
      final req = http.Request(method, _uri(path))
        ..headers.addAll(_headers)
        ..followRedirects = false;
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 10)));
    } catch (_) {
      throw ApiException('Cannot reach the server at $baseUrl. Check the address and that the backend is running.');
    }

    final cookie = res.headers['set-cookie'];
    if (cookie != null) {
      final match = RegExp(r'session=([^;]*)').firstMatch(cookie);
      if (match != null) _sessionCookie = match.group(1)!.isEmpty ? null : 'session=${match.group(1)}';
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      data = {};
    }
    if (res.statusCode >= 400) {
      throw ApiException(data['message']?.toString() ?? 'Server error (${res.statusCode})', statusCode: res.statusCode);
    }
    return data;
  }

  // ---------- auth ----------
  Future<void> login(String email, String password) async {
    final data = await _send('POST', '/api/auth/login', {'email': email, 'password': password});
    currentUser = Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<void> register(Map<String, dynamic> user) => _send('POST', '/api/auth/register', user);

  Future<void> logout() async {
    try {
      await _send('POST', '/api/auth/logout');
    } finally {
      _sessionCookie = null;
      currentUser = null;
    }
  }

  // ---------- profile ----------
  Future<Map<String, dynamic>> getProfile() async =>
      Map<String, dynamic>.from((await _send('GET', '/api/profile'))['user'] as Map);

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> user) async =>
      Map<String, dynamic>.from((await _send('PUT', '/api/profile', user))['user'] as Map);

  // ---------- devices ----------
  Future<List<Device>> getDevices() async => _devices(await _send('GET', '/api/devices'));

  Future<List<Device>> addDevice(String deviceKey, String name) async =>
      _devices(await _send('POST', '/api/devices', {'device_key': deviceKey, 'device_name': name}));

  Future<void> removeDevice(int deviceId) => _send('DELETE', '/api/devices/$deviceId');

  List<Device> _devices(Map<String, dynamic> data) =>
      ((data['devices'] as List?) ?? []).map((d) => Device.fromJson(Map<String, dynamic>.from(d as Map))).toList();

  // ---------- doctors (patient gives a doctor access to their reports) ----------
  Future<List<Doctor>> searchDoctors(String query) async =>
      _doctors(await _send('GET', '/api/doctors/search?q=${Uri.encodeQueryComponent(query)}'));

  Future<List<Doctor>> getMyDoctors() async => _doctors(await _send('GET', '/api/my-doctors'));

  Future<List<Doctor>> giveDoctorAccess(int doctorId) async =>
      _doctors(await _send('POST', '/api/my-doctors', {'doctor_id': doctorId}));

  Future<void> removeDoctorAccess(int doctorId) => _send('DELETE', '/api/my-doctors/$doctorId');

  List<Doctor> _doctors(Map<String, dynamic> data) =>
      ((data['doctors'] as List?) ?? []).map((d) => Doctor.fromJson(Map<String, dynamic>.from(d as Map))).toList();

  // ---------- reports ----------
  Future<List<HealthReport>> getReports() async {
    final data = await _send('GET', '/api/reports?limit=30');
    return ((data['reports'] as List?) ?? []).map((r) => HealthReport.fromJson(Map<String, dynamic>.from(r as Map))).toList();
  }

  // ---------- dashboard ----------
  Future<DashboardData> getDashboard() async {
    final results = await Future.wait([
      _send('GET', '/api/ecg?limit=1'),
      _send('GET', '/api/vitals_history?limit=20'),
      _send('GET', '/api/ml_analysis_results?limit=1'),
      _send('GET', '/api/diseases?limit=5'),
    ]);
    return DashboardData.fromJson(results[0], results[1], results[2], results[3]);
  }
}

double? _num(dynamic v) => v == null ? null : (v as num).toDouble();

class HealthAlert {
  HealthAlert(this.type, this.time);
  final String type;
  final DateTime? time;
}

class DashboardData {
  DashboardData({
    this.heartRate,
    this.spo2,
    this.temperature,
    this.ecgStatus,
    this.ecgClass,
    this.ecgTime,
    this.ecgSamples = const [],
    this.historyLabels = const [],
    this.historyHeartRate = const [],
    this.historySpo2 = const [],
    this.historyTemp = const [],
    this.mlClass,
    this.mlStatus,
    this.mlAdvice,
    this.alerts = const [],
  });

  final double? heartRate, spo2, temperature;
  final String? ecgStatus, ecgClass;
  final DateTime? ecgTime;
  final List<double> ecgSamples;
  final List<String> historyLabels;
  final List<double?> historyHeartRate, historySpo2, historyTemp;
  final String? mlClass, mlStatus, mlAdvice;
  final List<HealthAlert> alerts;

  bool get isEmpty => ecgSamples.isEmpty && historyLabels.isEmpty;

  factory DashboardData.fromJson(Map<String, dynamic> ecg, Map<String, dynamic> vitals, Map<String, dynamic> ml,
      Map<String, dynamic> diseases) {
    final readings = (ecg['ecg_readings'] as List?) ?? [];
    final latest = readings.isNotEmpty ? readings.first as Map : null;
    final history = (vitals['history'] as Map?) ?? {};
    List<double?> series(String key) => ((history[key] as List?) ?? []).map(_num).toList();
    final mlRows = (ml['data'] as List?) ?? [];
    final mlLatest = mlRows.isNotEmpty ? mlRows.first as Map : null;
    final suggestions = (mlLatest?['ml_suggestions'] as List?) ?? [];
    final spo2 = series('spo2_levels').whereType<double>();
    final temps = series('temperatures').whereType<double>();

    return DashboardData(
      heartRate: _num(latest?['heart_rate']),
      spo2: spo2.isNotEmpty ? spo2.last : null,
      temperature: temps.isNotEmpty ? temps.last : null,
      ecgStatus: latest?['rhythm_status'] as String?,
      ecgClass: latest?['class_name'] as String?,
      ecgTime: DateTime.tryParse(latest?['recording_time']?.toString() ?? ''),
      ecgSamples: ((latest?['reading_data'] as List?) ?? []).map((v) => (v as num).toDouble()).toList(),
      historyLabels: ((history['timestamps'] as List?) ?? []).map((v) => v.toString()).toList(),
      historyHeartRate: series('heart_rates'),
      historySpo2: series('spo2_levels'),
      historyTemp: series('temperatures'),
      mlClass: mlLatest?['class_name'] as String?,
      mlStatus: mlLatest?['result_status'] as String?,
      mlAdvice: suggestions.isNotEmpty ? (suggestions.first as Map)['advice']?.toString() : null,
      alerts: ((diseases['diseases'] as List?) ?? [])
          .map((d) => HealthAlert((d as Map)['disease_type'].toString(), DateTime.tryParse(d['time']?.toString() ?? '')))
          .toList(),
    );
  }
}

class Device {
  Device({required this.id, required this.key, required this.name, required this.connected, this.lastSeen});
  final int id;
  final String key, name;
  final bool connected; // data received in the last 15 seconds
  final DateTime? lastSeen;

  factory Device.fromJson(Map<String, dynamic> j) => Device(
        id: j['device_id'] as int,
        key: j['device_key'] as String,
        name: j['device_name'] as String,
        connected: j['connected'] == true,
        lastSeen: DateTime.tryParse(j['last_seen']?.toString() ?? ''),
      );
}

/// Short incident report created by the server when a reading is abnormal.
class HealthReport {
  HealthReport({
    required this.id,
    required this.problems,
    required this.startedAt,
    required this.endedAt,
    required this.occurrences,
    this.deviceKey,
    this.deviceName,
    this.heartRate,
    this.spo2,
    this.temperature,
    this.ecgClass,
    this.advice,
    this.ecg = const [],
  });

  final int id, occurrences;
  final List<String> problems;
  final DateTime startedAt, endedAt;
  final String? deviceKey, deviceName, ecgClass, advice;
  final double? heartRate, spo2, temperature;
  final List<double> ecg;

  factory HealthReport.fromJson(Map<String, dynamic> j) => HealthReport(
        id: j['report_id'] as int,
        problems: ((j['problems'] as List?) ?? []).map((p) => p.toString()).toList(),
        startedAt: DateTime.parse(j['started_at'] as String),
        endedAt: DateTime.parse(j['ended_at'] as String),
        occurrences: (j['occurrences'] as num?)?.toInt() ?? 1,
        deviceKey: j['device_key'] as String?,
        deviceName: j['device_name'] as String?,
        heartRate: _num(j['heart_rate']),
        spo2: _num(j['spo2']),
        temperature: _num(j['temperature']),
        ecgClass: j['ecg_class'] as String?,
        advice: j['advice'] as String?,
        ecg: ((j['ecg'] as List?) ?? []).map((v) => (v as num).toDouble()).toList(),
      );
}

class Doctor {
  Doctor({required this.id, required this.name, required this.specialization, required this.hasAccess, this.hospital, this.grantedAt});
  final int id;
  final String name, specialization;
  final String? hospital;
  final bool hasAccess;
  final DateTime? grantedAt;

  factory Doctor.fromJson(Map<String, dynamic> j) => Doctor(
        id: j['doctor_id'] as int,
        name: j['name'] as String,
        specialization: j['specialization'] as String,
        hospital: j['hospital'] as String?,
        hasAccess: j['has_access'] == true,
        grantedAt: DateTime.tryParse(j['granted_at']?.toString() ?? ''),
      );
}
