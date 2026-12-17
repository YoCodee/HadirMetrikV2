import '../data.dart';

class ClockTodayModel {
  ClockTodayModel({
    required this.date,
    this.serverTime,
    this.clockIn,
    this.clockOut,
    this.workedMinutes = 0,
    this.lateMinutes = 0,
    this.status = 'belum',
    this.insideArea,
    this.distanceM,
    this.shiftName,
    this.shiftStartTime,
    this.shiftEndTime,
    this.locationName,
    this.locationAddress,
    this.locationLat,
    this.locationLng,
    this.locationRadius,
  });

  factory ClockTodayModel.fromJson(Map<String, dynamic> json) {
    final shift = json['shift'] as Map<String, dynamic>?;
    final loc = json['work_location'] as Map<String, dynamic>?;

    DateTime? parseDt(dynamic val) {
      if (val == null) return null;
      try {
        return DateTime.parse(val.toString()).toLocal();
      } catch (_) {
        return null;
      }
    }

    return ClockTodayModel(
      date: json['date']?.toString() ?? '',
      serverTime: parseDt(json['server_time']),
      clockIn: parseDt(json['clock_in']),
      clockOut: parseDt(json['clock_out']),
      workedMinutes: (json['worked_minutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['late_minutes'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'belum',
      insideArea: json['inside_area'] as bool?,
      distanceM: (json['distance_m'] as num?)?.toInt(),
      shiftName: shift?['name']?.toString(),
      shiftStartTime: shift?['start_time']?.toString(),
      shiftEndTime: shift?['end_time']?.toString(),
      locationName: loc?['name']?.toString(),
      locationAddress: loc?['address']?.toString(),
      locationLat: (loc?['latitude'] as num?)?.toDouble(),
      locationLng: (loc?['longitude'] as num?)?.toDouble(),
      locationRadius: (loc?['radius_m'] as num?)?.toInt(),
    );
  }

  final String date;
  final DateTime? serverTime;
  final DateTime? clockIn;
  final DateTime? clockOut;
  final int workedMinutes;
  final int lateMinutes;
  final String status;
  final bool? insideArea;
  final int? distanceM;
  final String? shiftName;
  final String? shiftStartTime;
  final String? shiftEndTime;
  final String? locationName;
  final String? locationAddress;
  final double? locationLat;
  final double? locationLng;
  final int? locationRadius;

  String get shiftLabel {
    if (shiftName != null && shiftStartTime != null && shiftEndTime != null) {
      return '$shiftName $shiftStartTime - $shiftEndTime';
    }
    return shiftName ?? 'Shift Reguler 08.00 - 17.00';
  }

  String get locationLabel => locationName ?? 'Lokasi belum diatur';
}

class AttendanceSummaryModel {
  AttendanceSummaryModel({
    required this.month,
    required this.monthName,
    this.hadir = 0,
    this.terlambat = 0,
    this.absen = 0,
    this.cuti = 0,
    this.attended = 0,
    this.expected = 0,
    this.lateMinutesTotal = 0,
    this.workedMinutesTotal = 0,
    this.avgClockIn,
    this.score,
  });

  factory AttendanceSummaryModel.fromJson(Map<String, dynamic> json) => AttendanceSummaryModel(
        month: json['month']?.toString() ?? '',
        monthName: json['month_name']?.toString() ?? 'Bulan ini',
        hadir: (json['hadir'] as num?)?.toInt() ?? 0,
        terlambat: (json['terlambat'] as num?)?.toInt() ?? 0,
        absen: (json['absen'] as num?)?.toInt() ?? 0,
        cuti: (json['cuti'] as num?)?.toInt() ?? 0,
        attended: (json['attended'] as num?)?.toInt() ?? 0,
        expected: (json['expected'] as num?)?.toInt() ?? 0,
        lateMinutesTotal: (json['late_minutes_total'] as num?)?.toInt() ?? 0,
        workedMinutesTotal: (json['worked_minutes_total'] as num?)?.toInt() ?? 0,
        avgClockIn: json['avg_clock_in']?.toString(),
        score: (json['score'] as num?)?.toInt(),
      );

  final String month;
  final String monthName;
  final int hadir;
  final int terlambat;
  final int absen;
  final int cuti;
  final int attended;
  final int expected;
  final int lateMinutesTotal;
  final int workedMinutesTotal;
  final String? avgClockIn;
  final int? score;
}

class AttendanceStatsModel {
  AttendanceStatsModel({
    required this.range,
    this.score = 0,
    this.streak = 0,
    this.components = const [],
    this.badges = const [],
    this.insights = const [],
    this.avgClockIn,
    this.avgClockOut,
    this.dailyHours = const [0, 0, 0, 0, 0],
    this.weeklyLateLabels = const [],
    this.weeklyLateMinutes = const [],
  });

  factory AttendanceStatsModel.fromJson(Map<String, dynamic> json) => AttendanceStatsModel(
        range: json['range']?.toString() ?? 'month',
        score: (json['score'] as num?)?.toInt() ?? 0,
        streak: (json['streak'] as num?)?.toInt() ?? 0,
        avgClockIn: json['avg_clock_in']?.toString(),
        avgClockOut: json['avg_clock_out']?.toString(),
        dailyHours: [
          for (final h in (json['daily_hours'] as List? ?? const [0, 0, 0, 0, 0]))
            (h as num?)?.toDouble() ?? 0.0,
        ],
        weeklyLateLabels: [
          for (final l in (json['weekly_late_labels'] as List? ?? const []))
            l.toString(),
        ],
        weeklyLateMinutes: [
          for (final m in (json['weekly_late_minutes'] as List? ?? const []))
            (m as num?)?.toDouble() ?? 0.0,
        ],
        components: [
          for (final c in (json['components'] as List? ?? const []))
            if (c is Map<String, dynamic>)
              StatComponent(
                c['key']?.toString() ?? '',
                c['label']?.toString() ?? '',
                (c['score'] as num?)?.toInt() ?? 0,
                (c['max'] as num?)?.toInt() ?? 40,
                c['note']?.toString() ?? '',
              ),
        ],
        badges: [
          for (final b in (json['badges'] as List? ?? const []))
            if (b is Map<String, dynamic>)
              StatBadge(
                b['key']?.toString() ?? '',
                b['label']?.toString() ?? '',
                b['earned'] == true,
              ),
        ],
        insights: [
          for (final i in (json['insights'] as List? ?? const []))
            if (i is Map<String, dynamic>)
              StatInsight(
                i['icon']?.toString() ?? 'info',
                i['text']?.toString() ?? '',
              ),
        ],
      );

  final String range;
  final int score;
  final int streak;
  final String? avgClockIn;
  final String? avgClockOut;
  final List<double> dailyHours;
  final List<String> weeklyLateLabels;
  final List<double> weeklyLateMinutes;
  final List<StatComponent> components;
  final List<StatBadge> badges;
  final List<StatInsight> insights;
}

class StatComponent {
  const StatComponent(this.key, this.label, this.score, this.max, this.note);
  final String key, label, note;
  final int score, max;
}

class StatBadge {
  const StatBadge(this.key, this.label, this.earned);
  final String key, label;
  final bool earned;
}

class StatInsight {
  const StatInsight(this.icon, this.text);
  final String icon, text;
}

class AppNotificationModel {
  AppNotificationModel({
    required this.id,
    required this.category,
    required this.title,
    this.body,
    this.read = false,
    this.createdAt,
  });

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) => AppNotificationModel(
        id: (json['id'] as num?)?.toInt() ?? 0,
        category: json['category']?.toString() ?? 'sistem',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString(),
        read: json['read'] == true,
        createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString())?.toLocal() : null,
      );

  final int id;
  final String category;
  final String title;
  final String? body;
  final bool read;
  final DateTime? createdAt;

  Notif toNotif() {
    final now = DateTime.now();
    final d = createdAt ?? now;
    final isToday = d.year == now.year && d.month == now.month && d.day == now.day;
    final isYesterday = now.difference(d).inDays == 1 || (now.day - d.day == 1 && now.month == d.month && now.year == d.year);
    final group = isToday ? 'HARI INI' : (isYesterday ? 'KEMARIN' : 'SEBELUMNYA');
    final time = isToday || isYesterday
        ? '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}'
        : '${d.day} ${bulanPendek[d.month - 1]}';

    NCat nCat;
    switch (category) {
      case 'absensi':
        nCat = NCat.absensi;
        break;
      case 'tugas':
        nCat = NCat.tugas;
        break;
      case 'gaji':
        nCat = NCat.gaji;
        break;
      case 'pengajuan':
        nCat = NCat.pengajuan;
        break;
      case 'keamanan':
        nCat = NCat.keamanan;
        break;
      default:
        nCat = NCat.info;
    }
    return Notif(
      nCat,
      title,
      body ?? '',
      time,
      group,
      read: read,
      id: id,
    );
  }
}
