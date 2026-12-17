import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadirmetrik/api.dart';
import 'package:hadirmetrik/auth_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  setUp(() {
    Api.storage = InMemorySessionStorage();
  });

  tearDown(() {
    Api.client = http.Client();
    Api.token = null;
    Api.accountKey = null;
    Api.onUnauthorized = null;
    Api.storage = InMemorySessionStorage();
  });

  test('getFaceTemplates accepts the list envelope', () async {
    Api.client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/face/templates');
      return _json({
        'success': true,
        'data': [
          {'id': 8, 'version': 2, 'status': 'pending'},
        ],
      });
    });

    final templates = await Api.getFaceTemplates();

    expect(templates, hasLength(1));
    expect((templates.first as Map<String, dynamic>)['version'], 2);
  });

  test('getFaceTemplates accepts a nested paginated envelope', () async {
    Api.client = MockClient((request) async => _json({
          'success': true,
          'data': {
            'data': [
              {'id': 9, 'version': 1, 'status': 'pending'},
            ],
          },
        }));

    final templates = await Api.getFaceTemplates();

    expect(templates, hasLength(1));
  });

  test('getFaceTemplates rejects an unexpected payload', () async {
    Api.client = MockClient((request) async => _json({
          'success': true,
          'data': {'unexpected': true},
        }));

    expect(
      () => Api.getFaceTemplates(),
      throwsA(isA<ApiError>()
          .having((e) => e.statusCode, 'statusCode', 200)
          .having((e) => e.message, 'message', contains('tidak valid'))),
    );
  });

  test('submitFaceEnrollment posts the sample count and provider', () async {
    late Map<String, dynamic> sent;
    Api.client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/face/enroll');
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return _json({
        'success': true,
        'data': {
          'enrollment': {'id': 1, 'status': 'pending', 'sample_count': 5},
          'template': {'id': 2, 'version': 1, 'status': 'pending'},
        },
      }, 201);
    });

    final result = await Api.submitFaceEnrollment(sampleCount: 5, provider: 'local_tflite');

    expect(sent['sample_count'], 5);
    expect(sent['provider'], 'local_tflite');
    expect(result['enrollment']['status'], 'pending');
  });

  test('deleteFaceTemplate uses DELETE', () async {
    Api.client = MockClient((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/v1/face/templates/2');
      return _json({
        'success': true,
        'data': {'id': 2, 'version': 1, 'status': 'deleted'},
      });
    });

    final deleted = await Api.deleteFaceTemplate(2);

    expect(deleted['status'], 'deleted');
  });

  test('syncAttendance posts the batch key and events', () async {
    late Map<String, dynamic> sent;
    Api.client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/sync/attendance');
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return _json({
        'success': true,
        'data': {
          'id': 3,
          'idempotency_key': sent['idempotency_key'],
          'status': 'completed',
          'total_events': 1,
          'processed_events': 1,
          'failed_events': 0,
          'events': [
            {'id': 1, 'client_event_id': 'evt-1', 'type': 'clock_in', 'status': 'synced'},
          ],
        },
      }, 201);
    });

    final batch = await Api.syncAttendance(
      idempotencyKey: 'batch-1',
      deviceId: 'device-1',
      events: [
        {
          'client_event_id': 'evt-1',
          'type': 'clock_in',
          'occurred_at': '2026-11-01T08:00:00+07:00',
        },
      ],
    );

    expect(sent['idempotency_key'], 'batch-1');
    expect(sent['device_id'], 'device-1');
    expect(sent['events'], hasLength(1));
    expect(batch['status'], 'completed');
  });

  test('server error envelope becomes ApiError with its status', () async {
    Api.client = MockClient((request) async => _json({
          'success': false,
          'message': 'Template wajah tidak ditemukan.',
        }, 404));

    expect(
      () => Api.revokeFaceTemplate(99),
      throwsA(isA<ApiError>()
          .having((e) => e.message, 'message', contains('tidak ditemukan'))
          .having((e) => e.statusCode, 'statusCode', 404)
          .having((e) => e.isServerError, 'isServerError', isFalse)),
    );
  });

  test('5xx responses are marked retryable', () async {
    Api.client = MockClient((request) async => _json({
          'success': false,
          'message': 'Gateway timeout',
        }, 504));

    expect(
      () => Api.clockIn(),
      throwsA(isA<ApiError>()
          .having((e) => e.statusCode, 'statusCode', 504)
          .having((e) => e.isServerError, 'isServerError', isTrue)),
    );
  });

  test('login remembers the account key used to scope the outbox', () async {
    Api.client = MockClient((request) async => _json({
          'success': true,
          'data': {'token': 't', 'user': {'role': 'employee'}},
        }));

    await Api.login('  Karyawan@Example.com ', 'secret');

    expect(Api.accountKey, 'karyawan@example.com');
  });

  test('login prefers the user id so the queue survives a different identifier', () async {
    Api.client = MockClient((request) async => _json({
          'success': true,
          'data': {
            'token': 't',
            'user': {'id': 42, 'email': 'karyawan@example.com', 'role': 'employee'},
          },
        }));

    await Api.login('12345678', 'secret');

    expect(Api.accountKey, 'u:42');
  });

  group('Task API client', () {
    test('getTasks issues GET /api/v1/tasks', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/tasks');
        return _json({
          'success': true,
          'data': {
            'tasks': [
              {
                'assignment': {'id': 1, 'task_id': 10, 'status': 'assigned'},
                'task': {'id': 10, 'title': 'Test Task'},
              }
            ]
          }
        });
      });

      final res = await Api.getTasks();
      expect(res['tasks'], hasLength(1));
    });

    test('startTask issues POST /api/v1/tasks/{id}/start', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/tasks/10/start');
        return _json({
          'success': true,
          'message': 'Tugas dimulai.',
          'data': {
            'task': {'id': 10, 'status': 'active'}
          }
        });
      });

      final res = await Api.startTask(10);
      expect(res['task']['id'], 10);
    });

    test('updateTaskProgress issues PATCH /api/v1/tasks/{id}/progress', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/v1/tasks/10/progress');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['progress_percent'], 50);
        expect(body['checklist'], isNotNull);
        return _json({
          'success': true,
          'data': {
            'task': {'id': 10}
          }
        });
      });

      final res = await Api.updateTaskProgress(10, progressPercent: 50, checklist: [
        {'label': 'A', 'done': true}
      ]);
      expect(res['task']['id'], 10);
    });

    test('submitTask issues POST /api/v1/tasks/{id}/submissions', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/tasks/10/submissions');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['note'], 'Laporan selesai');
        return _json({
          'success': true,
          'data': {
            'task': {'id': 10}
          }
        });
      });

      final res = await Api.submitTask(10, note: 'Laporan selesai');
      expect(res['task']['id'], 10);
    });

    test('addTaskComment issues POST /api/v1/tasks/{id}/comments', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/tasks/10/comments');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['body'], 'Ada kendala pada rak 3');
        return _json({
          'success': true,
          'data': {
            'comment': {'id': 1, 'body': 'Ada kendala pada rak 3'}
          }
        });
      });

      final res = await Api.addTaskComment(10, 'Ada kendala pada rak 3');
      expect(res['comment']['id'], 1);
    });
  });

  group('Session storage & restore (DoD M1 / PRD FR-K-09)', () {
    test('login persists token, accountKey, and role to secure storage', () async {
      Api.client = MockClient((request) async => _json({
            'success': true,
            'data': {
              'token': 'secret-token-xyz',
              'user': {'id': 99, 'email': 'budi@example.com', 'role': 'hr'},
            },
          }));

      await Api.login('budi@example.com', 'pass');

      expect(await Api.storage.readToken(), 'secret-token-xyz');
      expect(await Api.storage.readAccountKey(), 'u:99');
      expect(await Api.storage.readRole(), 'hr');
    });

    test('logout clears token and storage', () async {
      await Api.storage.saveSession(token: 'token-abc', accountKey: 'u:1', role: 'employee');
      Api.token = 'token-abc';
      Api.accountKey = 'u:1';

      Api.client = MockClient((request) async => _json({'success': true}));

      await Api.logout();

      expect(Api.token, isNull);
      expect(Api.accountKey, isNull);
      expect(await Api.storage.readToken(), isNull);
      expect(await Api.storage.readAccountKey(), isNull);
    });

    test('restoreSession validates token with /me and returns user', () async {
      await Api.storage.saveSession(token: 'valid-token', accountKey: 'u:42', role: 'employee');

      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/me');
        expect(request.headers['Authorization'], 'Bearer valid-token');
        return _json({
          'success': true,
          'data': {'id': 42, 'role': 'employee', 'name': 'Budi'},
        });
      });

      final me = await Api.restoreSession();

      expect(me, isNotNull);
      expect(me!['id'], 42);
      expect(Api.token, 'valid-token');
      expect(Api.accountKey, 'u:42');
    });

    test('restoreSession with 401 clears token from storage', () async {
      await Api.storage.saveSession(token: 'revoked-token', accountKey: 'u:42', role: 'employee');

      Api.client = MockClient((request) async => _json({
            'success': false,
            'message': 'Unauthenticated.',
          }, 401));

      final me = await Api.restoreSession();

      expect(me, isNull);
      expect(Api.token, isNull);
      expect(await Api.storage.readToken(), isNull);
    });

    test('401 triggers onUnauthorized callback', () async {
      bool unauthorizedCalled = false;
      Api.onUnauthorized = () {
        unauthorizedCalled = true;
      };

      Api.client = MockClient((request) async => _json({
            'success': false,
            'message': 'Unauthenticated.',
          }, 401));

      await expectLater(Api.getProfile(), throwsA(isA<ApiError>()));
      expect(unauthorizedCalled, isTrue);
    });
  });

  group('Administrative Requests API client (Phase 6 M6)', () {
    setUp(() {
      Api.token = 'test-token';
    });

    test('getLeaveSummary issues GET /api/v1/requests/summary', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/requests/summary'));
        return _json({
          'success': true,
          'data': {
            'annual_quota': 12,
            'annual_used': 3.0,
            'annual_pending': 1.0,
            'annual_remaining': 9.0,
            'sick_days_used': 2.0,
            'overtime_hours_this_month': 5.5,
          },
        });
      });

      final summary = await Api.getLeaveSummary();
      expect(summary.annualQuota, 12);
      expect(summary.annualRemaining, 9.0);
      expect(summary.overtimeHoursThisMonth, 5.5);
    });

    test('createAdministrativeRequest issues POST /api/v1/requests', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, endsWith('/requests'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['request_type'], 'cuti');
        expect(body['day_count'], 2.0);
        return _json({
          'success': true,
          'data': {
            'request': {
              'id': 10,
              'employee_id': 1,
              'employee_name': 'Rina Pratiwi',
              'employee_number': 'EMP-001',
              'request_type': 'cuti',
              'status': 'submitted',
              'reason': 'Cuti keluarga',
              'approvals': [],
              'attachments': [],
            },
          },
        }, 201);
      });

      final item = await Api.createAdministrativeRequest({
        'request_type': 'cuti',
        'category': 'tahunan',
        'start_date': '2026-12-01',
        'end_date': '2026-12-02',
        'day_count': 2.0,
        'reason': 'Cuti keluarga',
      });

      expect(item.id, 10);
      expect(item.status, 'submitted');
    });

    test('decideApproval issues POST /api/v1/requests/{id}/approvals/{step}', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, endsWith('/requests/10/approvals/1'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['decision'], 'approved');
        return _json({
          'success': true,
          'data': {
            'request': {
              'id': 10,
              'employee_id': 1,
              'employee_name': 'Rina',
              'employee_number': 'EMP-001',
              'request_type': 'cuti',
              'status': 'under_review',
              'reason': 'Cuti keluarga',
              'approvals': [],
              'attachments': [],
            },
          },
        });
      });

      final item = await Api.decideApproval(10, 1, 'approved');
      expect(item.status, 'under_review');
    });
  });

  group('Payroll & Salary Statements API client (Phase 7 M7)', () {
    setUp(() {
      Api.token = 'test-token';
    });

    test('getSalaryStatements issues GET /api/v1/salary-statements', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/salary-statements'));
        return _json({
          'success': true,
          'data': {
            'statements': [
              {
                'id': 1,
                'payroll_period_id': 10,
                'period': '2026-10',
                'pay_date': '2026-10-25',
                'employee_id': 5,
                'employee_name': 'Rina',
                'employee_number': 'HM-001',
                'total_earnings': 6410000.0,
                'total_deductions': 347500.0,
                'net_salary': 6062500.0,
                'status': 'published',
              }
            ],
          },
        });
      });

      final list = await Api.getSalaryStatements();
      expect(list, hasLength(1));
      expect(list.first.period, '2026-10');
      expect(list.first.netSalary, 6062500.0);
    });

    test('getSalaryStatementDetail issues GET /api/v1/salary-statements/{id}', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/salary-statements/1'));
        return _json({
          'success': true,
          'data': {
            'statement': {
              'id': 1,
              'payroll_period_id': 10,
              'period': '2026-10',
              'pay_date': '2026-10-25',
              'employee_id': 5,
              'employee_name': 'Rina',
              'employee_number': 'HM-001',
              'total_earnings': 6410000.0,
              'total_deductions': 347500.0,
              'net_salary': 6062500.0,
              'status': 'published',
              'earnings': [
                {
                  'id': 1,
                  'kind': 'earning',
                  'code': 'base_salary',
                  'label': 'Gaji Pokok',
                  'amount': 5200000.0,
                  'source': 'compensation',
                  'sort_order': 1,
                }
              ],
              'deductions': [
                {
                  'id': 2,
                  'kind': 'deduction',
                  'code': 'bpjs_kesehatan',
                  'label': 'BPJS Kesehatan',
                  'amount': 52000.0,
                  'source': 'compensation',
                  'sort_order': 10,
                }
              ],
            },
          },
        });
      });

      final detail = await Api.getSalaryStatementDetail(1);
      expect(detail.summary.id, 1);
      expect(detail.earnings, hasLength(1));
      expect(detail.deductions, hasLength(1));
      expect(detail.summary.netSalary, 6062500.0);
    });
  });

  group('HR Dashboard & Monitoring API (M8)', () {
    test('getHrDashboardSummary issues GET /api/v1/hr/dashboard/summary', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/hr/dashboard/summary'));
        return _json({
          'success': true,
          'data': {
            'date': '2026-10-07',
            'total_employees': 214,
            'attendance': {
              'present': 186,
              'present_percentage': 86.9,
              'late': 9,
              'late_percentage': 4.2,
              'absent': 5,
              'absent_percentage': 2.3,
              'on_leave': 14,
              'on_leave_percentage': 6.5,
              'not_checked_out': 42,
            },
            'tasks': {
              'active': 42,
              'due_today': 6,
              'pending_review': 11,
            },
            'approvals': {
              'pending_total': 4,
              'pending_leave': 2,
              'pending_overtime': 1,
              'pending_permit': 1,
            },
            'security': {
              'incidents_today': 3,
              'mock_location_count': 2,
              'fake_gps_count': 1,
            },
          },
        });
      });

      final summary = await Api.getHrDashboardSummary();
      expect(summary.totalEmployees, 214);
      expect(summary.attendance.present, 186);
      expect(summary.tasks.active, 42);
      expect(summary.approvals.pendingTotal, 4);
      expect(summary.security.incidentsToday, 3);
    });

    test('getHrDashboardTrends issues GET /api/v1/hr/dashboard/trends', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/hr/dashboard/trends'));
        expect(request.url.queryParameters['days'], '7');
        return _json({
          'success': true,
          'data': [
            {
              'date': '2026-10-01',
              'day_label': '1',
              'day_name': 'Kamis, 1 Okt',
              'present_count': 180,
              'late_count': 9,
              'attendance_rate': 85.2,
            }
          ],
        });
      });

      final trends = await Api.getHrDashboardTrends(days: 7);
      expect(trends, hasLength(1));
      expect(trends.first.dayLabel, '1');
      expect(trends.first.presentCount, 180);
    });

    test('getHrLiveAttendance issues GET /api/v1/hr/monitoring/live-attendance', () async {
      Api.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/hr/monitoring/live-attendance'));
        return _json({
          'success': true,
          'data': [
            {
              'employee_id': 1,
              'name': 'Hendra Kusuma',
              'initials': 'HK',
              'employee_number': 'HM-001',
              'job_title': 'Staff',
              'division': 'Operasional',
              'time': '08:31',
              'place': 'Gudang Kalasan',
              'state': 'luar',
              'status_label': 'Di Luar Area',
              'distance': '1,4 km dari Gudang Kalasan',
            }
          ],
        });
      });

      final list = await Api.getHrLiveAttendance();
      expect(list, hasLength(1));
      expect(list.first.name, 'Hendra Kusuma');
      expect(list.first.state, 'luar');
    });

    test('getHrIncidents and resolveHrIncident work correctly', () async {
      Api.client = MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.url.path, endsWith('/hr/monitoring/incidents'));
          return _json({
            'success': true,
            'data': [
              {
                'id': 10,
                'event_type': 'fake_gps_detected',
                'who': {
                  'name': 'Fajar Nugroho',
                  'initials': 'FN',
                  'role': 'Staff Lapangan',
                  'division': 'Operasional',
                  'employee_number': 'HM-0045',
                },
                'time': '08.47',
                'place': 'Gudang Kalasan',
                'reason': 'Aplikasi Fake GPS terdeteksi saat clock-in',
                'risk': 0.93,
                'high': true,
                'device': 'Xiaomi Redmi Note 12',
                'os': 'Android 13',
                'signals': [],
                'status': 'pending_review',
              }
            ],
          });
        } else {
          expect(request.method, 'POST');
          expect(request.url.path, endsWith('/hr/monitoring/incidents/10/resolve'));
          return _json({
            'success': true,
            'data': {'id': 10, 'status': 'resolved_valid'},
          });
        }
      });

      final incidents = await Api.getHrIncidents();
      expect(incidents, hasLength(1));
      expect(incidents.first.name, 'Fajar Nugroho');

      final resolve = await Api.resolveHrIncident(10, action: 'valid');
      expect(resolve['status'], 'resolved_valid');
    });
  });
}
