class HrAttendanceMetric {
  const HrAttendanceMetric({
    required this.present,
    required this.presentPercentage,
    required this.late,
    required this.latePercentage,
    required this.absent,
    required this.absentPercentage,
    required this.onLeave,
    required this.onLeavePercentage,
    required this.notCheckedOut,
  });

  final int present;
  final double presentPercentage;
  final int late;
  final double latePercentage;
  final int absent;
  final double absentPercentage;
  final int onLeave;
  final double onLeavePercentage;
  final int notCheckedOut;

  factory HrAttendanceMetric.fromJson(Map<String, dynamic> json) => HrAttendanceMetric(
        present: (json['present'] as num?)?.toInt() ?? 0,
        presentPercentage: (json['present_percentage'] as num?)?.toDouble() ?? 0.0,
        late: (json['late'] as num?)?.toInt() ?? 0,
        latePercentage: (json['late_percentage'] as num?)?.toDouble() ?? 0.0,
        absent: (json['absent'] as num?)?.toInt() ?? 0,
        absentPercentage: (json['absent_percentage'] as num?)?.toDouble() ?? 0.0,
        onLeave: (json['on_leave'] as num?)?.toInt() ?? 0,
        onLeavePercentage: (json['on_leave_percentage'] as num?)?.toDouble() ?? 0.0,
        notCheckedOut: (json['not_checked_out'] as num?)?.toInt() ?? 0,
      );
}

class HrTasksMetric {
  const HrTasksMetric({
    required this.active,
    required this.dueToday,
    required this.pendingReview,
  });

  final int active;
  final int dueToday;
  final int pendingReview;

  factory HrTasksMetric.fromJson(Map<String, dynamic> json) => HrTasksMetric(
        active: (json['active'] as num?)?.toInt() ?? 0,
        dueToday: (json['due_today'] as num?)?.toInt() ?? 0,
        pendingReview: (json['pending_review'] as num?)?.toInt() ?? 0,
      );
}

class HrApprovalsMetric {
  const HrApprovalsMetric({
    required this.pendingTotal,
    required this.pendingLeave,
    required this.pendingOvertime,
    required this.pendingPermit,
  });

  final int pendingTotal;
  final int pendingLeave;
  final int pendingOvertime;
  final int pendingPermit;

  factory HrApprovalsMetric.fromJson(Map<String, dynamic> json) => HrApprovalsMetric(
        pendingTotal: (json['pending_total'] as num?)?.toInt() ?? 0,
        pendingLeave: (json['pending_leave'] as num?)?.toInt() ?? 0,
        pendingOvertime: (json['pending_overtime'] as num?)?.toInt() ?? 0,
        pendingPermit: (json['pending_permit'] as num?)?.toInt() ?? 0,
      );
}

class HrSecurityMetric {
  const HrSecurityMetric({
    required this.incidentsToday,
    required this.mockLocationCount,
    required this.fakeGpsCount,
  });

  final int incidentsToday;
  final int mockLocationCount;
  final int fakeGpsCount;

  factory HrSecurityMetric.fromJson(Map<String, dynamic> json) => HrSecurityMetric(
        incidentsToday: (json['incidents_today'] as num?)?.toInt() ?? 0,
        mockLocationCount: (json['mock_location_count'] as num?)?.toInt() ?? 0,
        fakeGpsCount: (json['fake_gps_count'] as num?)?.toInt() ?? 0,
      );
}

class HrDashboardSummary {
  const HrDashboardSummary({
    required this.date,
    this.dateSubtitle = '',
    this.generatedAt = '',
    required this.totalEmployees,
    required this.attendance,
    required this.tasks,
    required this.approvals,
    required this.security,
  });

  final String date;
  final String dateSubtitle;
  final String generatedAt;
  final int totalEmployees;
  final HrAttendanceMetric attendance;
  final HrTasksMetric tasks;
  final HrApprovalsMetric approvals;
  final HrSecurityMetric security;

  factory HrDashboardSummary.fromJson(Map<String, dynamic> json) => HrDashboardSummary(
        date: json['date'] as String? ?? '',
        dateSubtitle: json['date_subtitle'] as String? ?? '',
        generatedAt: json['generated_at'] as String? ?? '',
        totalEmployees: (json['total_employees'] as num?)?.toInt() ?? 0,
        attendance: HrAttendanceMetric.fromJson((json['attendance'] as Map<String, dynamic>?) ?? {}),
        tasks: HrTasksMetric.fromJson((json['tasks'] as Map<String, dynamic>?) ?? {}),
        approvals: HrApprovalsMetric.fromJson((json['approvals'] as Map<String, dynamic>?) ?? {}),
        security: HrSecurityMetric.fromJson((json['security'] as Map<String, dynamic>?) ?? {}),
      );
}

class HrTrendItem {
  const HrTrendItem({
    required this.date,
    required this.dayLabel,
    required this.dayName,
    required this.presentCount,
    required this.lateCount,
    required this.attendanceRate,
  });

  final String date;
  final String dayLabel;
  final String dayName;
  final int presentCount;
  final int lateCount;
  final double attendanceRate;

  factory HrTrendItem.fromJson(Map<String, dynamic> json) => HrTrendItem(
        date: json['date'] as String? ?? '',
        dayLabel: json['day_label'] as String? ?? '',
        dayName: json['day_name'] as String? ?? '',
        presentCount: (json['present_count'] as num?)?.toInt() ?? 0,
        lateCount: (json['late_count'] as num?)?.toInt() ?? 0,
        attendanceRate: (json['attendance_rate'] as num?)?.toDouble() ?? 0.0,
      );
}

class HrDivisionBreakdownItem {
  const HrDivisionBreakdownItem({
    required this.divisionId,
    required this.name,
    required this.totalEmployees,
    required this.presentCount,
    required this.attendanceRate,
  });

  final int divisionId;
  final String name;
  final int totalEmployees;
  final int presentCount;
  final double attendanceRate;

  factory HrDivisionBreakdownItem.fromJson(Map<String, dynamic> json) => HrDivisionBreakdownItem(
        divisionId: (json['division_id'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? '',
        totalEmployees: (json['total_employees'] as num?)?.toInt() ?? 0,
        presentCount: (json['present_count'] as num?)?.toInt() ?? 0,
        attendanceRate: (json['attendance_rate'] as num?)?.toDouble() ?? 0.0,
      );
}

class LiveAttendanceItem {
  const LiveAttendanceItem({
    required this.employeeId,
    this.userId,
    required this.name,
    required this.initials,
    required this.employeeNumber,
    required this.jobTitle,
    required this.division,
    this.clockIn,
    this.clockOut,
    required this.time,
    required this.place,
    required this.state,
    required this.statusLabel,
    this.distance,
    this.latitude,
    this.longitude,
    this.officeLat,
    this.officeLng,
    this.officeRadiusM = 100,
  });

  final int employeeId;
  final int? userId;
  final String name;
  final String initials;
  final String employeeNumber;
  final String jobTitle;
  final String division;
  final String? clockIn;
  final String? clockOut;
  final String time;
  final String place;
  final String state;
  final String statusLabel;
  final String? distance;
  final double? latitude;
  final double? longitude;
  final double? officeLat;
  final double? officeLng;
  final int officeRadiusM;

  factory LiveAttendanceItem.fromJson(Map<String, dynamic> json) => LiveAttendanceItem(
        employeeId: (json['employee_id'] as num?)?.toInt() ?? 0,
        userId: (json['user_id'] as num?)?.toInt(),
        name: json['name'] as String? ?? '',
        initials: json['initials'] as String? ?? 'HM',
        employeeNumber: json['employee_number'] as String? ?? '',
        jobTitle: json['job_title'] as String? ?? '',
        division: json['division'] as String? ?? '',
        clockIn: json['clock_in'] as String?,
        clockOut: json['clock_out'] as String?,
        time: json['time'] as String? ?? '--:--',
        place: json['place'] as String? ?? 'Kantor Pusat',
        state: json['state'] as String? ?? 'dalam',
        statusLabel: json['status_label'] as String? ?? 'Hadir',
        distance: json['distance'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        officeLat: (json['office_lat'] as num?)?.toDouble(),
        officeLng: (json['office_lng'] as num?)?.toDouble(),
        officeRadiusM: (json['office_radius_m'] as num?)?.toInt() ?? 100,
      );
}

class SecurityIncidentItem {
  const SecurityIncidentItem({
    required this.id,
    required this.eventType,
    required this.name,
    required this.initials,
    required this.employeeNumber,
    required this.role,
    required this.division,
    required this.time,
    required this.place,
    required this.reason,
    required this.risk,
    required this.high,
    required this.device,
    required this.os,
    required this.signals,
    required this.status,
    this.latitude,
    this.longitude,
  });

  final int id;
  final String eventType;
  final String name;
  final String initials;
  final String employeeNumber;
  final String role;
  final String division;
  final String time;
  final String place;
  final String reason;
  final double risk;
  final bool high;
  final String device;
  final String os;
  final List<Map<String, dynamic>> signals;
  final String status;
  final double? latitude;
  final double? longitude;

  factory SecurityIncidentItem.fromJson(Map<String, dynamic> json) {
    final who = (json['who'] as Map<String, dynamic>?) ?? {};
    final signalsList = (json['signals'] as List<dynamic>?)
            ?.map((e) => e is Map<String, dynamic> ? e : <String, dynamic>{})
            .toList() ??
        [];

    return SecurityIncidentItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      eventType: json['event_type'] as String? ?? 'security_incident',
      name: who['name'] as String? ?? 'Karyawan',
      initials: who['initials'] as String? ?? 'HM',
      employeeNumber: who['employee_number'] as String? ?? '',
      role: who['role'] as String? ?? 'Karyawan',
      division: who['division'] as String? ?? 'Umum',
      time: json['time'] as String? ?? '--:--',
      place: json['place'] as String? ?? 'Kantor Pusat',
      reason: json['reason'] as String? ?? '',
      risk: (json['risk'] as num?)?.toDouble() ?? 0.8,
      high: json['high'] as bool? ?? false,
      device: json['device'] as String? ?? 'Android',
      os: json['os'] as String? ?? 'Android 14',
      signals: signalsList,
      status: json['status'] as String? ?? 'pending_review',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}

// ---------------------- New Dynamic HR Dashboard Models ----------------------

class HrDivisionHeatmap {
  const HrDivisionHeatmap({
    required this.days,
    required this.divisions,
  });

  final List<String> days;
  final List<HrDivisionHeatmapItem> divisions;

  factory HrDivisionHeatmap.fromJson(Map<String, dynamic> json) => HrDivisionHeatmap(
        days: (json['days'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
        divisions: (json['divisions'] as List<dynamic>?)
                ?.map((e) => HrDivisionHeatmapItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
      );
}

class HrDivisionHeatmapItem {
  const HrDivisionHeatmapItem({
    required this.divisionId,
    required this.name,
    required this.rates,
    required this.avgRate,
  });

  final int divisionId;
  final String name;
  final List<int> rates;
  final int avgRate;

  factory HrDivisionHeatmapItem.fromJson(Map<String, dynamic> json) => HrDivisionHeatmapItem(
        divisionId: (json['division_id'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? '',
        rates: (json['rates'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? [],
        avgRate: (json['avg_rate'] as num?)?.toInt() ?? 0,
      );
}

class HrWorkHoursSummary {
  const HrWorkHoursSummary({
    required this.avgHours,
    required this.distributionBars,
    required this.lightCount,
    required this.normalCount,
    required this.heavyCount,
    required this.stackPercentages,
  });

  final double avgHours;
  final List<int> distributionBars;
  final int lightCount;
  final int normalCount;
  final int heavyCount;
  final List<double> stackPercentages;

  factory HrWorkHoursSummary.fromJson(Map<String, dynamic> json) => HrWorkHoursSummary(
        avgHours: (json['avg_hours'] as num?)?.toDouble() ?? 8.0,
        distributionBars: (json['distribution_bars'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            [0, 0, 0, 0, 0, 0, 0],
        lightCount: (json['light_count'] as num?)?.toInt() ?? 0,
        normalCount: (json['normal_count'] as num?)?.toInt() ?? 0,
        heavyCount: (json['heavy_count'] as num?)?.toInt() ?? 0,
        stackPercentages: (json['stack_percentages'] as List<dynamic>?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            [0.1, 0.8, 0.1],
      );
}

class HrDivisionWorkHour {
  const HrDivisionWorkHour({
    required this.division,
    required this.hours,
    required this.ratio,
  });

  final String division;
  final double hours;
  final double ratio;

  factory HrDivisionWorkHour.fromJson(Map<String, dynamic> json) => HrDivisionWorkHour(
        division: json['division'] as String? ?? '',
        hours: (json['hours'] as num?)?.toDouble() ?? 8.0,
        ratio: (json['ratio'] as num?)?.toDouble() ?? 0.8,
      );
}

class HrWorkHourPeaks {
  const HrWorkHourPeaks({
    required this.inPeak,
    required this.inPercentage,
    required this.avgIn,
    required this.outPeak,
    required this.outPercentage,
    required this.avgOut,
  });

  final String inPeak;
  final String inPercentage;
  final String avgIn;
  final String outPeak;
  final String outPercentage;
  final String avgOut;

  factory HrWorkHourPeaks.fromJson(Map<String, dynamic> json) => HrWorkHourPeaks(
        inPeak: json['in_peak'] as String? ?? '07.45 - 08.00',
        inPercentage: json['in_percentage'] as String? ?? '40%',
        avgIn: json['avg_in'] as String? ?? '07.55',
        outPeak: json['out_peak'] as String? ?? '17.00 - 17.15',
        outPercentage: json['out_percentage'] as String? ?? '38%',
        avgOut: json['avg_out'] as String? ?? '17.05',
      );
}

class HrWorkHourPersonItem {
  const HrWorkHourPersonItem({
    required this.name,
    required this.hours,
    required this.note,
  });

  final String name;
  final String hours;
  final String note;

  factory HrWorkHourPersonItem.fromJson(Map<String, dynamic> json) => HrWorkHourPersonItem(
        name: json['name'] as String? ?? '',
        hours: json['hours'] as String? ?? '',
        note: json['note'] as String? ?? '',
      );
}

class HrBurnoutRiskItem {
  const HrBurnoutRiskItem({
    required this.name,
    required this.score,
    required this.reason,
  });

  final String name;
  final double score;
  final String reason;

  factory HrBurnoutRiskItem.fromJson(Map<String, dynamic> json) => HrBurnoutRiskItem(
        name: json['name'] as String? ?? '',
        score: (json['score'] as num?)?.toDouble() ?? 0.5,
        reason: json['reason'] as String? ?? '',
      );
}

class HrWorkHoursReport {
  const HrWorkHoursReport({
    required this.summary,
    required this.perDivision,
    required this.peaks,
    required this.lateNightCount,
    required this.excessiveOvertime,
    required this.undertime,
    required this.burnoutRisks,
  });

  final HrWorkHoursSummary summary;
  final List<HrDivisionWorkHour> perDivision;
  final HrWorkHourPeaks peaks;
  final int lateNightCount;
  final List<HrWorkHourPersonItem> excessiveOvertime;
  final List<HrWorkHourPersonItem> undertime;
  final List<HrBurnoutRiskItem> burnoutRisks;

  factory HrWorkHoursReport.fromJson(Map<String, dynamic> json) => HrWorkHoursReport(
        summary: HrWorkHoursSummary.fromJson((json['summary'] as Map<String, dynamic>?) ?? {}),
        perDivision: (json['per_division'] as List<dynamic>?)
                ?.map((e) => HrDivisionWorkHour.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        peaks: HrWorkHourPeaks.fromJson((json['peaks'] as Map<String, dynamic>?) ?? {}),
        lateNightCount: (json['late_night_count'] as num?)?.toInt() ?? 0,
        excessiveOvertime: (json['excessive_overtime'] as List<dynamic>?)
                ?.map((e) => HrWorkHourPersonItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        undertime: (json['undertime'] as List<dynamic>?)
                ?.map((e) => HrWorkHourPersonItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        burnoutRisks: (json['burnout_risks'] as List<dynamic>?)
                ?.map((e) => HrBurnoutRiskItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
      );
}

class HrActivityItem {
  const HrActivityItem({
    required this.id,
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.createdAt,
  });

  final String id;
  final String icon;
  final String tone;
  final String title;
  final String subtitle;
  final String createdAt;

  factory HrActivityItem.fromJson(Map<String, dynamic> json) => HrActivityItem(
        id: json['id'] as String? ?? '',
        icon: json['icon'] as String? ?? 'info',
        tone: json['tone'] as String? ?? 'info',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        createdAt: json['created_at'] as String? ?? '',
      );
}

class HrNamedItem {
  const HrNamedItem({
    required this.id,
    required this.name,
  });

  final int id;
  final String name;

  factory HrNamedItem.fromJson(Map<String, dynamic> json) => HrNamedItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? '',
      );
}

class HrFiltersData {
  const HrFiltersData({
    required this.divisions,
    required this.locations,
  });

  final List<HrNamedItem> divisions;
  final List<HrNamedItem> locations;

  factory HrFiltersData.fromJson(Map<String, dynamic> json) => HrFiltersData(
        divisions: (json['divisions'] as List<dynamic>?)
                ?.map((e) => HrNamedItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        locations: (json['locations'] as List<dynamic>?)
                ?.map((e) => HrNamedItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
      );
}
