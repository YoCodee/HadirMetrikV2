import 'package:flutter_test/flutter_test.dart';
import 'package:hadirmetrik/data.dart';
import 'package:hadirmetrik/models/attendance_sync.dart';
import 'package:hadirmetrik/models/face.dart';
import 'package:hadirmetrik/models/task.dart';
import 'package:hadirmetrik/models/administrative_request.dart';
import 'package:hadirmetrik/models/hr_dashboard.dart';
import 'package:hadirmetrik/models/salary_statement.dart';

void main() {
  group('FaceEnrollment', () {
    test('parses the pending enrollment payload', () {
      final result = FaceEnrollmentResult.fromJson({
        'enrollment': {
          'id': 12,
          'status': 'pending',
          'provider': 'local_tflite',
          'sample_count': 5,
          'rejection_reason': null,
          'face_template_id': 8,
          'submitted_at': '2026-11-01T08:00:00+07:00',
          'processed_at': null,
        },
        'template': {
          'id': 8,
          'version': 2,
          'status': 'pending',
          'provider': 'local_tflite',
          'enrolled_at': null,
          'revoked_at': null,
          'deleted_at': null,
        },
      });

      expect(result.enrollment.id, 12);
      expect(result.enrollment.isPending, isTrue);
      expect(result.enrollment.sampleCount, 5);
      expect(result.template.version, 2);
      expect(result.template.isPending, isTrue);
      expect(result.template.canRevoke, isTrue);
    });
  });

  group('FaceTemplate', () {
    test('revoked and deleted templates cannot be revoked again', () {
      final revoked = FaceTemplate.fromJson({'id': 1, 'version': 1, 'status': 'revoked'});
      final deleted = FaceTemplate.fromJson({'id': 2, 'version': 1, 'status': 'deleted'});

      expect(revoked.canRevoke, isFalse);
      expect(deleted.canRevoke, isFalse);
      // The backend allows deleting a revoked template, but never a deleted one.
      expect(revoked.canDelete, isTrue);
      expect(deleted.canDelete, isFalse);
    });

    test('parses ids and versions that arrive as strings', () {
      final template = FaceTemplate.fromJson({'id': '8', 'version': '3', 'status': 'pending'});

      expect(template.id, 8);
      expect(template.version, 3);
    });
  });

  group('SyncBatch', () {
    test('parses batch and per-event results', () {
      final batch = SyncBatch.fromJson({
        'id': 3,
        'idempotency_key': 'batch-001',
        'status': 'partial',
        'device_id': 'device-1',
        'total_events': 2,
        'processed_events': 1,
        'failed_events': 1,
        'received_at': '2026-11-01T08:00:00+07:00',
        'processed_at': '2026-11-01T08:00:01+07:00',
        'events': [
          {
            'id': 1,
            'client_event_id': 'evt-1',
            'type': 'clock_in',
            'occurred_at': '2026-11-01T08:00:00+07:00',
            'status': 'synced',
            'error_message': null,
            'clock_record_id': 9,
          },
          {
            'id': 2,
            'client_event_id': 'evt-2',
            'type': 'clock_out',
            'occurred_at': '2026-11-01T17:00:00+07:00',
            'status': 'rejected',
            'error_message': 'Tidak ada absen masuk aktif pada tanggal tersebut.',
            'clock_record_id': null,
          },
        ],
      });

      expect(batch.id, 3);
      expect(batch.isPartial, isTrue);
      expect(batch.events, hasLength(2));
      expect(batch.events.first.isSettled, isTrue);
      expect(batch.events.last.isSettled, isTrue);
      expect(batch.events.last.errorMessage, contains('Tidak ada'));
    });

    test('sync_failed events stay unsettled for retry', () {
      final event = SyncEventResult.fromJson({
        'client_event_id': 'evt-3',
        'type': 'clock_in',
        'status': 'sync_failed',
        'error_message': 'timeout',
      });

      expect(event.isSettled, isFalse);
    });

    test('pending_review is settled because the server already holds it', () {
      final event = SyncEventResult.fromJson({
        'client_event_id': 'evt-4',
        'type': 'clock_in',
        'status': 'pending_review',
      });

      expect(event.isSettled, isTrue);
      expect(event.isPendingReview, isTrue);
    });

    test('parses string ids and ignores malformed event rows', () {
      final batch = SyncBatch.fromJson({
        'id': '7',
        'idempotency_key': 'batch-007',
        'status': 'partial',
        'total_events': '2',
        'processed_events': '1',
        'failed_events': '1',
        'events': [
          {
            'id': '1',
            'client_event_id': 'evt-1',
            'type': 'clock_in',
            'status': 'synced',
            'clock_record_id': '9',
          },
          'not-a-map',
        ],
      });

      expect(batch.id, 7);
      expect(batch.totalEvents, 2);
      expect(batch.processedEvents, 1);
      expect(batch.failedEvents, 1);
      expect(batch.events, hasLength(1));
      expect(batch.events.single.id, 1);
      expect(batch.events.single.clockRecordId, 9);
    });
  });

  group('Task Models', () {
    test('parses TaskDetailResponse and TaskItem.fromApi', () {
      final json = {
        'task': {
          'id': 101,
          'title': 'Stok Opname Gudang',
          'description': 'Hitung stok fisik rak 1-5',
          'priority': 'high',
          'status': 'active',
          'requires_photo_proof': true,
          'division_id': 2,
          'created_by': 1,
          'due_at': '2026-11-20T17:00:00Z',
          'created_at': '2026-11-19T08:00:00Z',
        },
        'assignment': {
          'id': 201,
          'task_id': 101,
          'employee_id': 5,
          'employee_name': 'Rina Pratiwi',
          'status': 'in_progress',
          'progress_percent': 40,
          'checklist': [
            {'label': 'Rak 1', 'done': true},
            {'label': 'Rak 2', 'done': false},
          ],
        },
      };

      final item = TaskItem.fromApi(json, DateTime.parse('2026-11-19T10:00:00Z'));
      expect(item.id, 101);
      expect(item.assignmentId, 201);
      expect(item.title, 'Stok Opname Gudang');
      expect(item.prio, Prio.tinggi);
      expect(item.status, TaskStatus.proses);
      expect(item.requiresPhotoProof, isTrue);
      expect(item.progress, 0.4);
      expect(item.checklist, hasLength(2));
      expect(item.checklist.first.done, isTrue);
      expect(item.checklist.last.done, isFalse);
      expect(item.overdue, isFalse);

      final detail = TaskDetailResponse.fromJson({
        'id': 101,
        'title': 'Stok Opname Gudang',
        'description': 'Hitung stok fisik rak 1-5',
        'priority': 'high',
        'status': 'active',
        'requires_photo_proof': true,
        'assignments': [json['assignment']],
        'submissions': [
          {
            'id': 301,
            'task_assignment_id': 201,
            'note': 'Sebagian selesai',
            'checklist': [
              {'label': 'Rak 1', 'done': true},
            ],
            'review_status': 'revision_requested',
            'review_note': 'Foto rak 2 belum diunggah',
          }
        ],
        'attachments': [
          {
            'id': 401,
            'kind': 'brief',
            'original_name': 'panduan.pdf',
            'size_bytes': 2048,
          }
        ],
        'comments': [
          {
            'id': 501,
            'author_user_id': 1,
            'author_name': 'HR Admin',
            'body': 'Mohon disegerakan.',
            'created_at': '2026-11-19T09:00:00Z',
          }
        ],
      });

      expect(detail.summary.id, 101);
      expect(detail.submissions, hasLength(1));
      expect(detail.submissions.first.reviewStatus, 'revision_requested');
      expect(detail.attachments, hasLength(1));
      expect(detail.attachments.first.formattedSize, '2.0 KB');
      expect(detail.comments, hasLength(1));

      item.updateFromDetail({
        'submissions': [
          {
            'review_status': 'revision_requested',
            'review_note': 'Foto rak 2 belum diunggah',
          }
        ],
        'comments': [
          {
            'author_name': 'HR Admin',
            'body': 'Mohon disegerakan.',
            'created_at': '2026-11-19T09:00:00Z',
          }
        ],
      });

      expect(item.status, TaskStatus.revisi);
      expect(item.revisionNote, 'Foto rak 2 belum diunggah');
      expect(item.comments, hasLength(1));
    });

    test('LeaveSummary and AdministrativeRequestItem parse API payloads correctly', () {
      final summaryJson = {
        'annual_quota': 12,
        'annual_used': 3.5,
        'annual_pending': 2.0,
        'annual_remaining': 8.5,
        'sick_days_used': 1.0,
        'overtime_hours_this_month': 4.5,
      };

      final summary = LeaveSummary.fromJson(summaryJson);
      expect(summary.annualQuota, 12);
      expect(summary.annualUsed, 3.5);
      expect(summary.annualPending, 2.0);
      expect(summary.annualRemaining, 8.5);
      expect(summary.sickDaysUsed, 1.0);
      expect(summary.overtimeHoursThisMonth, 4.5);

      final requestJson = {
        'id': 77,
        'employee_id': 12,
        'employee_name': 'Rina Pratiwi',
        'employee_number': 'EMP-001',
        'request_type': 'cuti',
        'category': 'tahunan',
        'start_date': '2026-12-01',
        'end_date': '2026-12-02',
        'day_portion': 'full',
        'day_count': 2.0,
        'reason': 'Acara keluarga di kampung halaman',
        'status': 'submitted',
        'approvals': [
          {
            'id': 1,
            'round': 1,
            'step_order': 1,
            'approver_role': 'supervisor',
            'approver_user_id': 5,
            'approver_name': 'Dimas Ardiansyah',
            'status': 'pending',
          },
          {
            'id': 2,
            'round': 1,
            'step_order': 2,
            'approver_role': 'hr',
            'approver_user_id': null,
            'status': 'pending',
          }
        ],
        'attachments': [
          {
            'id': 10,
            'kind': 'doctor_note',
            'original_name': 'surat_dokter.pdf',
            'mime_type': 'application/pdf',
            'size_bytes': 1048576,
            'download_url': '/api/v1/requests/attachments/10',
          }
        ],
      };

      final req = AdministrativeRequestItem.fromJson(requestJson);
      expect(req.id, 77);
      expect(req.employeeName, 'Rina Pratiwi');
      expect(req.requestType, 'cuti');
      expect(req.category, 'tahunan');
      expect(req.dayCount, 2.0);
      expect(req.status, 'submitted');
      expect(req.approvals, hasLength(2));
      expect(req.approvals.first.approverName, 'Dimas Ardiansyah');
      expect(req.approvals.first.status, 'pending');
      expect(req.attachments, hasLength(1));
      expect(req.attachments.first.kind, 'doctor_note');
    });

    test('SalaryStatementDetail parses itemized earnings and deductions into Payslip', () {
      final json = {
        'id': 101,
        'payroll_period_id': 1,
        'period': '2026-10',
        'pay_date': '2026-10-25',
        'employee_id': 1,
        'employee_name': 'Rina Pratiwi',
        'employee_number': 'HM-0001',
        'currency': 'IDR',
        'total_earnings': 6410000.0,
        'total_deductions': 347500.0,
        'net_salary': 6062500.0,
        'status': 'published',
        'flags': ['late_deduction'],
        'earnings': [
          {
            'id': 1,
            'kind': 'earning',
            'code': 'base_salary',
            'label': 'Gaji Pokok',
            'explanation': 'Sesuai kontrak',
            'amount': 5200000.0,
            'source': 'compensation',
            'sort_order': 1,
          },
          {
            'id': 2,
            'kind': 'earning',
            'code': 'transport',
            'label': 'Tunjangan Transport',
            'explanation': '22 hari kerja',
            'amount': 550000.0,
            'source': 'compensation',
            'sort_order': 2,
          },
          {
            'id': 3,
            'kind': 'earning',
            'code': 'meal',
            'label': 'Tunjangan Makan',
            'explanation': '22 hari kerja',
            'amount': 660000.0,
            'source': 'compensation',
            'sort_order': 3,
          },
        ],
        'deductions': [
          {
            'id': 10,
            'kind': 'deduction',
            'code': 'bpjs_kesehatan',
            'label': 'BPJS Kesehatan',
            'explanation': '1% gaji pokok',
            'amount': 52000.0,
            'source': 'compensation',
            'sort_order': 10,
          },
          {
            'id': 11,
            'kind': 'deduction',
            'code': 'bpjs_ketenagakerjaan',
            'label': 'BPJS Ketenagakerjaan',
            'explanation': 'JHT + JP',
            'amount': 156000.0,
            'source': 'compensation',
            'sort_order': 11,
          },
          {
            'id': 12,
            'kind': 'deduction',
            'code': 'pph21',
            'label': 'PPh 21',
            'explanation': 'Kategori A',
            'amount': 139500.0,
            'source': 'compensation',
            'sort_order': 12,
          },
        ],
      };

      final detail = SalaryStatementDetail.fromJson(json);
      expect(detail.summary.id, 101);
      expect(detail.summary.period, '2026-10');
      expect(detail.summary.netSalary, 6062500.0);
      expect(detail.earnings, hasLength(3));
      expect(detail.deductions, hasLength(3));
      expect(detail.summary.flags, contains('late_deduction'));

      final payslip = detail.toPayslip();
      expect(payslip.month, '2026-10');
      expect(payslip.gross, 6410000);
      expect(payslip.cut, 347500);
      expect(payslip.net, 6062500);
      expect(payslip.final_, isTrue);
    });
  });

  group('HrDashboardModels', () {
    test('parses HrDashboardSummary json correctly', () {
      final summary = HrDashboardSummary.fromJson({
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
      });

      expect(summary.totalEmployees, 214);
      expect(summary.attendance.present, 186);
      expect(summary.attendance.presentPercentage, 86.9);
      expect(summary.tasks.active, 42);
      expect(summary.approvals.pendingTotal, 4);
      expect(summary.security.incidentsToday, 3);
    });

    test('parses HrTrendItem and HrDivisionBreakdownItem', () {
      final trend = HrTrendItem.fromJson({
        'date': '2026-09-24',
        'day_label': '24',
        'day_name': 'Kamis, 24 Sep',
        'present_count': 185,
        'late_count': 6,
        'attendance_rate': 96.8,
      });
      expect(trend.dayLabel, '24');
      expect(trend.attendanceRate, 96.8);

      final div = HrDivisionBreakdownItem.fromJson({
        'division_id': 1,
        'name': 'Operasional',
        'total_employees': 80,
        'present_count': 76,
        'attendance_rate': 95.0,
      });
      expect(div.name, 'Operasional');
      expect(div.attendanceRate, 95.0);
    });

    test('parses LiveAttendanceItem and SecurityIncidentItem', () {
      final live = LiveAttendanceItem.fromJson({
        'employee_id': 10,
        'name': 'Budi Santoso',
        'initials': 'BS',
        'employee_number': 'HM-0012',
        'job_title': 'Staff Gudang',
        'division': 'Operasional',
        'time': '08:02',
        'place': 'Kantor Pusat',
        'state': 'dalam',
        'status_label': 'Hadir',
      });
      expect(live.name, 'Budi Santoso');
      expect(live.initials, 'BS');
      expect(live.state, 'dalam');

      final incident = SecurityIncidentItem.fromJson({
        'id': 1,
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
        'signals': [
          {'icon': 'mapPinOff', 'title': 'Aplikasi Fake GPS terdeteksi'},
        ],
        'status': 'pending_review',
      });
      expect(incident.name, 'Fajar Nugroho');
      expect(incident.high, isTrue);
      expect(incident.risk, 0.93);
    });
  });
}
