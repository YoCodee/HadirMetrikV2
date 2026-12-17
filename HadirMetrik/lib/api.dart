import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb, VoidCallback;
import 'package:http/http.dart' as http;

import 'auth_storage.dart';
import 'models/administrative_request.dart';
import 'models/hr_dashboard.dart';
import 'models/salary_statement.dart';

const baseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://localhost:8000/api/v1',
);

class ApiError implements Exception {
  ApiError(this.message, [this.errors, this.statusCode]);
  final String message;
  final Map<String, dynamic>? errors;
  final int? statusCode;

  /// 5xx and gateway failures are transient: the event should be queued.
  bool get isServerError => statusCode != null && statusCode! >= 500;

  /// Machine-readable reason from `errors.code`, e.g. `INVITATION_NOT_OWNED`.
  String? get code {
    final value = errors?['code'];
    if (value is List && value.isNotEmpty) return value.first.toString();
    if (value is String) return value;
    return null;
  }

  @override
  String toString() => message;
}

class Api {
  static String? token;

  /// Whether the user currently has an active auth token.
  static bool get isAuthenticated => token != null;

  /// Identifier of the signed-in account, used to scope the offline outbox.
  static String? accountKey;

  /// Secure session storage (KeyStore / Keychain / in-memory). Overridable for tests.
  static SessionStorage storage = SecureSessionStorage();

  /// Callback when a 401 Unauthorized response is received.
  static VoidCallback? onUnauthorized;

  /// Overridable for tests.
  static http.Client client = http.Client();

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static dynamic _decode(http.Response r) {
    Map<String, dynamic> body;
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError('Respons server tidak valid (${r.statusCode})', null, r.statusCode);
    }
    if (r.statusCode == 401) {
      onUnauthorized?.call();
    }
    if (r.statusCode >= 200 && r.statusCode < 300 && body['success'] == true) {
      return body['data'];
    }
    throw ApiError(body['message'] ?? 'Terjadi kesalahan', body['errors'], r.statusCode);
  }

  static Map<String, dynamic> _handle(http.Response r) {
    final data = _decode(r);
    return data is Map<String, dynamic> ? data : {};
  }

  /// Some endpoints return a bare list in `data` (e.g. face templates), while
  /// paginated endpoints nest it under `data.data`. Anything else is invalid.
  static List<dynamic> _handleList(http.Response r) {
    final data = _decode(r);
    if (data is List) return data;
    if (data is Map<String, dynamic>) {
      final nested = data['data'];
      if (nested is List) return nested;
    }
    throw ApiError('Respons server tidak valid (${r.statusCode})', null, r.statusCode);
  }

  static Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> data, {
    Map<String, String>? extraHeaders,
  }) async =>
      _handle(await client
          .post(
            Uri.parse('$baseUrl$path'),
            headers: {..._headers, if (extraHeaders != null) ...extraHeaders},
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> get(String path) async =>
      _handle(await client
          .get(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 15)));

  static Future<List<dynamic>> getList(String path) async =>
      _handleList(await client
          .get(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> data) async =>
      _handle(await client
          .patch(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(data))
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> put(String path, Map<String, dynamic> data) async =>
      _handle(await client
          .put(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(data))
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> delete(String path) async =>
      _handle(await client
          .delete(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> postMultipart(
    String path, {
    Map<String, String>? fields,
    List<http.MultipartFile>? files,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = http.MultipartRequest('POST', uri);
    req.headers.addAll({
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    });
    if (fields != null) {
      req.fields.addAll(fields);
    }
    if (files != null) {
      req.files.addAll(files);
    }
    final streamed = await client.send(req).timeout(const Duration(seconds: 45));
    final resp = await http.Response.fromStream(streamed);
    return _handle(resp);
  }

  static Future<Map<String, dynamic>> getProfile() async => get('/me/profile');
  static Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async => patch('/me/profile', data);
  static Future<List<dynamic>> getColleagues() async => getList('/me/colleagues');

  static Future<Map<String, dynamic>> getClockToday() async => get('/clock/today');
  static Future<Map<String, dynamic>> clockIn({
    double? latitude,
    double? longitude,
    double? accuracyM,
    String? deviceId,
    List<int>? photoBytes,
    String? photoFilename,
  }) async {
    if (photoBytes != null) {
      final fields = <String, String>{
        if (latitude != null) 'latitude': latitude.toString(),
        if (longitude != null) 'longitude': longitude.toString(),
        if (accuracyM != null) 'accuracy_m': accuracyM.toString(),
        if (deviceId != null) 'device_id': deviceId,
      };
      final files = [
        http.MultipartFile.fromBytes('photo', photoBytes, filename: photoFilename ?? 'clock_in.jpg'),
      ];
      return postMultipart('/clock-in', fields: fields, files: files);
    }
    return post('/clock-in', {
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (accuracyM != null) 'accuracy_m': accuracyM,
      if (deviceId != null) 'device_id': deviceId,
    });
  }

  static Future<Map<String, dynamic>> clockOut({
    double? latitude,
    double? longitude,
    List<int>? photoBytes,
    String? photoFilename,
  }) async {
    if (photoBytes != null) {
      final fields = <String, String>{
        if (latitude != null) 'latitude': latitude.toString(),
        if (longitude != null) 'longitude': longitude.toString(),
      };
      final files = [
        http.MultipartFile.fromBytes('photo', photoBytes, filename: photoFilename ?? 'clock_out.jpg'),
      ];
      return postMultipart('/clock-out', fields: fields, files: files);
    }
    return post('/clock-out', {
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
    });
  }
  static Future<Map<String, dynamic>> getSchedule() async => get('/schedule');
  static Future<Map<String, dynamic>> getHistory({String? month}) async =>
      get('/history${month != null ? "?month=$month" : ""}');
  static Future<Map<String, dynamic>> correctHistory(int id) async => patch('/history/$id/correction', {});

  static Future<Map<String, dynamic>> getAttendanceSummary({String? month}) async =>
      get('/attendance/summary${month != null ? "?month=$month" : ""}');
  static Future<Map<String, dynamic>> getAttendanceStats({String range = 'month'}) async =>
      get('/attendance/stats?range=$range');

  static Future<Map<String, dynamic>> getNotifications() async => get('/notifications');
  static Future<Map<String, dynamic>> markAllNotificationsRead() async => post('/notifications/read-all', {});
  static Future<Map<String, dynamic>> markNotificationRead(int id) async => patch('/notifications/$id/read', {});

  /// Reserves the invitation for the signed-in employee (architecture §4.8).
  static Future<Map<String, dynamic>> acceptInvitation(String token) => post('/invitations/$token/accept', {});

  /// Chooses the permanent password straight from the invitation link and
  /// receives a session in return (architecture §4.8).
  static Future<Map<String, dynamic>> setPasswordFromInvitation(String invitation, String next) async {
    final data = await post('/invitations/$invitation/password', {
      'new_password': next,
      'new_password_confirmation': next,
    });
    token = data['token'] as String?;
    // No identifier was typed here; scope the outbox to the created user.
    _rememberAccount(data['user'], 'invitation-$invitation');
    final user = data['user'] as Map<String, dynamic>?;
    final role = user?['role']?.toString();
    if (token != null && accountKey != null) {
      await storage.saveSession(token: token!, accountKey: accountKey!, role: role);
    }
    return data;
  }

  static Future<Map<String, dynamic>> changePassword({required String current, required String next}) =>
      post('/auth/change-password', {
        'current_password': current,
        'new_password': next,
        'new_password_confirmation': next,
      });

  static Future<Map<String, dynamic>> login(String identifier, String password) async {
    final data = await post('/login', {
      'identifier': identifier,
      'password': password,
      'device_name': 'Flutter Android',
    });
    token = data['token'] as String?;
    _rememberAccount(data['user'], identifier);
    final user = data['user'] as Map<String, dynamic>?;
    final role = user?['role']?.toString();
    if (token != null && accountKey != null) {
      await storage.saveSession(token: token!, accountKey: accountKey!, role: role);
    }
    return data;
  }

  /// Stable key for the offline outbox. Prefer the user id so the same person
  /// keeps their queue whether they sign in by email, NIK, or invitation.
  static void _rememberAccount(dynamic user, [String? fallback]) {
    String? key;
    if (user is Map) {
      final id = user['id'];
      final email = user['email'];
      if (id != null) {
        key = 'u:$id';
      } else if (email is String && email.trim().isNotEmpty) {
        key = email.trim().toLowerCase();
      }
    }
    key ??= fallback?.trim().toLowerCase();
    accountKey = (key == null || key.isEmpty) ? null : key;
  }

  static Future<void> logout() async {
    try {
      await post('/logout', {});
    } finally {
      token = null;
      accountKey = null;
      await storage.clearSession();
    }
  }

  static Future<Map<String, dynamic>> getMe() => get('/me');

  /// Attempts to restore a previous session from secure storage.
  /// Validates the token against GET /me (DoD M1).
  /// Returns the validated user data if successful, null if expired or missing.
  static Future<Map<String, dynamic>?> restoreSession() async {
    final savedToken = await storage.readToken();
    final savedAccountKey = await storage.readAccountKey();
    if (savedToken == null || savedToken.isEmpty) {
      return null;
    }
    token = savedToken;
    accountKey = savedAccountKey;
    try {
      final me = await getMe();
      return me;
    } on ApiError catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        token = null;
        accountKey = null;
        await storage.clearSession();
        return null;
      }
      final savedRole = await storage.readRole();
      return {'role': savedRole ?? 'employee', 'offline': true};
    } catch (_) {
      final savedRole = await storage.readRole();
      return {'role': savedRole ?? 'employee', 'offline': true};
    }
  }

  static Future<Map<String, dynamic>> createEmployee(Map<String, dynamic> body) =>
      post('/hr/employees', body);

  static Future<Map<String, dynamic>> resendEmployeeInvitation(int employeeId, {List<String>? channels, int? expiresInDays}) =>
      post('/hr/employees/$employeeId/invitations', {
        'channels': channels ?? ['email'],
        if (expiresInDays != null) 'expires_in_days': expiresInDays,
      });

  static Future<List<Map<String, dynamic>>> getHrEmployees({
    String? search,
    int? divisionId,
    String? status,
  }) async {
    final params = <String, String>{};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (divisionId != null && divisionId > 0) params['division_id'] = divisionId.toString();
    if (status != null && status.isNotEmpty) params['status'] = status;
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final res = await getList('/hr/employees$query');
    return res.cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> getHrEmployeeDetail(int id) async =>
      get('/hr/employees/$id');

  static Future<Map<String, dynamic>> deleteHrEmployee(int id) async =>
      delete('/hr/employees/$id');

  static Future<Map<String, dynamic>> resetEmployeePassword(int id) async =>
      post('/hr/employees/$id/reset-password', {});

  static Future<Map<String, dynamic>> submitSalaryQuestion({
    required String topic,
    required String question,
    String? periodLabel,
  }) async =>
      post('/salary-questions', {
        'topic': topic,
        'question': question,
        if (periodLabel != null) 'period_label': periodLabel,
      });

  static Future<Map<String, dynamic>> getHrSettings() async => get('/hr/settings');

  static Future<Map<String, dynamic>> updateHrSettings(
    String group,
    Map<String, dynamic> settings,
  ) async =>
      put('/hr/settings', {'group': group, 'settings': settings});

  static Future<Map<String, dynamic>> storeHrHoliday({
    required String date,
    required String name,
    String type = 'national',
  }) async =>
      post('/hr/settings/holidays', {'date': date, 'name': name, 'type': type});

  static Future<Map<String, dynamic>> deleteHrHoliday(int id) async =>
      delete('/hr/settings/holidays/$id');

  // ------------------------------------------------------------ Phase 4

  /// Submits an enrollment attempt. The backend keeps it `pending` until a
  /// face model/provider is wired in, so this never means "verified".
  static Future<Map<String, dynamic>> submitFaceEnrollment({
    int sampleCount = 5,
    String? provider,
    String? templateRef,
    Map<String, dynamic>? metadata,
  }) =>
      post('/face/enroll', {
        'sample_count': sampleCount,
        'provider': ?provider,
        'template_ref': ?templateRef,
        'metadata': ?metadata,
      });

  static Future<Map<String, dynamic>> submitFaceEnrollmentWithFiles({
    required List<List<int>> imageBytesList,
    required List<String> filenames,
    int? sampleCount,
    String? provider,
    Map<String, dynamic>? metadata,
  }) async {
    final files = <http.MultipartFile>[];
    for (var i = 0; i < imageBytesList.length; i++) {
      final name = i < filenames.length ? filenames[i] : 'photo_$i.jpg';
      files.add(http.MultipartFile.fromBytes(
        'photos[]',
        imageBytesList[i],
        filename: name,
      ));
    }
    final fields = <String, String>{
      'sample_count': (sampleCount ?? imageBytesList.length).toString(),
      'provider': provider ?? 'biometric_engine_v2',
      if (metadata != null) 'metadata': jsonEncode(metadata),
    };
    return postMultipart('/face/enroll', fields: fields, files: files);
  }

  static Future<Map<String, dynamic>> getFaceEnrollment(int id) => get('/face/enrollments/$id');

  static Future<List<dynamic>> getFaceTemplates() async =>
      _handleList(await client
          .get(Uri.parse('$baseUrl/face/templates'), headers: _headers)
          .timeout(const Duration(seconds: 15)));

  static Future<Map<String, dynamic>> revokeFaceTemplate(int id) => post('/face/templates/$id/revoke', {});

  static Future<Map<String, dynamic>> deleteFaceTemplate(int id) => delete('/face/templates/$id');

  static Future<Map<String, dynamic>> syncAttendance({
    required String idempotencyKey,
    String? deviceId,
    required List<Map<String, dynamic>> events,
  }) =>
      post('/sync/attendance', {
        'idempotency_key': idempotencyKey,
        'device_id': ?deviceId,
        'events': events,
      });

  static Future<Map<String, dynamic>> getSyncBatch(int id) => get('/sync/attendance/$id');

  // ------------------------------------------------------------ Phase 5 - Tasks

  static Future<Map<String, dynamic>> getTasks() => get('/tasks');

  static Future<Map<String, dynamic>> getTaskDetail(int id) => get('/tasks/$id');

  static Future<Map<String, dynamic>> startTask(int id) => post('/tasks/$id/start', {});

  static Future<Map<String, dynamic>> updateTaskProgress(
    int id, {
    required int progressPercent,
    List<Map<String, dynamic>>? checklist,
  }) =>
      patch('/tasks/$id/progress', {
        'progress_percent': progressPercent,
        if (checklist != null) 'checklist': checklist,
      });

  static Future<Map<String, dynamic>> submitTask(
    int id, {
    String? note,
    List<Map<String, dynamic>>? checklist,
    List<int>? attachmentIds,
  }) =>
      post('/tasks/$id/submissions', {
        if (note != null) 'note': note,
        if (checklist != null) 'checklist': checklist,
        if (attachmentIds != null) 'attachment_ids': attachmentIds,
      });

  static Future<Map<String, dynamic>> addTaskComment(int id, String body) =>
      post('/tasks/$id/comments', {'body': body});

  static Future<Map<String, dynamic>> getHrTasks({String? status, int page = 1}) async {
    final query = <String>['page=$page'];
    if (status != null && status.isNotEmpty && status != 'all') {
      query.add('status=${Uri.encodeComponent(status)}');
    }
    return await get('/hr/tasks?${query.join('&')}');
  }

  static Future<Map<String, dynamic>> getHrTaskDetail(int id) async =>
      await get('/hr/tasks/$id');

  static Future<Map<String, dynamic>> getHrTaskOptions() async =>
      await get('/hr/tasks/options');

  static Future<Map<String, dynamic>> createHrTask(Map<String, dynamic> body) async =>
      post('/hr/tasks', body);

  static Future<Map<String, dynamic>> cancelHrTask(int id) =>
      post('/hr/tasks/$id/cancel', {});

  static Future<Map<String, dynamic>> reviewTaskSubmission(
    int submissionId, {
    required String decision,
    int? rating,
    String? note,
  }) =>
      post('/hr/task-submissions/$submissionId/review', {
        'decision': decision,
        if (rating != null) 'rating': rating,
        if (note != null) 'note': note,
      });

  // Phase 6 — Cuti, Izin, Sakit, Lembur (K8 & H4)
  static Future<LeaveSummary> getLeaveSummary() async {
    final res = await get('/requests/summary');
    return LeaveSummary.fromJson(res as Map<String, dynamic>);
  }

  static Future<List<AdministrativeRequestItem>> getAdministrativeRequests({
    String? type,
    String? status,
  }) async {
    final query = <String>[];
    if (type != null) query.add('type=${Uri.encodeComponent(type)}');
    if (status != null) query.add('status=${Uri.encodeComponent(status)}');
    final path = query.isEmpty ? '/requests' : '/requests?${query.join('&')}';
    final res = await get(path) as Map<String, dynamic>;
    final list = res['requests'] as List? ?? [];
    return list
        .map((e) => AdministrativeRequestItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<AdministrativeRequestItem> getAdministrativeRequestDetail(int id) async {
    final res = await get('/requests/$id') as Map<String, dynamic>;
    return AdministrativeRequestItem.fromJson(res['request'] as Map<String, dynamic>);
  }

  static Future<AdministrativeRequestItem> createAdministrativeRequest(
    Map<String, dynamic> payload,
  ) async {
    final res = await post('/requests', payload) as Map<String, dynamic>;
    return AdministrativeRequestItem.fromJson(res['request'] as Map<String, dynamic>);
  }

  static Future<AdministrativeRequestItem> cancelAdministrativeRequest(int id) async {
    final res = await post('/requests/$id/cancel', {}) as Map<String, dynamic>;
    return AdministrativeRequestItem.fromJson(res['request'] as Map<String, dynamic>);
  }

  static Future<AdministrativeRequestItem> resubmitAdministrativeRequest(
    int id,
    Map<String, dynamic> payload,
  ) async {
    final res = await post('/requests/$id/resubmit', payload) as Map<String, dynamic>;
    return AdministrativeRequestItem.fromJson(res['request'] as Map<String, dynamic>);
  }

  static Future<List<Map<String, dynamic>>> getPendingApprovals({String status = 'pending'}) async {
    final res = await get('/approvals?status=$status');
    final list = res['approvals'] as List? ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  static Future<AdministrativeRequestItem> decideApproval(
    int requestId,
    int stepOrder,
    String decision, {
    String? note,
  }) async {
    final res = await post('/requests/$requestId/approvals/$stepOrder', {
      'decision': decision,
      if (note != null) 'note': note,
    }) as Map<String, dynamic>;
    return AdministrativeRequestItem.fromJson(res['request'] as Map<String, dynamic>);
  }

  // Phase 7 — Transparansi Gaji (M7 / ADR 0012)
  static Future<List<SalaryStatementSummary>> getSalaryStatements() async {
    final res = await get('/salary-statements') as Map<String, dynamic>;
    final list = res['statements'] as List? ?? [];
    return list
        .map((s) => SalaryStatementSummary.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  static Future<SalaryStatementDetail> getSalaryStatementDetail(int id) async {
    final res = await get('/salary-statements/$id') as Map<String, dynamic>;
    return SalaryStatementDetail.fromJson(res['statement'] as Map<String, dynamic>);
  }

  static Future<List<Map<String, dynamic>>> getHrPayrollPeriods() async {
    final res = await get('/hr/payroll-periods') as Map<String, dynamic>;
    final list = res['periods'] as List? ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> createHrPayrollPeriod(Map<String, dynamic> payload) =>
      post('/hr/payroll-periods', payload);

  static Future<Map<String, dynamic>> generateHrPayrollStatements(int periodId) =>
      post('/hr/payroll-periods/$periodId/generate', {});

  static Future<List<SalaryStatementSummary>> getHrPayrollStatements(int periodId) async {
    final res = await get('/hr/payroll-periods/$periodId/statements') as Map<String, dynamic>;
    final list = res['statements'] as List? ?? [];
    return list
        .map((s) => SalaryStatementSummary.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  static Future<SalaryStatementDetail> reviewHrSalaryStatement(int statementId) async {
    final res = await post('/hr/salary-statements/$statementId/review', {}) as Map<String, dynamic>;
    return SalaryStatementDetail.fromJson(res['statement'] as Map<String, dynamic>);
  }

  static Future<Map<String, dynamic>> approveHrPayrollPeriod(int periodId) =>
      post('/hr/payroll-periods/$periodId/approve', {});

  static Future<Map<String, dynamic>> publishHrPayrollPeriod(
    int periodId, {
    String? idempotencyKey,
  }) =>
      post(
        '/hr/payroll-periods/$periodId/publish',
        {},
        extraHeaders: {
          if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
        },
      );

  // Phase 8 — Dashboard & Monitoring HR (M8)
  static Future<HrDashboardSummary> getHrDashboardSummary({
    String? date,
    int? divisionId,
    int? locationId,
  }) async {
    final params = <String, String>{};
    if (date != null) params['date'] = date;
    if (divisionId != null) params['division_id'] = divisionId.toString();
    if (locationId != null) params['work_location_id'] = locationId.toString();
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final res = await get('/hr/dashboard/summary$query') as Map<String, dynamic>;
    return HrDashboardSummary.fromJson(res);
  }

  static Future<List<HrTrendItem>> getHrDashboardTrends({
    int days = 10,
    int? divisionId,
  }) async {
    final params = <String, String>{'days': days.toString()};
    if (divisionId != null) params['division_id'] = divisionId.toString();
    final query = '?${Uri(queryParameters: params).query}';
    final res = await getList('/hr/dashboard/trends$query');
    return res.map((e) => HrTrendItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<List<HrDivisionBreakdownItem>> getHrDivisionBreakdown({String? date}) async {
    final query = date != null ? '?date=$date' : '';
    final res = await getList('/hr/dashboard/division-breakdown$query');
    return res.map((e) => HrDivisionBreakdownItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<HrDivisionHeatmap> getHrDivisionHeatmap({int days = 5}) async {
    final res = await get('/hr/dashboard/division-heatmap?days=$days') as Map<String, dynamic>;
    return HrDivisionHeatmap.fromJson(res);
  }

  static Future<HrWorkHoursReport> getHrWorkHours({int days = 30, int? divisionId}) async {
    final params = <String, String>{'days': days.toString()};
    if (divisionId != null) params['division_id'] = divisionId.toString();
    final query = '?${Uri(queryParameters: params).query}';
    final res = await get('/hr/dashboard/work-hours$query') as Map<String, dynamic>;
    return HrWorkHoursReport.fromJson(res);
  }

  static Future<List<HrActivityItem>> getHrActivity({int limit = 10}) async {
    final res = await getList('/hr/dashboard/activity?limit=$limit');
    return res.map((e) => HrActivityItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<HrFiltersData> getHrFilters() async {
    final res = await get('/hr/dashboard/filters') as Map<String, dynamic>;
    return HrFiltersData.fromJson(res);
  }

  static Future<List<LiveAttendanceItem>> getHrLiveAttendance({
    String? date,
    String status = 'all',
    int? divisionId,
    String? search,
  }) async {
    final params = <String, String>{'status': status};
    if (date != null) params['date'] = date;
    if (divisionId != null) params['division_id'] = divisionId.toString();
    if (search != null && search.isNotEmpty) params['search'] = search;
    final query = '?${Uri(queryParameters: params).query}';
    final res = await getList('/hr/monitoring/live-attendance$query');
    return res.map((e) => LiveAttendanceItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<List<SecurityIncidentItem>> getHrIncidents({String status = 'all'}) async {
    final query = status != 'all' ? '?status=$status' : '';
    final res = await getList('/hr/monitoring/incidents$query');
    return res.map((e) => SecurityIncidentItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Map<String, dynamic>> resolveHrIncident(
    int id, {
    required String action,
    String? note,
  }) async {
    final res = await post('/hr/monitoring/incidents/$id/resolve', {
      'action': action,
      if (note != null) 'note': note,
    }) as Map<String, dynamic>;
    return res;
  }

  static Future<Map<String, dynamic>> addHrEmployeeNote(int employeeId, String body) =>
      post('/hr/employees/$employeeId/notes', {'body': body});

  static Future<Map<String, dynamic>> resetHrEmployeeDevice(int employeeId) =>
      post('/hr/employees/$employeeId/reset-device', {});

  static Future<Map<String, dynamic>> remindHrEmployee(
    int employeeId, {
    String? title,
    String? message,
  }) =>
      post('/hr/employees/$employeeId/remind', {
        if (title != null) 'title': title,
        if (message != null) 'message': message,
      });

  static Future<Map<String, dynamic>> remindHrTeam({String? message, int? divisionId}) =>
      post('/hr/employees/remind-team', {
        if (message != null) 'message': message,
        if (divisionId != null) 'division_id': divisionId,
      });

  static Future<Map<String, dynamic>> remindHrTask(int taskId) =>
      post('/hr/tasks/$taskId/remind', {});

  static Future<Map<String, dynamic>> addHrSalaryAdjustment(
    int statementId, {
    required String kind,
    required String label,
    required num amount,
    required String reason,
  }) =>
      post('/hr/salary-statements/$statementId/adjustments', {
        'kind': kind,
        'label': label,
        'amount': amount,
        'reason': reason,
      });

  static Future<Map<String, dynamic>> exportSalaryStatement(int statementId) async {
    final res = await get('/salary-statements/$statementId/export');
    return res is Map<String, dynamic> ? res : const {};
  }

  static Future<Map<String, dynamic>> forgotPassword(String email) =>
      post('/auth/forgot-password', {'email': email});

  static Future<Map<String, dynamic>> uploadTaskAttachment(
    int taskId, {
    required List<int> bytes,
    required String filename,
    String kind = 'brief',
    int? submissionId,
  }) {
    final fields = <String, String>{
      'kind': kind,
      if (submissionId != null) 'submission_id': submissionId.toString(),
    };
    final files = [
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    ];
    return postMultipart('/tasks/$taskId/attachments', fields: fields, files: files);
  }

  static Future<Map<String, dynamic>> uploadRequestAttachment(
    int requestId, {
    required List<int> bytes,
    required String filename,
    String kind = 'other',
  }) {
    final fields = <String, String>{'kind': kind};
    final files = [
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    ];
    return postMultipart('/requests/$requestId/attachments', fields: fields, files: files);
  }
}