import '../data.dart';
import '../theme.dart';

class LeaveSummary {
  final int annualQuota;
  final double annualUsed;
  final double annualPending;
  final double annualRemaining;
  final double sickDaysUsed;
  final double overtimeHoursThisMonth;

  const LeaveSummary({
    required this.annualQuota,
    required this.annualUsed,
    required this.annualPending,
    required this.annualRemaining,
    required this.sickDaysUsed,
    required this.overtimeHoursThisMonth,
  });

  factory LeaveSummary.fromJson(Map<String, dynamic> json) => LeaveSummary(
        annualQuota: json['annual_quota'] as int? ?? 12,
        annualUsed: (json['annual_used'] as num?)?.toDouble() ?? 0.0,
        annualPending: (json['annual_pending'] as num?)?.toDouble() ?? 0.0,
        annualRemaining: (json['annual_remaining'] as num?)?.toDouble() ?? 12.0,
        sickDaysUsed: (json['sick_days_used'] as num?)?.toDouble() ?? 0.0,
        overtimeHoursThisMonth: (json['overtime_hours_this_month'] as num?)?.toDouble() ?? 0.0,
      );
}

class RequestApprovalSummary {
  final int id;
  final int round;
  final int stepOrder;
  final String approverRole;
  final int? approverUserId;
  final String? approverName;
  final String status;
  final String? note;
  final String? decidedAt;

  const RequestApprovalSummary({
    required this.id,
    required this.round,
    required this.stepOrder,
    required this.approverRole,
    this.approverUserId,
    this.approverName,
    required this.status,
    this.note,
    this.decidedAt,
  });

  factory RequestApprovalSummary.fromJson(Map<String, dynamic> json) => RequestApprovalSummary(
        id: json['id'] as int? ?? 0,
        round: json['round'] as int? ?? 1,
        stepOrder: json['step_order'] as int? ?? 1,
        approverRole: json['approver_role'] as String? ?? 'supervisor',
        approverUserId: json['approver_user_id'] as int?,
        approverName: json['approver_name'] as String?,
        status: json['status'] as String? ?? 'pending',
        note: json['note'] as String?,
        decidedAt: json['decided_at'] as String?,
      );
}

class RequestAttachmentSummary {
  final int id;
  final String kind;
  final String originalName;
  final String mimeType;
  final int sizeBytes;
  final String? downloadUrl;

  const RequestAttachmentSummary({
    required this.id,
    required this.kind,
    required this.originalName,
    required this.mimeType,
    required this.sizeBytes,
    this.downloadUrl,
  });

  factory RequestAttachmentSummary.fromJson(Map<String, dynamic> json) => RequestAttachmentSummary(
        id: json['id'] as int? ?? 0,
        kind: json['kind'] as String? ?? 'other',
        originalName: json['original_name'] as String? ?? '',
        mimeType: json['mime_type'] as String? ?? '',
        sizeBytes: json['size_bytes'] as int? ?? 0,
        downloadUrl: json['download_url'] as String?,
      );
}

class AdministrativeRequestItem {
  final int id;
  final int employeeId;
  final String employeeName;
  final String employeeNumber;
  final String requestType;
  final String? category;
  final String? specialReason;
  final String? startDate;
  final String? endDate;
  final String dayPortion;
  final double dayCount;
  final String? overtimeDate;
  final double? overtimeHours;
  final String reason;
  final String status;
  final String? submittedAt;
  final String? decidedAt;
  final String? cancelledAt;
  final List<RequestApprovalSummary> approvals;
  final List<RequestAttachmentSummary> attachments;

  const AdministrativeRequestItem({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.employeeNumber,
    required this.requestType,
    this.category,
    this.specialReason,
    this.startDate,
    this.endDate,
    this.dayPortion = 'full',
    this.dayCount = 1.0,
    this.overtimeDate,
    this.overtimeHours,
    required this.reason,
    required this.status,
    this.submittedAt,
    this.decidedAt,
    this.cancelledAt,
    this.approvals = const [],
    this.attachments = const [],
  });

  factory AdministrativeRequestItem.fromJson(Map<String, dynamic> json) {
    return AdministrativeRequestItem(
      id: json['id'] as int? ?? 0,
      employeeId: json['employee_id'] as int? ?? 0,
      employeeName: json['employee_name'] as String? ?? '',
      employeeNumber: json['employee_number'] as String? ?? '',
      requestType: json['request_type'] as String? ?? 'cuti',
      category: json['category'] as String?,
      specialReason: json['special_reason'] as String?,
      startDate: json['start_date'] as String?,
      endDate: json['end_date'] as String?,
      dayPortion: json['day_portion'] as String? ?? 'full',
      dayCount: (json['day_count'] as num?)?.toDouble() ?? 1.0,
      overtimeDate: json['overtime_date'] as String?,
      overtimeHours: (json['overtime_hours'] as num?)?.toDouble(),
      reason: json['reason'] as String? ?? '',
      status: json['status'] as String? ?? 'submitted',
      submittedAt: json['submitted_at'] as String?,
      decidedAt: json['decided_at'] as String?,
      cancelledAt: json['cancelled_at'] as String?,
      approvals: (json['approvals'] as List?)
              ?.map((a) => RequestApprovalSummary.fromJson(a as Map<String, dynamic>))
              .toList() ??
          const [],
      attachments: (json['attachments'] as List?)
              ?.map((att) => RequestAttachmentSummary.fromJson(att as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }

  LeaveReq toLeaveReq() {
    LeaveType t;
    switch (requestType) {
      case 'sakit':
        t = LeaveType.sakit;
        break;
      case 'dinas_luar':
        t = LeaveType.dinas;
        break;
      case 'izin':
        t = LeaveType.izin;
        break;
      case 'cuti':
      default:
        t = category == 'khusus' ? LeaveType.khusus : LeaveType.tahunan;
        break;
    }

    LeaveStatus s;
    switch (status) {
      case 'approved':
        s = LeaveStatus.disetujui;
        break;
      case 'rejected':
      case 'cancelled':
        s = LeaveStatus.ditolak;
        break;
      case 'in_review':
      case 'submitted':
      default:
        s = LeaveStatus.menunggu;
        break;
    }

    String rText;
    if (startDate != null && endDate != null) {
      final sDt = DateTime.tryParse(startDate!);
      final eDt = DateTime.tryParse(endDate!);
      if (sDt != null && eDt != null) {
        rText = sDt == eDt
            ? '${tglPendek(sDt)} · ${dayCount.toInt()} hari'
            : '${hariPendek[sDt.weekday - 1]}, ${sDt.day} sampai ${tglPendek(eDt)} · ${dayCount.toInt()} hari';
      } else {
        rText = '$startDate - $endDate (${dayCount.toInt()} hari)';
      }
    } else {
      rText = '${dayCount.toInt()} hari';
    }

    final stepList = <(String, String, Tone?)>[];
    stepList.add(('Diajukan $employeeName', submittedAt != null ? tglPendek(DateTime.tryParse(submittedAt!) ?? DateTime.now()) : 'Baru saja', null));
    for (final a in approvals) {
      final roleTitle = a.approverRole == 'supervisor' ? 'Atasan' : 'HR';
      final nameStr = a.approverName != null ? ' · ${a.approverName}' : '';
      Tone? tone;
      String detail;
      if (a.status == 'approved') {
        tone = Tone.success;
        detail = 'Disetujui';
      } else if (a.status == 'rejected') {
        tone = Tone.danger;
        detail = 'Ditolak';
      } else {
        tone = Tone.warning;
        detail = 'Menunggu';
      }
      stepList.add(('$roleTitle$nameStr', detail, tone));
    }

    final person = Person(
      employeeName.isNotEmpty ? employeeName : 'Karyawan',
      'Karyawan',
      employeeNumber.isNotEmpty ? employeeNumber : '-',
      employeeNumber.isNotEmpty ? employeeNumber : 'HM',
      dbId: employeeId > 0 ? employeeId : null,
    );

    return LeaveReq(
      id: id,
      type: t,
      range: rText,
      status: s,
      note: approvals.any((a) => a.note != null && a.note!.isNotEmpty)
          ? approvals.firstWhere((a) => a.note != null && a.note!.isNotEmpty).note!
          : '',
      reason: reason,
      who: person,
      steps: stepList,
    );
  }
}
