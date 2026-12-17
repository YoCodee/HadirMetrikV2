import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'theme.dart';

// ---------------------------------------------------------------- format

/// `6582500` -> `Rp 6.582.500`, negatives -> `-Rp 50.000`.
String rp(int v, {bool sign = false}) {
  final s = _dots(v.abs());
  if (v < 0) return '-Rp $s';
  return sign ? '+Rp $s' : 'Rp $s';
}

String _dots(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

String num0(int v) => _dots(v);

/// `07.58`
String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

/// `8 j 57 m`
String dur(Duration d) => '${d.inHours} j ${d.inMinutes.remainder(60)} m';

const hariPanjang = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const hariPendek = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const bulanPendek = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

/// `Rabu, 7 Oktober 2026`
String tanggal(DateTime d) => '${hariPanjang[d.weekday - 1]}, ${d.day} ${bulan[d.month - 1]} ${d.year}';

/// `Sel, 6 Okt`
String tglPendek(DateTime d) => '${hariPendek[d.weekday - 1]}, ${d.day} ${bulanPendek[d.month - 1]}';

/// Spells out rupiah amounts for payslips: 6482500 -> "Enam juta empat ratus ...".
String terbilang(int n) {
  const s = ['', 'satu', 'dua', 'tiga', 'empat', 'lima', 'enam', 'tujuh', 'delapan', 'sembilan', 'sepuluh', 'sebelas'];
  String f(int x) {
    if (x < 12) return s[x];
    if (x < 20) return '${f(x - 10)} belas';
    if (x < 100) return '${f(x ~/ 10)} puluh ${f(x % 10)}';
    if (x < 200) return 'seratus ${f(x - 100)}';
    if (x < 1000) return '${f(x ~/ 100)} ratus ${f(x % 100)}';
    if (x < 2000) return 'seribu ${f(x - 1000)}';
    if (x < 1000000) return '${f(x ~/ 1000)} ribu ${f(x % 1000)}';
    if (x < 1000000000) return '${f(x ~/ 1000000)} juta ${f(x % 1000000)}';
    return '${f(x ~/ 1000000000)} miliar ${f(x % 1000000000)}';
  }

  final out = f(n).trim().replaceAll(RegExp(r'\s+'), ' ');
  return '${out[0].toUpperCase()}${out.substring(1)} rupiah';
}

// ---------------------------------------------------------------- people

class Person {
  const Person(
    this.name,
    this.role,
    this.division,
    this.id, {
    this.status = Att.hadir,
    this.score,
    this.faceOk = true,
    this.location = 'Kantor Pusat',
    this.dbId,
    this.email,
    this.invitationToken,
    this.invitationUrl,
  });
  final String name, role, division, id, location;
  final Att status;
  final int? score;
  final bool faceOk;
  final int? dbId;
  final String? email;
  final String? invitationToken;
  final String? invitationUrl;
  String get initials => name.split(' ').take(2).map((w) => w[0]).join();
}

// ---------------------------------------------------------------- attendance

enum Att {
  hadir('Hadir', LucideIcons.circleCheck, Tone.success, C.accent),
  terlambat('Terlambat', LucideIcons.clock, Tone.warning, C.warning),
  absen('Absen', LucideIcons.circleX, Tone.danger, C.danger),
  cuti('Cuti', LucideIcons.plane, Tone.info, C.info),
  menunggu('Menunggu', LucideIcons.hourglass, Tone.warning, C.warning);

  const Att(this.label, this.icon, this.tone, this.dot);
  final String label;
  final IconData icon;
  final Tone tone;
  final Color dot;
}

class AttDay {
  const AttDay(
    this.day,
    this.status, {
    this.year,
    this.month = 10,
    this.inT,
    this.outT,
    this.note,
    this.lateMin = 0,
    this.overtime = 0,
    this.workedMinutes,
    this.latitude,
    this.longitude,
  });
  final int day, month;
  final int? year;
  final Att status;
  final String? inT, outT, note;
  final int lateMin, overtime;
  final int? workedMinutes;
  final double? latitude, longitude;
  DateTime get date => DateTime(year ?? 2026, month, day);
  Duration get worked {
    if (workedMinutes != null && workedMinutes! > 0) return Duration(minutes: workedMinutes!);
    if (inT == null || outT == null) return Duration.zero;
    try {
      Duration p(String s) => Duration(hours: int.parse(s.substring(0, 2)), minutes: int.parse(s.substring(3)));
      final d = p(outT!) - p(inT!);
      return d.isNegative ? Duration.zero : d;
    } catch (_) {
      return Duration.zero;
    }
  }

  factory AttDay.fromJson(Map<String, dynamic> j) {
    final dStr = j['date'] as String? ?? '';
    final dt = DateTime.tryParse(dStr) ?? DateTime.now();
    final statusStr = j['status'] as String? ?? 'absen';
    Att att;
    switch (statusStr) {
      case 'hadir':
        att = Att.hadir;
        break;
      case 'terlambat':
        att = Att.terlambat;
        break;
      case 'cuti':
      case 'sakit':
      case 'dinas':
      case 'izin':
        att = Att.cuti;
        break;
      default:
        att = Att.absen;
    }
    String? inTime;
    if (j['clock_in'] != null) {
      final cIn = DateTime.tryParse(j['clock_in']);
      if (cIn != null) inTime = '${cIn.hour.toString().padLeft(2, '0')}.${cIn.minute.toString().padLeft(2, '0')}';
    }
    String? outTime;
    if (j['clock_out'] != null) {
      final cOut = DateTime.tryParse(j['clock_out']);
      if (cOut != null) outTime = '${cOut.hour.toString().padLeft(2, '0')}.${cOut.minute.toString().padLeft(2, '0')}';
    }
    return AttDay(
      dt.day,
      att,
      year: dt.year,
      month: dt.month,
      inT: inTime,
      outT: outTime,
      lateMin: (j['late_minutes'] as num?)?.toInt() ?? 0,
      overtime: ((j['overtime_hours'] as num?)?.toDouble() ?? 0).round(),
      workedMinutes: (j['worked_minutes'] as num?)?.toInt(),
      latitude: (j['latitude'] as num?)?.toDouble(),
      longitude: (j['longitude'] as num?)?.toDouble(),
      note: j['leave'] != null ? (j['leave']['reason'] as String?) : null,
    );
  }
}

// ---------------------------------------------------------------- tasks

enum Prio {
  tinggi('Tinggi', Tone.danger),
  sedang('Sedang', Tone.warning),
  rendah('Rendah', Tone.success);

  const Prio(this.label, this.tone);
  final String label;
  final Tone tone;
}

enum TaskStatus {
  proses('Dalam Proses', LucideIcons.refreshCw, Tone.info),
  review('Menunggu', LucideIcons.hourglass, Tone.warning),
  revisi('Revisi', LucideIcons.rotateCcw, Tone.warning),
  selesai('Selesai', LucideIcons.circleCheck, Tone.success),
  terlambat('Terlambat', LucideIcons.clockAlert, Tone.danger);

  const TaskStatus(this.label, this.icon, this.tone);
  final String label;
  final IconData icon;
  final Tone tone;
}

class CheckItem {
  CheckItem(this.label, [this.done = false]);
  final String label;
  bool done;
}

class Comment {
  const Comment(this.who, this.text, this.time);
  final String who, text, time;
}

class TaskItem {
  TaskItem({
    this.id,
    this.assignmentId,
    required this.title,
    required this.desc,
    required this.prio,
    required this.status,
    required this.deadline,
    required this.from,
    this.fromRole = 'HR',
    this.overdue = false,
    this.dueToday = false,
    this.progress = 0,
    this.attachments = const [],
    List<CheckItem>? checklist,
    List<Comment>? comments,
    this.created = 'Sen, 5 Okt 2026',
    this.remaining = '',
    this.revisionNote,
    this.assignees = const ['Rina Pratiwi'],
    this.division = 'Operasional',
    this.requiresPhotoProof = false,
    this.dueAt,
    this.createdAt,
    this.submissionStatus,
    this.reviewRating,
  })  : checklist = checklist ?? [],
        comments = comments ?? [];

  final int? id;
  final int? assignmentId;
  final String title, desc, deadline, from, fromRole, created, division;
  String remaining;
  final Prio prio;
  TaskStatus status;
  bool overdue, dueToday;
  double progress;
  List<(String, String)> attachments;
  final List<CheckItem> checklist;
  final List<Comment> comments;
  final List<String> assignees;
  String? revisionNote;
  final bool requiresPhotoProof;
  final DateTime? dueAt;
  final DateTime? createdAt;
  String? submissionStatus;
  int? reviewRating;

  static Prio prioFrom(String? p) => switch (p?.toLowerCase()) {
        'high' || 'urgent' => Prio.tinggi,
        'medium' => Prio.sedang,
        _ => Prio.rendah,
      };

  static TaskStatus statusFrom(String? status, {bool isOverdue = false}) => switch (status?.toLowerCase()) {
        'submitted' || 'under_review' => TaskStatus.review,
        'revision_required' || 'revision_requested' => TaskStatus.revisi,
        'completed' || 'closed' || 'cancelled' => TaskStatus.selesai,
        _ => isOverdue ? TaskStatus.terlambat : TaskStatus.proses,
      };

  static String formatDateTime(DateTime dt) {
    const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final d = days[dt.weekday - 1];
    final m = months[dt.month - 1];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d, ${dt.day} $m, $hh.$mm';
  }

  static String formatRemaining(DateTime due, DateTime ref) {
    final diff = due.difference(ref);
    if (diff.isNegative) {
      final abs = diff.abs();
      if (abs.inDays > 0) return 'Lewat ${abs.inDays} hari';
      if (abs.inHours > 0) return 'Lewat ${abs.inHours} jam';
      return 'Lewat ${abs.inMinutes} mnt';
    } else {
      if (diff.inDays > 0) return 'Sisa ${diff.inDays} hari';
      if (diff.inHours > 0) return 'Sisa ${diff.inHours} jam';
      return 'Sisa ${diff.inMinutes} mnt';
    }
  }

  factory TaskItem.fromApi(Map<String, dynamic> json, [DateTime? referenceNow]) {
    final taskData = json['task'] is Map<String, dynamic> ? json['task'] as Map<String, dynamic> : json;
    final assignData = json['assignment'] is Map<String, dynamic> ? json['assignment'] as Map<String, dynamic> : null;

    final id = taskData['id'] as int? ?? 0;
    final title = taskData['title'] as String? ?? 'Tugas #$id';
    final desc = taskData['description'] as String? ?? '';
    final prio = prioFrom(taskData['priority'] as String?);
    final requiresPhoto = taskData['requires_photo_proof'] == true;

    final dueAt = taskData['due_at'] != null ? DateTime.tryParse(taskData['due_at'].toString())?.toLocal() : null;
    final createdAt = taskData['created_at'] != null ? DateTime.tryParse(taskData['created_at'].toString())?.toLocal() : null;

    final now = referenceNow ?? DateTime.now();
    final isOverdue = dueAt != null && now.isAfter(dueAt);
    final isToday = dueAt != null && dueAt.year == now.year && dueAt.month == now.month && dueAt.day == now.day;

    final assignStatus = assignData?['status'] as String? ?? 'assigned';
    final status = statusFrom(assignStatus, isOverdue: isOverdue);

    final progressPct = (assignData?['progress_percent'] as num?)?.toDouble() ?? 0.0;
    final progress = (progressPct / 100.0).clamp(0.0, 1.0);

    final rawChecklist = assignData?['checklist'];
    final checkItems = <CheckItem>[];
    if (rawChecklist is List) {
      for (final item in rawChecklist) {
        if (item is Map) {
          checkItems.add(CheckItem(item['label']?.toString() ?? '', item['done'] == true));
        } else if (item is String) {
          checkItems.add(CheckItem(item, false));
        }
      }
    }

    final deadlineStr = dueAt != null ? formatDateTime(dueAt) : 'Tanpa tenggat';
    final createdStr = createdAt != null ? formatDateTime(createdAt) : 'Hari ini';
    final remainingStr = dueAt != null ? formatRemaining(dueAt, now) : '';

    return TaskItem(
      id: id,
      assignmentId: assignData?['id'] as int?,
      title: title,
      desc: desc,
      prio: prio,
      status: status,
      deadline: deadlineStr,
      from: 'HR',
      fromRole: 'HR Operasional',
      overdue: isOverdue,
      dueToday: isToday,
      progress: progress,
      checklist: checkItems,
      created: createdStr,
      remaining: remainingStr,
      requiresPhotoProof: requiresPhoto,
      dueAt: dueAt,
      createdAt: createdAt,
    );
  }

  factory TaskItem.fromHrApi(Map<String, dynamic> json, [DateTime? referenceNow]) {
    final id = json['id'] as int? ?? 0;
    final title = json['title'] as String? ?? 'Tugas #$id';
    final desc = json['description'] as String? ?? '';
    final prio = prioFrom(json['priority'] as String?);
    final requiresPhoto = json['requires_photo_proof'] == true;

    final dueAt = json['due_at'] != null ? DateTime.tryParse(json['due_at'].toString())?.toLocal() : null;
    final createdAt = json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString())?.toLocal() : null;

    final now = referenceNow ?? DateTime.now();
    final isOverdue = dueAt != null && now.isAfter(dueAt);
    final isToday = dueAt != null && dueAt.year == now.year && dueAt.month == now.month && dueAt.day == now.day;

    final taskStatusStr = json['status'] as String? ?? 'assigned';
    final rawAssignments = json['assignments'];
    final assigneeNames = <String>[];
    final assignStatuses = <String>[];
    double totalProgress = 0;
    int assignCount = 0;
    int? firstAssignmentId;

    if (rawAssignments is List) {
      for (final a in rawAssignments) {
        if (a is Map<String, dynamic>) {
          firstAssignmentId ??= a['id'] as int?;
          final name = a['employee_name'] as String? ?? 'Karyawan';
          assigneeNames.add(name);
          final aSt = a['status']?.toString().toLowerCase() ?? '';
          if (aSt.isNotEmpty) assignStatuses.add(aSt);
          final p = (a['progress_percent'] as num?)?.toDouble() ?? 0.0;
          totalProgress += p;
          assignCount++;
        }
      }
    }

    var status = statusFrom(taskStatusStr, isOverdue: isOverdue);
    if (status != TaskStatus.selesai && assignStatuses.isNotEmpty) {
      if (assignStatuses.every((s) => s == 'completed' || s == 'cancelled')) {
        status = TaskStatus.selesai;
      } else if (assignStatuses.any((s) => s == 'submitted' || s == 'under_review')) {
        status = TaskStatus.review;
      } else if (assignStatuses.any((s) => s == 'revision_required' || s == 'revision_requested')) {
        status = TaskStatus.revisi;
      }
    }

    final effectiveOverdue = status == TaskStatus.selesai ? false : isOverdue;
    final progress = assignCount > 0 ? (totalProgress / assignCount / 100.0).clamp(0.0, 1.0) : 0.0;
    final deadlineStr = dueAt != null ? formatDateTime(dueAt) : 'Tanpa tenggat';
    final createdStr = createdAt != null ? formatDateTime(createdAt) : 'Hari ini';
    final remainingStr = dueAt != null ? formatRemaining(dueAt, now) : '';

    return TaskItem(
      id: id,
      assignmentId: firstAssignmentId,
      title: title,
      desc: desc,
      prio: prio,
      status: status,
      deadline: deadlineStr,
      from: 'HR',
      fromRole: 'HR Admin',
      overdue: effectiveOverdue,
      dueToday: isToday,
      progress: progress,
      assignees: assigneeNames.isNotEmpty ? assigneeNames : const ['Karyawan'],
      division: 'Umum',
      created: createdStr,
      remaining: remainingStr,
      requiresPhotoProof: requiresPhoto,
      dueAt: dueAt,
      createdAt: createdAt,
    );
  }

  void updateFromDetail(Map<String, dynamic> detail) {
    if (detail['checklist_template'] is List && checklist.isEmpty) {
      for (final item in detail['checklist_template']) {
        if (item is Map) {
          checklist.add(CheckItem(item['label']?.toString() ?? '', false));
        }
      }
    }

    if (detail['assignments'] is List) {
      final assigns = detail['assignments'] as List;
      if (assigns.isNotEmpty && assigns.first is Map) {
        final a = assigns.first as Map<String, dynamic>;
        final p = (a['progress_percent'] as num?)?.toDouble();
        if (p != null) progress = (p / 100.0).clamp(0.0, 1.0);
        final st = a['status'] as String?;
        if (st != null) status = statusFrom(st, isOverdue: overdue);
        if (a['checklist'] is List) {
          final list = a['checklist'] as List;
          checklist.clear();
          for (final c in list) {
            if (c is Map) checklist.add(CheckItem(c['label']?.toString() ?? '', c['done'] == true));
          }
        }
      }
    }

    if (detail['submissions'] is List) {
      final subs = detail['submissions'] as List;
      if (subs.isNotEmpty && subs.first is Map) {
        final s = subs.first as Map<String, dynamic>;
        submissionStatus = s['review_status'] as String?;
        reviewRating = s['review_rating'] as int?;
        revisionNote = s['review_note'] as String?;
        if (submissionStatus == 'revision_requested') {
          status = TaskStatus.revisi;
        } else if (submissionStatus == 'approved') {
          status = TaskStatus.selesai;
        } else if (submissionStatus == 'pending') {
          status = TaskStatus.review;
        }
      }
    }

    if (detail['attachments'] is List) {
      final atts = detail['attachments'] as List;
      final newAtts = <(String, String)>[];
      for (final att in atts) {
        if (att is Map) {
          final name = att['original_name']?.toString() ?? 'Lampiran';
          final size = (att['size_bytes'] as num?)?.toInt() ?? 0;
          final sizeStr = size < 1024 ? '$size B' : '${(size / 1024).toStringAsFixed(1)} KB';
          newAtts.add((name, sizeStr));
        }
      }
      attachments = newAtts;
    }

    if (detail['comments'] is List) {
      final comms = detail['comments'] as List;
      comments.clear();
      for (final c in comms) {
        if (c is Map) {
          final author = c['author_name']?.toString() ?? 'Pengguna';
          final body = c['body']?.toString() ?? '';
          final time = c['created_at'] != null
              ? formatDateTime(DateTime.tryParse(c['created_at'].toString())?.toLocal() ?? DateTime.now())
              : '';
          comments.add(Comment(author, body, time));
        }
      }
    }
  }
}

// ---------------------------------------------------------------- notifications

enum NCat {
  absensi('Absensi', LucideIcons.clock, Tone.info),
  tugas('Tugas', LucideIcons.clipboardCheck, Tone.sage),
  gaji('Gaji', LucideIcons.wallet, Tone.success),
  pengajuan('Pengajuan', LucideIcons.fileText, Tone.success),
  keamanan('Absensi', LucideIcons.shieldAlert, Tone.danger),
  info('Pengumuman', LucideIcons.megaphone, Tone.violet),
  pengingat('Absensi', LucideIcons.bellRing, Tone.warning),
  revisi('Tugas', LucideIcons.pencil, Tone.warning);

  const NCat(this.filter, this.icon, this.tone);
  final String filter;
  final IconData icon;
  final Tone tone;
}

class Notif {
  Notif(this.cat, this.title, this.body, this.time, this.group, {this.read = false, this.id});
  final int? id;
  final NCat cat;
  final String title, body, time, group;
  bool read;
}

// ---------------------------------------------------------------- salary

class PayLine {
  const PayLine(this.label, this.note, this.amount);
  final String label, note;
  final int amount;
}

class Payslip {
  const Payslip(this.month, this.paid, this.earnings, this.deductions, {this.final_ = true});
  final String month, paid;
  final List<PayLine> earnings, deductions;
  final bool final_;
  int get gross => earnings.fold(0, (a, b) => a + b.amount);
  int get cut => deductions.fold(0, (a, b) => a + b.amount);
  int get net => gross - cut;
}

// ---------------------------------------------------------------- leave

enum LeaveType {
  izin('Izin', 'Keperluan pribadi, maksimal 2 hari', LucideIcons.clock, Tone.insight),
  tahunan('Cuti Tahunan', 'Memotong kuota cuti tahunan', LucideIcons.plane, Tone.success),
  sakit('Sakit', 'Surat dokter wajib jika lebih dari 1 hari', LucideIcons.heartPulse, Tone.danger),
  dinas('Dinas Luar', 'Tugas kantor di luar lokasi, lampirkan surat tugas', LucideIcons.briefcase, Tone.info),
  khusus('Cuti Khusus', 'Menikah, duka atau melahirkan', LucideIcons.heart, Tone.violet);

  const LeaveType(this.label, this.desc, this.icon, this.tone);
  final String label, desc;
  final IconData icon;
  final Tone tone;
}

enum LeaveStatus {
  menunggu('Menunggu', LucideIcons.hourglass, Tone.warning),
  disetujui('Disetujui', LucideIcons.circleCheck, Tone.success),
  ditolak('Ditolak', LucideIcons.circleX, Tone.danger);

  const LeaveStatus(this.label, this.icon, this.tone);
  final String label;
  final IconData icon;
  final Tone tone;
}

class LeaveReq {
  LeaveReq({
    this.id,
    required this.type,
    required this.range,
    required this.status,
    required this.note,
    required this.steps,
    this.reason = '',
    this.who = const Person('Karyawan', '', '', ''),
    this.extra,
    this.file,
    this.conflict,
  });
  final int? id;
  final LeaveType type;
  final String range, reason;
  String note;
  LeaveStatus status;
  final List<(String, String, Tone?)> steps;
  final Person who;
  final String? extra, file, conflict;
}

// ---------------------------------------------------------------- HR monitor

class Incident {
  const Incident(this.who, this.time, this.place, this.reason, this.risk, this.signals, {this.device = 'Xiaomi Redmi Note 12', this.os = 'Android 13'});
  final Person who;
  final String time, place, reason, device, os;
  final double risk;
  final List<(IconData, String, String)> signals;
  bool get high => risk >= .8;
}

// ---------------------------------------------------------------- HR payroll

class PayRow {
  PayRow(this.who, this.takeHome, this.flags, {this.reviewed = false});
  final Person who;
  int takeHome;
  final List<(String, Tone, IconData)> flags;
  bool reviewed;
}
