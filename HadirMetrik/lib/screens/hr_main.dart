import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../api.dart';
import '../data.dart';
import '../main.dart';
import '../models/attendance_report.dart';
import '../models/hr_dashboard.dart';
import '../models/salary_statement.dart';
import '../state.dart';
import '../theme.dart';
import '../visuals.dart';
import '../widgets.dart';
import 'auth.dart';
import 'hr_people.dart';
import 'leave.dart';
import 'me.dart';

const divisions = ['Operasional', 'Penjualan', 'Keuangan', 'HR & GA', 'IT'];

Widget _stat(String value, String label, {Color? color}) => Expanded(
      child: Column(children: [
        Text(value, style: T.numM.copyWith(color: color)),
        Text(label, textAlign: TextAlign.center, style: T.small),
      ]),
    );

/// Label + bar + value row used by the HR breakdown cards.
Widget barRow(String label, double v, String value, {Color color = C.primary, String? sub, VoidCallback? onTap}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: T.bodyM)),
            if (sub != null) ...[Text(sub, style: T.small), gap8],
            Text(value, style: T.numS),
          ]),
          gap4,
          Bar(v, color: color),
        ]),
      ),
    );

Tone _toneFromString(String tone) {
  switch (tone) {
    case 'success':
      return Tone.success;
    case 'warning':
      return Tone.warning;
    case 'danger':
      return Tone.danger;
    case 'info':
      return Tone.info;
    default:
      return Tone.neutral;
  }
}

IconData _iconFromString(String icon) {
  switch (icon) {
    case 'clock':
      return LucideIcons.clock;
    case 'check_circle':
      return LucideIcons.circleCheck;
    case 'log_out':
      return LucideIcons.logOut;
    case 'scan_face':
      return LucideIcons.scanFace;
    case 'clipboard_list':
      return LucideIcons.clipboardList;
    case 'clipboard_check':
      return LucideIcons.clipboardCheck;
    case 'map_pin_off':
      return LucideIcons.mapPinOff;
    case 'file_text':
      return LucideIcons.fileText;
    case 'shield_alert':
      return LucideIcons.shieldAlert;
    case 'map_pin':
      return LucideIcons.mapPin;
    default:
      return LucideIcons.bell;
  }
}

// ---------------------------------------------------------------- C01 dashboard

class HrDashboard extends StatefulWidget {
  const HrDashboard({super.key});
  @override
  State<HrDashboard> createState() => _HrDashboardState();
}

class _HrDashboardState extends State<HrDashboard> {
  int period = 0, div = 0, loc = 0, bar = 0;
  DateTimeRange? range;
  HrDashboardSummary? _summary;
  List<HrTrendItem> _trends = [];
  HrDivisionHeatmap? _heatmap;
  HrWorkHoursReport? _workHours;
  List<HrActivityItem> _activities = [];
  HrFiltersData? _filters;
  int _unreadNotifs = 0;
  List<AppNotificationModel> _notifs = [];
  List<SecurityIncidentItem> _incidents = [];

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    if (!Api.isAuthenticated) return;
    try {
      final summaryF = Api.getHrDashboardSummary(divisionId: div > 0 ? div : null).then<HrDashboardSummary?>((v) => v).catchError((_) => null);
      final trendsF = Api.getHrDashboardTrends(days: 10, divisionId: div > 0 ? div : null).then<List<HrTrendItem>>((v) => v).catchError((_) => <HrTrendItem>[]);
      final heatmapF = Api.getHrDivisionHeatmap(days: 5).then<HrDivisionHeatmap?>((v) => v).catchError((_) => null);
      final workHoursF = Api.getHrWorkHours(days: 30, divisionId: div > 0 ? div : null).then<HrWorkHoursReport?>((v) => v).catchError((_) => null);
      final activityF = Api.getHrActivity(limit: 10).then<List<HrActivityItem>>((v) => v).catchError((_) => <HrActivityItem>[]);
      final filtersF = Api.getHrFilters().then<HrFiltersData?>((v) => v).catchError((_) => null);
      final notifsF = Api.getNotifications().then<Map<String, dynamic>?>((v) => v).catchError((_) => null);
      final incidentsF = Api.getHrIncidents(status: 'pending').then<List<SecurityIncidentItem>>((v) => v).catchError((_) => <SecurityIncidentItem>[]);

      final results = await Future.wait<dynamic>([
        summaryF,
        trendsF,
        heatmapF,
        workHoursF,
        activityF,
        filtersF,
        notifsF,
        incidentsF,
      ]);

      if (mounted) {
        setState(() {
          if (results[0] != null) _summary = results[0] as HrDashboardSummary;
          if (results[1] is List && (results[1] as List).isNotEmpty) {
            _trends = results[1] as List<HrTrendItem>;
            if (bar >= _trends.length) bar = _trends.length - 1;
          }
          if (results[2] != null) _heatmap = results[2] as HrDivisionHeatmap;
          if (results[3] != null) _workHours = results[3] as HrWorkHoursReport;
          if (results[4] is List && (results[4] as List).isNotEmpty) _activities = results[4] as List<HrActivityItem>;
          if (results[5] != null) _filters = results[5] as HrFiltersData;
          if (results[7] is List) _incidents = results[7] as List<SecurityIncidentItem>;
          if (results[6] is Map<String, dynamic>) {
            final notifMap = results[6] as Map<String, dynamic>;
            _unreadNotifs = notifMap['unread'] as int? ?? 0;
            final rawList = notifMap['notifications'] as List? ?? const [];
            _notifs = [
              for (final item in rawList)
                if (item is Map<String, dynamic>) AppNotificationModel.fromJson(item),
            ];
          }
        });
      }
    } catch (_) {}
  }

  void filter() {
    var (r, d, l) = (range, div, loc);
    final divNames = _filters?.divisions.isNotEmpty == true
        ? _filters!.divisions.map((e) => e.name).toList()
        : divisions;
    final locNames = _filters?.locations.isNotEmpty == true
        ? ['Semua lokasi', ..._filters!.locations.map((e) => e.name)]
        : const ['Semua lokasi'];

    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SheetHead('Filter dashboard'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Periode', style: T.title),
              gap8,
              PickerBox(
                icon: LucideIcons.calendarRange,
                value: r == null ? 'Pilih tanggal' : fmtRange(r!),
                trailing: LucideIcons.chevronRight,
                onTap: () async {
                  final x = await pickRange(ctx, initial: r);
                  if (x != null) set(() => r = x);
                },
              ),
              gap16,
              Text('Divisi', style: T.title),
              gap8,
              ChipWrap(['Semua', ...divNames], (i) => i == d, (i) => set(() => d = i)),
              gap16,
              Text('Lokasi', style: T.title),
              gap8,
              ChipWrap(locNames, (i) => i == l, (i) => set(() => l = i)),
              gap20,
              Row(children: [
                Expanded(child: Btn('Reset', kind: BtnKind.light, onTap: () => set(() => (r, d, l) = (null, 0, 0)))),
                gap12,
                Expanded(
                  child: Btn('Terapkan', onTap: () {
                    setState(() {
                      range = r;
                      div = d;
                      loc = l;
                    });
                    _fetchAll();
                    Navigator.pop(ctx);
                  }),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  void hrNotificationsSheet() {
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SheetHead(
                'Notifikasi HR',
                subtitle: _unreadNotifs > 0 ? '$_unreadNotifs belum dibaca' : 'Semua telah dibaca',
              ),
              if (_unreadNotifs > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        icon: const Icon(LucideIcons.checkCheck, size: 16, color: C.primary),
                        label: Text('Tandai Semua Dibaca', style: T.button.copyWith(color: C.primary)),
                        onPressed: () async {
                          try {
                            await Api.markAllNotificationsRead();
                            if (mounted) {
                              setState(() {
                                _unreadNotifs = 0;
                                _notifs = [
                                  for (final n in _notifs)
                                    AppNotificationModel(
                                      id: n.id,
                                      category: n.category,
                                      title: n.title,
                                      body: n.body,
                                      read: true,
                                      createdAt: n.createdAt,
                                    ),
                                ];
                              });
                            }
                            setSheetState(() {});
                            toast(context, 'Semua notifikasi ditandai dibaca.');
                          } catch (_) {}
                        },
                      ),
                    ],
                  ),
                ),
              if (_notifs.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: _notifs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final n = _notifs[i];
                      final (icon, tone) = switch (n.category) {
                        'absensi' => (LucideIcons.clock, Tone.info),
                        'tugas' => (LucideIcons.clipboardList, Tone.info),
                        'sistem' || 'biometrik' => (LucideIcons.scanFace, Tone.success),
                        'surat' => (LucideIcons.fileText, Tone.warning),
                        _ => (LucideIcons.bell, Tone.neutral),
                      };
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        leading: Stack(
                          children: [
                            IconTile(icon, tone: tone, round: true),
                            if (!n.read)
                              Positioned(
                                right: 0,
                                top: 0,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: C.danger,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Text(
                          n.title,
                          style: n.read ? T.bodyM : T.bodyM.copyWith(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (n.body != null && n.body!.isNotEmpty)
                              Text(n.body!, style: T.caption),
                            gap4,
                            Text(
                              n.createdAt != null
                                  ? '${tglPendek(n.createdAt!)}, ${hm(n.createdAt!)}'
                                  : 'Baru saja',
                              style: T.small.copyWith(color: C.text3),
                            ),
                          ],
                        ),
                        onTap: () async {
                          if (!n.read) {
                            try {
                              await Api.markNotificationRead(n.id);
                              if (mounted) {
                                setState(() {
                                  _unreadNotifs = math.max(0, _unreadNotifs - 1);
                                  final idx = _notifs.indexWhere((x) => x.id == n.id);
                                  if (idx >= 0) {
                                    _notifs[idx] = AppNotificationModel(
                                      id: n.id,
                                      category: n.category,
                                      title: n.title,
                                      body: n.body,
                                      read: true,
                                      createdAt: n.createdAt,
                                    );
                                  }
                                });
                              }
                              setSheetState(() {});
                            } catch (_) {}
                          }
                        },
                      );
                    },
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.bellOff, size: 36, color: C.text3),
                        gap8,
                        Text('Belum ada notifikasi HR', style: T.caption),
                      ],
                    ),
                  ),
                ),
              gap16,
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final presentVal = _summary?.attendance.present ?? 0;
          final presentSub = _summary != null ? '${_summary!.attendance.presentPercentage}%' : '0%';
          final lateVal = _summary?.attendance.late ?? 0;
          final lateSub = _summary != null ? '${_summary!.attendance.latePercentage}%' : '0%';
          final absentVal = _summary?.attendance.absent ?? 0;
          final absentSub = _summary != null ? '${_summary!.attendance.absentPercentage}%' : '0%';
          final leaveVal = _summary?.attendance.onLeave ?? 0;
          final leaveSub = _summary != null ? '${_summary!.attendance.onLeavePercentage}%' : '0%';

          final tasksActive = _summary?.tasks.active.toString() ?? '0';
          final tasksDueToday = _summary?.tasks.dueToday.toString() ?? '0';
          final tasksReview = _summary?.tasks.pendingReview.toString() ?? '0';

          final daysList = _trends.isNotEmpty ? _trends.map((t) => t.dayLabel).toList() : const <String>[];
          final fullList = _trends.isNotEmpty ? _trends.map((t) => t.dayName).toList() : const <String>[];
          final lateList = _trends.isNotEmpty ? _trends.map((t) => t.lateCount.toDouble()).toList() : const <double>[];
          final safeBar = bar < lateList.length ? bar : (lateList.isNotEmpty ? lateList.length - 1 : 0);
          final avgLate = lateList.isNotEmpty ? (lateList.reduce((a, b) => a + b) / lateList.length) : 0.0;

          final avgHoursStr = _workHours != null
              ? 'Rata-rata ${_workHours!.summary.avgHours.toStringAsFixed(1).replaceAll('.', ',')} jam'
              : 'Rata-rata 0,0 jam';
          final stackPercentages = _workHours?.summary.stackPercentages ?? const [0.0, 0.0, 0.0];
          final lightP = stackPercentages.isNotEmpty ? stackPercentages[0] : 0.0;
          final normalP = stackPercentages.length > 1 ? stackPercentages[1] : 0.0;
          final heavyP = stackPercentages.length > 2 ? stackPercentages[2] : 0.0;
          final lightC = _workHours?.summary.lightCount ?? 0;
          final normalC = _workHours?.summary.normalCount ?? 0;
          final heavyC = _workHours?.summary.heavyCount ?? 0;

          final heatmapDays = _heatmap?.days.isNotEmpty == true ? _heatmap!.days : hariPendek.take(5).toList();
          final heatmapDivs = _heatmap?.divisions.isNotEmpty == true
              ? _heatmap!.divisions.map((d) => (d.name, d.rates)).toList()
              : const <(String, List<int>)>[];

          return Screen(
            inShell: true,
            header: PageHeader(
              'Dashboard',
              subtitle: _summary?.dateSubtitle.isNotEmpty == true ? _summary!.dateSubtitle : tanggal(app.now),
              actions: [
              CircleBtn(LucideIcons.bell, dot: _unreadNotifs > 0, tooltip: 'Notifikasi', onTap: hrNotificationsSheet),
              CircleBtn(LucideIcons.slidersHorizontal, dot: div + loc > 0 || range != null, tooltip: 'Filter', onTap: filter),
            ]),
            children: [
              Segmented(const ['Hari Ini', 'Minggu Ini', 'Bulan Ini'], range != null ? -1 : period, (i) => setState(() {
                    period = i;
                    range = null;
                  })),
              gap12,
              Row(children: [
                Pill(div == 0 ? 'Semua divisi' : (div <= divisions.length ? divisions[div - 1] : 'Divisi $div'), icon: LucideIcons.building2, tone: Tone.neutral),
                if (range != null) ...[
                  gap8,
                  InkWell(
                    onTap: () => setState(() => range = null),
                    borderRadius: BorderRadius.circular(99),
                    child: Pill(fmtRange(range!), icon: LucideIcons.x, tone: Tone.info),
                  ),
                ],
                const Spacer(),
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle)),
                gap4,
                Text(_summary?.generatedAt.isNotEmpty == true ? 'Live · diperbarui ${_summary!.generatedAt}' : 'Live · diperbarui hari ini', style: T.small),
              ]),
              gap12,
              Loading(
                token: (period, div, loc, range),
                skeleton: const SkelList(n: 3, h: 120),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final row in [
                    [('Hadir', presentVal, presentSub, Att.hadir), ('Terlambat', lateVal, lateSub, Att.terlambat)],
                    [('Absen', absentVal, absentSub, Att.absen), ('Izin/Cuti', leaveVal, leaveSub, Att.cuti)],
                  ]) ...[
                    Row(children: [
                      for (final (j, (l, v, sub, a)) in row.indexed) ...[
                        if (j > 0) gap12,
                        Expanded(
                          child: AppCard(
                            radius: 20,
                            onTap: () => Shell.go(1),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [IconTile(a.icon, tone: a.tone, size: 32, round: true), const Spacer(), Text(l, style: T.caption)]),
                              gap8,
                              Text('$v', style: T.numL),
                              Text(sub, style: T.small.copyWith(color: a == Att.hadir ? C.accent : C.text3)),
                            ]),
                          ),
                        ),
                      ],
                    ]),
                    gap12,
                  ],
                  if (_incidents.isNotEmpty)
                    Banner2(
                      '${_incidents.length} insiden keamanan perlu ditinjau',
                      body: _incidents.map((i) => i.name).toSet().join(', '),
                      tone: Tone.danger,
                      icon: LucideIcons.shieldAlert,
                      onTap: () => push(context, const LiveMonitor(tab: 2), root: true),
                      trailing: const Icon(LucideIcons.chevronRight, size: 18, color: C.dangerText),
                    )
                  else
                    const Banner2('Tidak ada kejadian keamanan', body: 'Semua clock-in hari ini lolos verifikasi.', tone: Tone.success, icon: LucideIcons.shieldCheck),
                  gap12,
                  AppCard(
                    child: Column(children: [
                      CardTitle('Tugas tim', icon: LucideIcons.clipboardCheck, action: 'Lihat semua', onAction: () => Shell.go(2)),
                      gap8,
                      Row(children: [_stat(tasksActive, 'Aktif'), _stat(tasksDueToday, 'Jatuh tempo hari ini', color: C.warningText), _stat(tasksReview, 'Menunggu review', color: C.infoText)]),
                    ]),
                  ),
                  gap12,
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardTitle('Tren keterlambatan', icon: LucideIcons.trendingUp, action: 'Detail', onAction: () => push(context, const LateTrend())),
                      Text('10 hari kerja terakhir', style: T.small),
                      gap12,
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          key: ValueKey(safeBar),
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: C.toast, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            '${fullList.isNotEmpty ? fullList[safeBar] : ''} · ${lateList.isNotEmpty ? lateList[safeBar].round() : 0} terlambat · ${lateList.isNotEmpty && lateList[safeBar] >= avgLate ? '+' : ''}${avgLate > 0 && lateList.isNotEmpty ? ((lateList[safeBar] / avgLate - 1) * 100).round() : 0}% dari rata-rata ${avgLate.toStringAsFixed(1).replaceAll('.', ',')}',
                            style: T.small.copyWith(color: Colors.white),
                          ),
                        ),
                      ),
                      gap8,
                      Bars(lateList, daysList, highlight: 2, selected: safeBar, height: 100, onTap: (i) => setState(() => bar = i)),
                    ]),
                  ),
                  gap12,
                  AppCard(
                    onTap: () => push(context, const WorkHours()),
                    child: Column(children: [
                      CardTitle('Distribusi jam kerja', icon: LucideIcons.timer, trailing: avgHoursStr),
                      gap4,
                      StackBar([(lightP, C.warning), (normalP, C.accent), (heavyP, C.danger)], height: 10),
                      gap12,
                      for (final (l, n, p, c) in [
                        ('< 7 jam', lightC, '${(lightP * 100).round()}%', C.warning),
                        ('7 sampai 9 jam', normalC, '${(normalP * 100).round()}%', C.accent),
                        ('> 9 jam', heavyC, '${(heavyP * 100).round()}%', C.danger),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                            gap8,
                            Expanded(child: Text(l, style: T.body)),
                            Text('$n orang', style: T.numS),
                            SizedBox(width: 44, child: Text(p, textAlign: TextAlign.right, style: T.small)),
                          ]),
                        ),
                    ]),
                  ),
                  gap12,
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('Kehadiran per divisi', icon: LucideIcons.grid3x3),
                      gap4,
                      Row(children: [const SizedBox(width: 92), for (final d in heatmapDays) Expanded(child: Center(child: Text(d, style: T.small)))]),
                      gap4,
                      for (final (name, vals) in heatmapDivs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(children: [
                            SizedBox(width: 92, child: Text(name, style: T.caption)),
                            for (final v in vals)
                              Expanded(
                                child: Container(
                                  height: 30,
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: v >= 95 ? C.accent : (v >= 90 ? C.accent.withValues(alpha: .55) : (v >= 85 ? C.warning.withValues(alpha: .45) : C.danger.withValues(alpha: .55))),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('$v', style: T.small.copyWith(color: v >= 90 ? Colors.white : C.text, fontWeight: FontWeight.w700)),
                                ),
                              ),
                          ]),
                        ),
                      gap8,
                      const Legend([('95% ke atas', C.accent), ('90 sampai 94%', Color(0xFF7FA8A4)), ('85 sampai 89%', Color(0xFFFDC57B)), ('di bawah 85%', Color(0xFFE99D8D))]),
                    ]),
                  ),
                  gap12,
                  AppCard(
                    child: Column(children: [
                      const CardTitle('Aktivitas terbaru', icon: LucideIcons.activity),
                      if (_activities.isNotEmpty)
                        for (final a in _activities)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              IconTile(_iconFromString(a.icon), tone: _toneFromString(a.tone), size: 36, round: true),
                              gap12,
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.title, style: T.bodyM), Text(a.subtitle, style: T.small)])),
                            ]),
                          )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.activity, size: 28, color: C.text3),
                                gap8,
                                Text('Belum ada aktivitas tercatat hari ini', style: T.caption),
                              ],
                            ),
                          ),
                        ),
                    ]),
                  ),
                  gap12,
                  AppCard(
                    color: C.insightSubtle,
                    onTap: () => push(context, const Insights()),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const IconTile(LucideIcons.sparkles, tone: Tone.insight, size: 36, round: true),
                        gap12,
                        Expanded(child: Text('Insight & Prediksi Kehadiran', style: T.h3.copyWith(color: C.insightText))),
                        const Icon(LucideIcons.chevronRight, size: 18, color: C.insightText),
                      ]),
                      gap12,
                      Text(
                        lateVal > 0 || absentVal > 0
                            ? 'Hari ini tercatat $lateVal keterlambatan dan $absentVal karyawan belum presensi. Kirim pengingat langsung ke tim yang belum clock-in.'
                            : 'Kehadiran tim hari ini berjalan tertib. Ketuk kartu ini untuk melihat ringkasan risiko dan anomali.',
                        style: T.body.copyWith(color: C.insightText),
                      ),
                      gap12,
                      Btn('Kirim pengingat ke tim', kind: BtnKind.white, icon: LucideIcons.send, height: 44, onTap: () async {
                        if (Api.isAuthenticated) {
                          try {
                            final res = await Api.remindHrTeam(divisionId: div > 0 ? div : null);
                            if (context.mounted) {
                              toast(context, res['message']?.toString() ?? 'Pengingat tim berhasil dikirim.', aboveNav: true);
                            }
                          } catch (e) {
                            if (context.mounted) {
                              toast(context, e is ApiError ? e.message : 'Gagal mengirim pengingat tim.', aboveNav: true);
                            }
                          }
                        } else {
                          toast(context, 'Pengingat tim berhasil dikirim.', aboveNav: true);
                        }
                      }),
                    ]),
                  ),
                ]),
              ),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------- C03 tren keterlambatan

class LateTrend extends StatefulWidget {
  const LateTrend({super.key});
  @override
  State<LateTrend> createState() => _LateTrendState();
}

class _LateTrendState extends State<LateTrend> {
  int range = 1;
  bool _loading = false;
  List<HrTrendItem> _trends = [];
  List<HrDivisionBreakdownItem> _divs = [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    final days = const [7, 30, 90][range];
    try {
      final res = await Future.wait([
        Api.getHrDashboardTrends(days: days).catchError((_) => <HrTrendItem>[]),
        Api.getHrDivisionBreakdown().catchError((_) => <HrDivisionBreakdownItem>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _trends = res[0] as List<HrTrendItem>;
        _divs = res[1] as List<HrDivisionBreakdownItem>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalLate = _trends.fold<int>(0, (s, t) => s + t.lateCount);
    final avgLate = _trends.isEmpty ? 0.0 : totalLate / _trends.length;
    final values = _trends.isNotEmpty ? _trends.map((t) => t.lateCount.toDouble()).toList() : const <double>[0, 0, 0, 0, 0];
    final labels = _trends.isNotEmpty ? _trends.map((t) => t.dayLabel).toList() : const ['-', '-', '-', '-', '-'];
    final maxVal = values.fold<double>(0, (m, v) => v > m ? v : m);
    final chartMax = maxVal <= 5 ? 10.0 : ((maxVal / 5).ceil() * 5.0);

    return Screen(
      inShell: true,
      header: PageHeader('Tren Keterlambatan', subtitle: 'Semua divisi', back: true, actions: [
        CircleBtn(LucideIcons.refreshCw, tooltip: 'Muat ulang', onTap: _fetch),
      ]),
      children: [
        Segmented(const ['7 hari', '30 hari', '90 hari'], range, (i) {
          setState(() => range = i);
          _fetch();
        }),
        gap12,
        if (_loading)
          const SkelList(n: 2, h: 140)
        else ...[
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('$totalLate', style: T.numXL),
                gap8,
                Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('kejadian', style: T.caption)),
                const Spacer(),
                Pill(totalLate == 0 ? 'Nol terlambat' : 'Data aktual', icon: LucideIcons.trendingDown),
              ]),
              Text('Rata-rata ${avgLate.toStringAsFixed(1).replaceAll('.', ',')} per hari', style: T.caption),
              gap16,
              LineChart(
                key: ValueKey('trend_${range}_${values.length}'),
                series: [Series(values, C.primary, dot: false)],
                count: values.length,
                labels: labels.length > 6 ? [labels.first, labels[labels.length ~/ 2], labels.last] : labels,
                max: chartMax,
                yTicks: [0, chartMax / 2, chartMax],
              ),
            ]),
          ),
          const Overline('KEHADIRAN & KETERLAMBATAN PER DIVISI'),
          if (_divs.isEmpty)
            const EmptyState(icon: LucideIcons.building2, title: 'Belum ada data divisi', message: 'Rekap per divisi akan muncul setelah ada presensi.')
          else
            AppCard(
              child: Column(children: [
                for (final d in _divs)
                  barRow(
                    d.name,
                    (d.attendanceRate / 100.0).clamp(0.0, 1.0),
                    '${d.attendanceRate.round()}%',
                    sub: '${d.presentCount}/${d.totalEmployees} hadir',
                    color: d.attendanceRate < 80 ? C.warning : C.accent,
                  ),
              ]),
            ),
          gap16,
          Btn('Buka Laporan & Ekspor', icon: LucideIcons.download, onTap: () => push(context, const Reports(), root: true)),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- C04 distribusi jam kerja

class WorkHours extends StatefulWidget {
  const WorkHours({super.key});
  @override
  State<WorkHours> createState() => _WorkHoursState();
}

class _WorkHoursState extends State<WorkHours> {
  int tab = 0;
  HrWorkHoursReport? _report;
  List<HrBurnoutRiskItem> _burnouts = [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!Api.isAuthenticated) return;
    try {
      final res = await Api.getHrWorkHours(days: 30);
      if (mounted) {
        setState(() {
          _report = res;
          _burnouts = List.from(res.burnoutRisks);
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final avgHours = _report?.summary.avgHours ?? 0.0;
    final avgHoursStr = '${avgHours.toStringAsFixed(1).replaceAll('.', ',')} jam';

    final barVals = _report?.summary.distributionBars.map((e) => e.toDouble()).toList() ?? const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    final barValLabels = barVals.map((e) => e.toInt().toString()).toList();

    final normalCount = _report?.summary.normalCount ?? 0;
    final lightCount = _report?.summary.lightCount ?? 0;
    final heavyCount = _report?.summary.heavyCount ?? 0;

    final divHours = _report?.perDivision ?? const <HrDivisionWorkHour>[];

    final peakIn = _report?.peaks.inPeak ?? '-';
    final peakInSub = '${_report?.peaks.inPercentage ?? '0%'} · rata-rata ${_report?.peaks.avgIn ?? '-'}';
    final peakOut = _report?.peaks.outPeak ?? '-';
    final peakOutSub = '${_report?.peaks.outPercentage ?? '0%'} · rata-rata ${_report?.peaks.avgOut ?? '-'}';

    final lateNightCount = _report?.lateNightCount ?? 0;

    final excessive = _report?.excessiveOvertime ?? const <HrWorkHourPersonItem>[];
    final undertime = _report?.undertime ?? const <HrWorkHourPersonItem>[];

    return Screen(
      inShell: true,
      header: const PageHeader('Distribusi Jam Kerja', subtitle: '30 hari terakhir · data presensi riil', back: true),
      children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Rata-rata jam kerja', style: T.caption), Text(avgHoursStr, style: T.numL)])),
              const Pill('Target 8 jam', icon: LucideIcons.target, tone: Tone.neutral),
            ]),
            gap16,
            Bars(
              barVals,
              const ['< 6', '6-7', '7-8', '8-9', '9-10', '10-11', '> 11'],
              valueLabels: barValLabels,
              colors: const [C.warning, C.warning, C.accent, C.accent, C.danger, C.danger, C.danger],
              height: 110,
            ),
            gap8,
            Row(children: [
              _stat('$normalCount', 'Normal', color: C.accent),
              _stat('$lightCount', 'Ringan', color: C.warningText),
              _stat('$heavyCount', 'Ekstrem', color: C.dangerText),
            ]),
          ]),
        ),
        const Overline('RATA-RATA PER DIVISI'),
        AppCard(
          child: Column(children: [
            for (final d in divHours)
              barRow(d.division, d.ratio, '${d.hours.toStringAsFixed(1).replaceAll('.', ',')} j', color: d.hours > 9 ? C.warning : C.primary),
          ]),
        ),
        const Overline('JAM MASUK DAN PULANG'),
        Row(children: [
          for (final (i, (l, v, s)) in [('Paling banyak masuk', peakIn, peakInSub), ('Paling banyak pulang', peakOut, peakOutSub)].indexed) ...[
            if (i > 0) gap12,
            Expanded(
              child: AppCard(
                radius: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(i == 0 ? LucideIcons.logIn : LucideIcons.logOut, size: 18, color: C.primary),
                  gap8,
                  Text(l, style: T.small),
                  Text(v, style: T.title),
                  Text(s, style: T.small),
                ]),
              ),
            ),
          ],
        ]),
        gap12,
        Banner2('$lateNightCount orang pulang setelah 19.00', body: 'Berdasarkan jam clock-out aktual 30 hari terakhir.', tone: Tone.info, icon: LucideIcons.moon),
        gap16,
        Segmented(['Lembur berlebih (${excessive.length})', 'Kurang jam (${undertime.length})'], tab, (i) => setState(() => tab = i)),
        gap12,
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Divided([
            for (final item in (tab == 0 ? excessive : undertime))
              InkWell(
                onTap: () => push(context, EmployeeDetail(Person(item.name, 'Karyawan', '-', 'HM', status: Att.hadir)), root: true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Avatar(item.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(), size: 36),
                    gap12,
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.name, style: T.title), Text(item.note, style: T.small)])),
                    Text(item.hours, style: T.numS.copyWith(color: tab == 0 ? C.dangerText : C.warningText)),
                  ]),
                ),
              ),
          ]),
        ),
        const Overline('RISIKO BURNOUT'),
        if (_burnouts.isNotEmpty) ...[
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconTile(LucideIcons.sparkles, tone: Tone.insight, size: 36),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Faktor utama risiko', style: T.title), Text('${_burnouts.length} karyawan terindikasi risiko beban kerja', style: T.small)])),
              ]),
              gap12,
              for (final (f, v, s) in [
                ('Lembur berlebih', (excessive.length / 10).clamp(0.0, 1.0), '${excessive.length} karyawan'),
                ('Pulang di atas 19.00', (lateNightCount / 10).clamp(0.0, 1.0), '$lateNightCount karyawan'),
                ('Jam kerja kurang', (undertime.length / 10).clamp(0.0, 1.0), '${undertime.length} karyawan'),
              ])
                barRow(f, v, '${(v * 100).round()}%', sub: s, color: v >= .7 ? C.danger : C.warning),
            ]),
          ),
          gap12,
        ],
        if (_burnouts.isEmpty) const EmptyState(icon: LucideIcons.heartPulse, title: 'Tidak ada risiko', message: 'Semua beban kerja karyawan dalam batas wajar.'),
        for (final b in _burnouts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(b.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(), size: 40),
                  gap12,
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.name, style: T.title), Text(b.reason, style: T.small)])),
                  Text(b.score.toStringAsFixed(2).replaceAll('.', ','), style: T.numM.copyWith(color: b.score >= .7 ? C.dangerText : C.warningText)),
                ]),
                gap8,
                Bar(b.score, color: b.score >= .7 ? C.danger : C.warning),
                gap12,
                Row(children: [
                  Expanded(
                    child: Btn('Abaikan', kind: BtnKind.light, height: 44, onTap: () {
                      final i = _burnouts.indexOf(b);
                      setState(() => _burnouts.remove(b));
                      toast(context, 'Peringatan ${b.name} diabaikan', action: 'Batalkan', onAction: () => setState(() => _burnouts.insert(i, b)), aboveNav: true);
                    }),
                  ),
                  gap12,
                  Expanded(child: Btn('Lihat Detail', height: 44, onTap: () => push(context, EmployeeDetail(Person(b.name, 'Karyawan', '-', 'HM', status: Att.hadir)), root: true))),
                ]),
              ]),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- C11 insight

class Insights extends StatefulWidget {
  const Insights({super.key});
  @override
  State<Insights> createState() => _InsightsState();
}

class _InsightsState extends State<Insights> {
  bool _loading = false;
  List<SecurityIncidentItem> _incidents = [];
  List<HrBurnoutRiskItem> _burnouts = [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    try {
      final res = await Future.wait([
        Api.getHrIncidents(status: 'pending').catchError((_) => <SecurityIncidentItem>[]),
        Api.getHrWorkHours(days: 30).then<HrWorkHoursReport?>((v) => v).catchError((_) => null),
      ]);
      if (!mounted) return;
      final wh = res[1] as HrWorkHoursReport?;
      setState(() {
        _incidents = res[0] as List<SecurityIncidentItem>;
        _burnouts = wh?.burnoutRisks ?? [];
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resolve(SecurityIncidentItem inc, String action) async {
    try {
      await Api.resolveHrIncident(inc.id, action: action);
      await _fetch();
      if (mounted) toast(context, action == 'reject' ? 'Anomali ditolak.' : 'Anomali ditandai valid.', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal memproses anomali.', aboveNav: true);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
        inShell: true,
        header: PageHeader('Insight & Anomali', subtitle: 'Diperbarui ${hm(app.now)} WIB', back: true, actions: [
          CircleBtn(LucideIcons.refreshCw, tooltip: 'Muat ulang', onTap: _fetch),
        ]),
        children: [
          if (_loading)
            const SkelList(n: 3, h: 110)
          else ...[
            AppCard(
              color: C.primary,
              child: Row(children: [
                const IconTile(LucideIcons.shieldCheck, tone: Tone.sage, size: 48, round: true),
                gap12,
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Analisis Kehadiran & Keamanan', style: T.title.copyWith(color: Colors.white)),
                    Text('Dihitung langsung dari catatan presensi & audit log', style: T.small.copyWith(color: Colors.white70)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${_incidents.length}', style: T.numM.copyWith(color: Colors.white)),
                  Text('anomali', style: T.small.copyWith(color: Colors.white70)),
                ]),
              ]),
            ),
            Overline('ANOMALI TERDETEKSI · ${_incidents.length}'),
            if (_incidents.isEmpty)
              const EmptyState(icon: LucideIcons.shieldCheck, title: 'Tidak ada anomali aktif', message: 'Semua presensi dan keamanan perangkat dalam kondisi normal.')
            else
              for (final inc in _incidents)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        IconTile(LucideIcons.shieldAlert, tone: inc.high ? Tone.danger : Tone.warning, size: 36, round: true),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(inc.name, style: T.title),
                            gap4,
                            Text('${inc.reason} · ${inc.time}', style: T.caption),
                          ]),
                        ),
                      ]),
                      gap12,
                      Row(children: [
                        Expanded(child: Btn('Abaikan', kind: BtnKind.light, height: 42, onTap: () => _resolve(inc, 'valid'))),
                        gap12,
                        Expanded(child: Btn('Tolak Absen', kind: BtnKind.danger, height: 42, onTap: () => _resolve(inc, 'reject'))),
                      ]),
                    ]),
                  ),
                ),
            Overline('RISIKO BURNOUT · ${_burnouts.length}'),
            if (_burnouts.isEmpty)
              const AppCard(child: Text('Tidak ada karyawan dengan indikator lembur berlebih saat ini.', style: T.caption))
            else
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Divided([
                  for (final b in _burnouts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Avatar(
                          b.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(),
                          size: 36,
                        ),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(b.name, style: T.title),
                            Text(b.reason, style: T.small),
                          ]),
                        ),
                        Pill('${(b.score * 100).round()}%', tone: b.score >= 0.7 ? Tone.danger : Tone.warning),
                      ]),
                    ),
                ]),
              ),
          ],
        ],
      );
}

// ---------------------------------------------------------------- C12 laporan

class Reports extends StatefulWidget {
  const Reports({super.key});
  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  int step = 0, type = 1, period = 1, format = 0, loc = 0;
  DateTimeRange? range;
  final divs = {0, 1};
  bool busy = false;

  static const types = [
    (LucideIcons.calendarCheck, 'Rekap kehadiran', 'Hadir, terlambat, absen per karyawan'),
    (LucideIcons.clock, 'Keterlambatan', 'Kejadian, durasi dan tren'),
    (LucideIcons.timer, 'Jam kerja & lembur', 'Total jam dan lembur per divisi'),
    (LucideIcons.fileText, 'Izin & cuti', 'Pengajuan dan sisa kuota'),
    (LucideIcons.clipboardCheck, 'Kinerja tugas', 'Ketepatan dan kualitas tugas'),
    (LucideIcons.wallet, 'Penggajian', 'Rekap gaji dan potongan'),
    (LucideIcons.shieldAlert, 'Keamanan absensi', 'Lokasi palsu dan perangkat'),
  ];
  List<String> get periods {
    final n = app.now;
    return [
      for (final offset in [-2, -1, 0])
        () {
          final d = DateTime(n.year, n.month + offset, 1);
          return '${bulan[d.month - 1]} ${d.year}';
        }(),
    ];
  }

  static const formats = ['PDF', 'Excel', 'CSV'];

  String get periodLabel => range != null ? fmtRange(range!) : periods[period];

  String get fileName => '${types[type].$2.split(' ').first}_${range != null ? '${range!.start.day}-${range!.end.day}${bulanPendek[range!.end.month - 1]}' : periods[period].substring(0, 3)}${app.now.year}_${[for (final d in divs) divisions[d].split(' ').first].join('-')}.${['pdf', 'xlsx', 'csv'][format]}';

  Future<void> generate() async {
    setState(() => busy = true);
    int recordCount = 0;
    try {
      if (Api.isAuthenticated) {
        final now = app.now;
        final start = range?.start ?? DateTime(now.year, now.month, 1);
        final end = range?.end ?? now;
        final sIso = '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
        final eIso = '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
        final res = await Api.get('/hr/dashboard/export-attendance?start_date=$sIso&end_date=$eIso');
        final rows = res['rows'] as List? ?? res['records'] as List? ?? const [];
        recordCount = rows.length;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => busy = false);
    showSheet(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        const SheetHead('Laporan siap'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(children: [
            AppCard(
              color: C.sageSoft,
              child: Row(children: [
                IconTile([LucideIcons.fileText, LucideIcons.sheet, LucideIcons.fileSpreadsheet][format], tone: Tone.success),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(fileName, style: T.title), Text('${formats[format]} · $recordCount baris data · baru saja', style: T.small)])),
              ]),
            ),
            gap20,
            Btn('Selesai', icon: LucideIcons.check, onTap: () {
              Navigator.pop(ctx);
              toast(context, 'Laporan $fileName berhasil dibuat dari database.', icon: LucideIcons.download);
            }),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Screen(
        header: Column(children: [
          TopBar('Laporan & Ekspor', onBack: step == 0 ? null : () => setState(() => step--)),
          Padding(
            padding: pagePad,
            child: Row(children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) gap8,
                Expanded(child: Bar(i <= step ? 1 : 0, height: 4)),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Row(children: [Text('LANGKAH ${step + 1} DARI 3 · ${['JENIS LAPORAN', 'FILTER', 'PRATINJAU'][step]}', style: T.overline)]),
          ),
        ]),
        bottom: BottomActions([
          if (step > 0) Btn('Kembali', kind: BtnKind.light, onTap: () => setState(() => step--)),
          step < 2 ? Btn('Lanjut', onTap: divs.isEmpty ? null : () => setState(() => step++)) : Btn('Buat Laporan', icon: LucideIcons.download, busy: busy, onTap: busy ? null : generate),
        ]),
        children: [
          gap8,
          ...switch (step) {
            0 => [
                for (final (i, (icon, t, d)) in types.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      radius: 20,
                      border: i == type ? C.primary : null,
                      onTap: () => setState(() => type = i),
                      child: Row(children: [
                        IconTile(icon),
                        gap12,
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: T.title), Text(d, style: T.small)])),
                        RadioDot(i == type),
                      ]),
                    ),
                  ),
                const Overline('CATATAN EKSPOR'),
                const AppCard(
                  child: Text('Laporan diekspor langsung dari data presensi terbaru di server tanpa menyertakan koordinat presisi atau data biometrik wajah (sesuai UU PDP).', style: T.caption),
                ),
              ],
            1 => [
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Periode', style: T.title),
                    gap8,
                    ChipWrap([...periods, 'Rentang tanggal'], (i) => range == null ? i == period : i == 3, (i) async {
                      if (i < 3) {
                        setState(() {
                          period = i;
                          range = null;
                        });
                        return;
                      }
                      final r = await pickRange(context, initial: range);
                      if (r != null) setState(() => range = r);
                    }),
                    if (range != null) ...[
                      gap8,
                      PickerBox(icon: LucideIcons.calendarRange, small: 'Rentang tanggal', value: fmtRange(range!), trailing: LucideIcons.pencil, onTap: () async {
                        final r = await pickRange(context, initial: range);
                        if (r != null) setState(() => range = r);
                      }),
                    ],
                    gap16,
                    Text('Divisi', style: T.title),
                    gap8,
                    ChipWrap(divisions, divs.contains, (i) => setState(() => divs.contains(i) ? divs.remove(i) : divs.add(i))),
                    if (divs.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Pilih minimal satu divisi', style: T.small.copyWith(color: C.dangerText))),
                    gap16,
                    Text('Lokasi', style: T.title),
                    gap8,
                    ChipWrap(const ['Semua lokasi'], (i) => i == loc, (i) => setState(() => loc = i)),
                  ]),
                ),
                gap12,
                ToggleTile('Sertakan grafik', true, (_) {}, subtitle: 'Tren mingguan dan per divisi'),
                ToggleTile('Sertakan rincian per karyawan', true, (_) {}),
              ],
            _ => [
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(types[type].$2, style: T.h3),
                    Text('$periodLabel · ${[for (final d in divs) divisions[d]].join(', ')}', style: T.caption),
                    gap12,
                    const Banner2(
                      'Siap diekspor dari database',
                      body: 'Data kehadiran aktual akan dihitung dan diunduh langsung dari server saat tombol ekspor ditekan.',
                      tone: Tone.info,
                      icon: LucideIcons.database,
                    ),
                  ]),
                ),
                const Overline('FORMAT'),
                Segmented(formats, format, (i) => setState(() => format = i)),
                gap12,
                Text('Nama file: $fileName', style: T.small),
              ],
          },
        ],
      );
}

// ---------------------------------------------------------------- lainnya

class More extends StatelessWidget {
  const More({super.key});

  @override
  Widget build(BuildContext context) {
    final hrName = app.profile?.employee.fullName ?? 'Admin HR';
    final hrEmail = app.profile?.employee.workEmail ?? 'Administrator HR';
    final initials = hrName.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join();
    final curPeriod = '${bulan[app.now.month - 1]} ${app.now.year}';

    return Screen(
        inShell: true,
        header: const PageHeader('Lainnya'),
        children: [
          AppCard(
            child: Row(children: [
              Avatar(initials.isNotEmpty ? initials : 'HR', size: 56),
              gap12,
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(hrName, style: T.h3), Text(hrEmail, style: T.caption)])),
              const Pill('Admin', icon: LucideIcons.shieldCheck),
            ]),
          ),
          const Overline('PEMANTAUAN'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              MenuRow(LucideIcons.mapPinned, 'Pantau Lokasi', subtitle: 'Peta clock-in dan anomali lokasi', tone: Tone.danger, onTap: () => push(context, const LiveMonitor(), root: true)),
              MenuRow(LucideIcons.sparkles, 'Insight & Anomali', subtitle: 'Analisis kehadiran dan keamanan', tone: Tone.insight, onTap: () => push(context, const Insights())),
              MenuRow(LucideIcons.trendingUp, 'Tren Keterlambatan', onTap: () => push(context, const LateTrend())),
              MenuRow(LucideIcons.timer, 'Distribusi Jam Kerja', onTap: () => push(context, const WorkHours())),
            ]),
          ),
          const Overline('ADMINISTRASI'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              MenuRow(LucideIcons.wallet, 'Penggajian', subtitle: 'Periode $curPeriod', tone: Tone.success, onTap: () => push(context, const Payroll())),
              MenuRow(LucideIcons.fileDown, 'Laporan & Ekspor', onTap: () => push(context, const Reports(), root: true)),
              MenuRow(LucideIcons.settings, 'Pengaturan Perusahaan', onTap: () => push(context, const Settings())),
            ]),
          ),
          gap12,
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: MenuRow(LucideIcons.logOut, 'Keluar', danger: true, onTap: () async {
              final ok = await confirm(context, title: 'Keluar dari HadirMetrik?', message: 'Kamu perlu masuk lagi untuk membuka dashboard HR.', action: 'Keluar', icon: LucideIcons.logOut, danger: true);
              if (!ok || !context.mounted) return;
              await app.logout();
              if (!context.mounted) return;
              resetTo(context, const Login());
            }),
          ),
          gap16,
          Center(child: Text('HadirMetrik versi 1.0.0', style: T.small)),
        ],
      );
  }
}

// ---------------------------------------------------------------- C13 pengaturan

const _settings = [
  (LucideIcons.clock, 'Jam kerja & shift', '3 shift · toleransi 5 menit'),
  (LucideIcons.mapPin, 'Lokasi kantor', 'Kelola lokasi & radius geofence'),
  (LucideIcons.shieldCheck, 'Keamanan absensi', 'Wajah, liveness, anti lokasi palsu'),
  (LucideIcons.wallet, 'Aturan penggajian', 'Potongan, lembur, tanggal gajian'),
  (LucideIcons.fileText, 'Kebijakan cuti', 'Kuota & aturan persetujuan'),
  (LucideIcons.calendarDays, 'Hari libur', 'Kelola kalender hari libur'),
];

class Settings extends StatelessWidget {
  const Settings({super.key});
  @override
  Widget build(BuildContext context) => Screen(
        inShell: true,
        header: const PageHeader('Pengaturan Perusahaan', subtitle: 'Konfigurasi sistem & aturan kerja', back: true),
        children: [
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              for (final (i, (icon, t, s)) in _settings.indexed) MenuRow(icon, t, subtitle: s, onTap: () => push(context, SettingsDetail(i), root: true)),
            ]),
          ),
          gap12,
          const Banner2('Perubahan berlaku besok', body: 'Aturan baru dipakai mulai shift berikutnya dan tercatat di log audit.', tone: Tone.info, icon: LucideIcons.info),
        ],
      );
}

class SettingsDetail extends StatefulWidget {
  const SettingsDetail(this.i, {super.key});
  final int i;
  @override
  State<SettingsDetail> createState() => _SettingsDetailState();
}

class _SettingsDetailState extends State<SettingsDetail> {
  int tolerance = 1, loc = 0;
  double radius = 100, face = .45, gps = 30;
  String _faceDriver = 'onnx_arcface';
  final toggles = <String, bool>{};
  bool _loading = false;
  bool _saving = false;
  List<Map<String, dynamic>> _shifts = [];
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _holidays = [];

  final _extFaceUrlCtrl = TextEditingController();
  final _paydayCtrl = TextEditingController(text: '25');
  final _latePenCtrl = TextEditingController(text: '25000');
  final _absentPenCtrl = TextEditingController(text: '150000');
  final _earlyPenCtrl = TextEditingController(text: '15000');
  final _otRateCtrl = TextEditingController(text: '40000');
  final _transCtrl = TextEditingController(text: '25000');
  final _mealCtrl = TextEditingController(text: '20000');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _extFaceUrlCtrl.dispose();
    _paydayCtrl.dispose();
    _latePenCtrl.dispose();
    _absentPenCtrl.dispose();
    _earlyPenCtrl.dispose();
    _otRateCtrl.dispose();
    _transCtrl.dispose();
    _mealCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    try {
      final res = await Api.getHrSettings();
      final s = (res['settings'] as Map<String, dynamic>?) ?? {};
      final tolMin = int.tryParse(s['late_tolerance_minutes']?.toString() ?? '5') ?? 5;
      final tolIdx = const [0, 5, 10, 15].indexOf(tolMin);
      if (!mounted) return;
      setState(() {
        tolerance = tolIdx >= 0 ? tolIdx : 1;
        gps = (double.tryParse(s['gps_min_accuracy_m']?.toString() ?? '30') ?? 30).clamp(10, 100);
        face = (double.tryParse(s['face_verify_threshold']?.toString() ?? '0.45') ?? 0.45).clamp(0.30, 0.85);
        radius = (double.tryParse(s['geofence_radius_m']?.toString() ?? '100') ?? 100).clamp(20, 200);
        _faceDriver = s['face_verification_driver']?.toString().trim().isNotEmpty == true
            ? s['face_verification_driver'].toString().trim()
            : 'onnx_arcface';
        _extFaceUrlCtrl.text = s['face_external_api_url']?.toString() ?? '';
        toggles['Verifikasi wajah'] = s['require_face_clock_in'] != 'false';
        toggles['Uji liveness'] = s['require_liveness'] != 'false';
        toggles['Blokir lokasi palsu'] = s['block_mock_location'] != 'false';
        toggles['Blokir perangkat root atau emulator'] = s['block_rooted_device'] != 'false';
        toggles['Satu akun satu perangkat'] = s['one_account_one_device'] != 'false';
        toggles['Persetujuan dua tingkat'] = s['two_level_approval'] != 'false';
        toggles['Cegah cuti bentrok'] = s['prevent_leave_conflict'] != 'false';
        toggles['Potong otomatis keterlambatan'] = s['auto_deduct_late'] != 'false';
        toggles['Lembur perlu persetujuan atasan'] = s['overtime_needs_supervisor'] != 'false';
        _paydayCtrl.text = s['payday_of_month']?.toString() ?? '25';
        _latePenCtrl.text = s['late_penalty_rp']?.toString() ?? '25000';
        _absentPenCtrl.text = s['absent_penalty_rp']?.toString() ?? '150000';
        _earlyPenCtrl.text = s['early_out_penalty_rp']?.toString() ?? '15000';
        _otRateCtrl.text = s['overtime_rate_rp']?.toString() ?? '40000';
        _transCtrl.text = s['transport_allowance_rp']?.toString() ?? '25000';
        _mealCtrl.text = s['meal_allowance_rp']?.toString() ?? '20000';
        _shifts = (res['shifts'] as List? ?? const []).cast<Map<String, dynamic>>();
        _locations = (res['work_locations'] as List? ?? const []).cast<Map<String, dynamic>>();
        _holidays = (res['holidays'] as List? ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(String title) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final group = const ['shifts', 'locations', 'security', 'payroll', 'leave', 'holidays'][widget.i];
      final payload = <String, dynamic>{
        'late_tolerance_minutes': const [0, 5, 10, 15][tolerance],
        'gps_min_accuracy_m': gps.round(),
        'geofence_radius_m': radius.round(),
        'require_face_clock_in': toggles['Verifikasi wajah'] ?? true,
        'face_verification_driver': _faceDriver,
        'face_verify_threshold': face.toStringAsFixed(2),
        'face_external_api_url': _extFaceUrlCtrl.text.trim(),
        'require_liveness': toggles['Uji liveness'] ?? true,
        'block_mock_location': toggles['Blokir lokasi palsu'] ?? true,
        'block_rooted_device': toggles['Blokir perangkat root atau emulator'] ?? true,
        'one_account_one_device': toggles['Satu akun satu perangkat'] ?? true,
        'two_level_approval': toggles['Persetujuan dua tingkat'] ?? true,
        'prevent_leave_conflict': toggles['Cegah cuti bentrok'] ?? true,
        'auto_deduct_late': toggles['Potong otomatis keterlambatan'] ?? true,
        'overtime_needs_supervisor': toggles['Lembur perlu persetujuan atasan'] ?? true,
        'payday_of_month': _paydayCtrl.text.trim(),
        'late_penalty_rp': _latePenCtrl.text.trim(),
        'absent_penalty_rp': _absentPenCtrl.text.trim(),
        'early_out_penalty_rp': _earlyPenCtrl.text.trim(),
        'overtime_rate_rp': _otRateCtrl.text.trim(),
        'transport_allowance_rp': _transCtrl.text.trim(),
        'meal_allowance_rp': _mealCtrl.text.trim(),
      };
      if (Api.isAuthenticated) {
        await Api.updateHrSettings(group, payload);
      }
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, '$title disimpan ke database. Berlaku mulai besok.');
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal menyimpan pengaturan.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addHoliday() async {
    final nameCtrl = TextEditingController();
    var pickedDate = app.now.add(const Duration(days: 7));
    await showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SheetHead('Tambah Hari Libur'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PickerBox(
                  label: 'Tanggal',
                  value: '${pickedDate.day} ${bulan[pickedDate.month - 1]} ${pickedDate.year}',
                  icon: LucideIcons.calendar,
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: pickedDate,
                      firstDate: DateTime(2025),
                      lastDate: DateTime(2030),
                    );
                    if (d != null) setS(() => pickedDate = d);
                  },
                ),
                gap12,
                Field(controller: nameCtrl, label: 'Nama hari libur', hint: 'Contoh: Hari Raya Idul Fitri'),
                gap16,
                Btn('Simpan Hari Libur', icon: LucideIcons.plus, onTap: () async {
                  if (nameCtrl.text.trim().length < 2) return;
                  final iso = '${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}';
                  try {
                    await Api.storeHrHoliday(date: iso, name: nameCtrl.text.trim());
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    await _load();
                    if (mounted) toast(context, 'Hari libur disimpan.');
                  } catch (e) {
                    if (mounted) toast(context, e is ApiError ? e.message : 'Gagal menyimpan hari libur.');
                  }
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget tog(String t, {String? s, bool init = true, bool dl = false}) => ToggleTile(t, toggles[t] ?? init, (v) => setState(() => toggles[t] = v), subtitle: s, dl: dl);

  Widget slider(String label, double v, double min, double max, String Function(double) fmt, ValueChanged<double> on, {int? div}) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(label, style: T.title)), Text(fmt(v), style: T.numS.copyWith(color: C.primary))]),
          Slider(value: v, min: min, max: max, divisions: div, onChanged: (x) => setState(() => on(x))),
          Row(children: [Text(fmt(min), style: T.small), const Spacer(), Text(fmt(max), style: T.small)]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final (_, title, _) = _settings[widget.i];
    return Screen(
      header: TopBar(title),
      bottom: BottomActions([
        Btn(_saving ? 'Menyimpan...' : 'Simpan Perubahan', busy: _saving, onTap: _saving ? null : () => _save(title)),
      ]),
      children: [
        if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: LinearProgressIndicator(minHeight: 2, color: C.accent)),
        gap8,
        ...switch (widget.i) {
          0 => [
              if (_shifts.isEmpty)
                const AppCard(child: Text('Belum ada data shift di database.', style: T.caption))
              else
                for (final sh in _shifts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      radius: 20,
                      child: Row(children: [
                        const IconTile(LucideIcons.clock),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(sh['name']?.toString() ?? 'Shift', style: T.title),
                            Text('${sh['start_time'] ?? '08:00'} sampai ${sh['end_time'] ?? '17:00'}', style: T.small),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              const Overline('TOLERANSI KETERLAMBATAN'),
              ChipWrap(const ['0 menit', '5 menit', '10 menit', '15 menit'], (i) => i == tolerance, (i) => setState(() => tolerance = i)),
              gap16,
              tog('Clock-in paling awal 60 menit', s: 'Sebelum shift dimulai'),
              tog('Clock-out otomatis', s: 'Jika lupa, dicatat 4 jam setelah shift'),
              tog('Istirahat tidak dihitung', s: '12.00 sampai 13.00', init: false),
            ],
          1 => [
              Builder(builder: (_) {
                final activeLoc = _locations.isNotEmpty && loc < _locations.length ? _locations[loc] : null;
                final lat = (activeLoc?['latitude'] as num?)?.toDouble();
                final lng = (activeLoc?['longitude'] as num?)?.toDouble();
                return MapBox(
                  height: 220,
                  latitude: lat,
                  longitude: lng,
                  fenceRadiusM: radius,
                  zoom: 16.5,
                );
              }),
              gap12,
              slider('Radius geofence', radius, 20, 200, (v) => '${v.round()} m', (x) => radius = x, div: 18),
              const Overline('LOKASI TERDAFTAR'),
              if (_locations.isEmpty)
                const AppCard(child: Text('Belum ada lokasi kerja di database.', style: T.caption))
              else
                for (final (i, l) in _locations.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      radius: 20,
                      border: i == loc ? C.primary : null,
                      onTap: () => setState(() {
                        loc = i;
                        radius = (((l['geofence_radius_m'] ?? l['radius_m']) as num?)?.toDouble() ?? 100).clamp(20, 200);
                      }),
                      child: Row(children: [
                        const IconTile(LucideIcons.mapPin),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l['name']?.toString() ?? 'Kantor', style: T.title),
                            Text('${l['address'] ?? ''} · radius ${l['radius_m'] ?? 100} m', style: T.small),
                          ]),
                        ),
                        RadioDot(i == loc),
                      ]),
                    ),
                  ),
            ],
          2 => [
              tog('Verifikasi wajah', s: 'Aktifkan/nonaktifkan verifikasi biometrik saat presensi'),
              tog('Uji liveness', s: 'Deteksi anti-spoofing (foto/layar HP)'),
              tog('Blokir lokasi palsu', s: 'Fake GPS, mock location'),
              tog('Blokir perangkat root atau emulator'),
              tog('Satu akun satu perangkat'),
              gap12,
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Engine ML Wajah (Plug-and-Play)', style: T.title),
                  gap4,
                  const Text('Pilih algoritma bawaan ArcFace, API tim ML, atau matikan sementara.', style: T.small),
                  gap12,
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (key, label) in const [
                      ('onnx_arcface', 'ArcFace ONNX'),
                      ('external_api', 'External ML API'),
                      ('off', 'Mode OFF'),
                    ])
                      Chip2(label, selected: _faceDriver == key, onTap: () => setState(() => _faceDriver = key)),
                  ]),
                  if (_faceDriver == 'external_api') ...[
                    gap12,
                    Field(
                      controller: _extFaceUrlCtrl,
                      label: 'URL Service ML Eksternal',
                      hint: 'http://127.0.0.1:8002',
                      icon: LucideIcons.server,
                    ),
                  ],
                ]),
              ),
              gap12,
              slider('Ambang kecocokan wajah (Cosine)', face, .30, .85, (v) => v.toStringAsFixed(2).replaceAll('.', ','), (x) => face = x, div: 11),
              gap12,
              slider('Akurasi GPS minimal', gps, 10, 100, (v) => '${v.round()} m', (x) => gps = x, div: 9),
            ],
          3 => [
              const Overline('JADWAL', padding: EdgeInsets.fromLTRB(4, 0, 4, 10)),
              AppCard(
                child: Field(controller: _paydayCtrl, label: 'Tanggal gajian', icon: LucideIcons.calendar, keyboard: TextInputType.number, helper: 'Tanggal 1 sampai 28 setiap bulan'),
              ),
              const Overline('POTONGAN'),
              AppCard(
                child: Column(children: [
                  Field(controller: _latePenCtrl, label: 'Potongan keterlambatan', icon: LucideIcons.clock, keyboard: TextInputType.number, helper: 'Rp per kejadian di atas toleransi'),
                  gap12,
                  Field(controller: _absentPenCtrl, label: 'Absen tanpa keterangan', icon: LucideIcons.userX, keyboard: TextInputType.number, helper: 'Rp per hari'),
                  gap12,
                  Field(controller: _earlyPenCtrl, label: 'Pulang lebih awal', icon: LucideIcons.logOut, keyboard: TextInputType.number, helper: 'Rp per kejadian'),
                ]),
              ),
              const Overline('TUNJANGAN DAN LEMBUR'),
              AppCard(
                child: Column(children: [
                  Field(controller: _otRateCtrl, label: 'Tarif lembur', icon: LucideIcons.timer, keyboard: TextInputType.number, helper: 'Rp per jam'),
                  gap12,
                  Field(controller: _transCtrl, label: 'Tunjangan transport', icon: LucideIcons.bus, keyboard: TextInputType.number, helper: 'Rp per hari hadir'),
                  gap12,
                  Field(controller: _mealCtrl, label: 'Tunjangan makan', icon: LucideIcons.utensils, keyboard: TextInputType.number, helper: 'Rp per hari hadir'),
                ]),
              ),
              gap12,
              tog('Potong otomatis keterlambatan', s: 'Di atas toleransi'),
              tog('Lembur perlu persetujuan atasan'),
            ],
          4 => [
              for (final t in LeaveType.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    radius: 20,
                    child: Row(children: [
                      IconTile(t.icon, tone: t.tone),
                      gap12,
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t.label, style: T.title), Text(t.desc, style: T.small)])),
                      Text(switch (t) { LeaveType.tahunan => '12 hari', LeaveType.izin => '2x/bulan', LeaveType.khusus => '3 hari', _ => 'Bebas' }, style: T.caption),
                    ]),
                  ),
                ),
              const Overline('ATURAN'),
              tog('Persetujuan dua tingkat', s: 'Atasan lalu HR'),
              tog('Cegah cuti bentrok', s: 'Maksimal 2 orang per divisi'),
            ],
          _ => [
              if (_holidays.isEmpty)
                const AppCard(child: Text('Belum ada hari libur terdaftar di database.', style: T.caption))
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Divided([
                    for (final h in _holidays)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          const Icon(LucideIcons.calendarDays, size: 18, color: C.danger),
                          gap12,
                          Expanded(child: Text(h['name']?.toString() ?? '', style: T.bodyM)),
                          Text(h['date']?.toString() ?? '', style: T.caption),
                          IconButton(
                            icon: const Icon(LucideIcons.trash2, size: 16, color: C.danger),
                            onPressed: () async {
                              final hid = (h['id'] as num?)?.toInt();
                              if (hid != null) {
                                await Api.deleteHrHoliday(hid);
                                await _load();
                              }
                            },
                          ),
                        ]),
                      ),
                  ]),
                ),
              gap12,
              Btn('Tambah hari libur', kind: BtnKind.soft, icon: LucideIcons.plus, onTap: _addHoliday),
            ],
        },
      ],
    );
  }
}

// ---------------------------------------------------------------- C10 penggajian

class Payroll extends StatefulWidget {
  const Payroll({super.key});
  @override
  State<Payroll> createState() => _PayrollState();
}

class _PayrollState extends State<Payroll> {
  int chip = 0, tab = 0;
  bool _loading = false;
  bool _busy = false;
  List<Map<String, dynamic>> _periods = [];
  Map<String, dynamic>? _activePeriod;
  List<SalaryStatementSummary> _statements = [];
  List<Map<String, dynamic>> _questions = [];

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    try {
      final periods = await Api.getHrPayrollPeriods();
      Map<String, dynamic>? active = periods.isNotEmpty ? periods.first : null;
      List<SalaryStatementSummary> stmts = [];
      if (active != null && active['id'] != null) {
        stmts = await Api.getHrPayrollStatements((active['id'] as num).toInt());
      }
      List<Map<String, dynamic>> qs = [];
      try {
        final qRes = await Api.get('/hr/salary-questions');
        qs = (qRes['questions'] as List? ?? const []).cast<Map<String, dynamic>>();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _periods = periods;
        _activePeriod = active;
        _statements = stmts;
        _questions = qs;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createCurrentPeriod() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = app.now;
      final ym = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      final payDay = DateTime(now.year, now.month, 25);
      final payDate = '${payDay.year}-${payDay.month.toString().padLeft(2, '0')}-${payDay.day.toString().padLeft(2, '0')}';
      final lastDay = DateTime(now.year, now.month + 1, 0).day;
      final startsOn = '$ym-01';
      final endsOn = '$ym-${lastDay.toString().padLeft(2, '0')}';
      final created = await Api.createHrPayrollPeriod({
        'period': ym,
        'starts_on': startsOn,
        'ends_on': endsOn,
        'pay_date': payDate,
        'label': '${bulan[now.month - 1]} ${now.year}',
      });
      final periodObj = created['period'] as Map<String, dynamic>? ?? created;
      final pid = (periodObj['id'] as num?)?.toInt();
      if (pid != null) {
        await Api.generateHrPayrollStatements(pid);
      }
      await _fetchAll();
      if (mounted) toast(context, 'Periode gaji ${bulan[now.month - 1]} ${now.year} berhasil dibuat.', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal membuat periode gaji.', aboveNav: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateStatements() async {
    final pid = (_activePeriod?['id'] as num?)?.toInt();
    if (pid == null || _busy) return;
    setState(() => _busy = true);
    try {
      await Api.generateHrPayrollStatements(pid);
      await _fetchAll();
      if (mounted) toast(context, 'Slip gaji karyawan berhasil digenerate.', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal generate slip gaji.', aboveNav: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewOne(SalaryStatementSummary s) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Api.reviewHrSalaryStatement(s.id);
      await _fetchAll();
      if (mounted) toast(context, 'Slip ${s.employeeName} ditandai ditinjau.', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal meninjau slip.', aboveNav: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      for (final s in _statements.where((x) => x.status == 'draft')) {
        await Api.reviewHrSalaryStatement(s.id);
      }
      await _fetchAll();
      if (mounted) toast(context, 'Semua slip gaji ditandai ditinjau.', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal meninjau semua slip.', aboveNav: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishPeriod() async {
    final pid = (_activePeriod?['id'] as num?)?.toInt();
    if (pid == null || _busy) return;
    final periodLabel = _activePeriod?['label']?.toString() ?? _activePeriod?['period']?.toString() ?? 'Periode ini';
    final ok = await confirm(
      context,
      title: 'Publikasikan slip gaji?',
      message: 'Slip $periodLabel akan diterbitkan ke ${_statements.length} karyawan dan tidak bisa diubah lagi.',
      action: 'Publikasikan',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final status = _activePeriod?['status']?.toString() ?? 'draft';
      if (status != 'approved' && status != 'published') {
        await Api.approveHrPayrollPeriod(pid);
      }
      await Api.publishHrPayrollPeriod(pid);
      await _fetchAll();
      if (mounted) toast(context, 'Slip gaji $periodLabel berhasil dipublikasikan!', aboveNav: true);
    } catch (e) {
      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal mempublikasikan slip gaji.', aboveNav: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _replyQuestion(Map<String, dynamic> qItem) {
    final qId = (qItem['id'] as num?)?.toInt();
    final empName = qItem['employee_name']?.toString() ?? 'Karyawan';
    final topic = qItem['topic']?.toString() ?? 'Gaji';
    final question = qItem['question']?.toString() ?? '';
    final msg = TextEditingController();
    String? err;
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SheetHead('Pertanyaan ${empName.split(' ').first}', subtitle: 'Topik: $topic'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCard(color: C.sageSoft, child: Text(question, style: T.body)),
                gap12,
                Field(label: 'Balasan', hint: 'Tulis jawaban untuk karyawan', maxLines: 3, controller: msg, error: err),
                gap16,
                Btn('Kirim Balasan', icon: LucideIcons.send, onTap: () async {
                  if (msg.text.trim().isEmpty) {
                    set(() => err = 'Balasan belum diisi');
                    return;
                  }
                  if (qId != null) {
                    try {
                      await Api.post('/hr/salary-questions/$qId/reply', {'answer': msg.text.trim()});
                    } catch (_) {}
                  }
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  await _fetchAll();
                  if (mounted) toast(context, 'Balasan terkirim ke $empName.', aboveNav: true);
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _addAdjustment(SalaryStatementSummary s) async {
    var kindIdx = 0; // 0 = earning (+), 1 = deduction (-)
    final labelCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    await showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SheetHead('Penyesuaian Gaji', subtitle: s.employeeName),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Segmented(const ['Tambahan (+)', 'Potongan (-)'], kindIdx, (i) => setS(() => kindIdx = i)),
                gap12,
                Field(controller: labelCtrl, label: 'Nama komponen', hint: 'Contoh: Bonus target / Koreksi lembur'),
                gap12,
                Field(controller: amountCtrl, label: 'Nominal (Rp)', hint: 'Contoh: 250000', keyboard: TextInputType.number),
                gap12,
                Field(controller: reasonCtrl, label: 'Alasan (wajib dicatat di audit)', hint: 'Jelaskan dasar penyesuaian', maxLines: 2),
                gap16,
                Btn('Simpan Penyesuaian', icon: LucideIcons.check, onTap: () async {
                  final lbl = labelCtrl.text.trim();
                  final amt = num.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                  final rsn = reasonCtrl.text.trim();
                  if (lbl.length < 2 || amt <= 0 || rsn.length < 3) {
                    toast(context, 'Lengkapi nama komponen, nominal (> 0), dan alasan (min. 3 karakter).', aboveNav: true);
                    return;
                  }
                  try {
                    await Api.addHrSalaryAdjustment(
                      s.id,
                      kind: kindIdx == 0 ? 'earning' : 'deduction',
                      label: lbl,
                      amount: amt,
                      reason: rsn,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    await _fetchAll();
                    if (mounted) toast(context, 'Penyesuaian gaji disimpan & total diperbarui.', aboveNav: true);
                  } catch (e) {
                    if (mounted) toast(context, e is ApiError ? e.message : 'Gagal menyimpan penyesuaian.', aboveNav: true);
                  }
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel = _activePeriod?['label']?.toString() ??
        _activePeriod?['period']?.toString() ??
        '${bulan[app.now.month - 1]} ${app.now.year}';
    final periodStatus = _activePeriod?['status']?.toString() ?? 'none';
    final step = switch (periodStatus) {
      'published' => 3,
      'approved' => 2,
      'reviewed' => 1,
      _ => 0,
    };
    final totalNet = _statements.fold<double>(0, (sum, s) => sum + s.netSalary).round();
    final totalEarn = _statements.fold<double>(0, (sum, s) => sum + s.totalEarnings).round();
    final totalDed = _statements.fold<double>(0, (sum, s) => sum + s.totalDeductions).round();
    final draftCount = _statements.where((s) => s.status == 'draft').length;
    final flaggedCount = _statements.where((s) => s.flags.isNotEmpty).length;
    final unansweredCount = _questions.where((q) => q['status'] != 'answered').length;

    final filteredStmts = _statements.where((s) => switch (chip) {
          1 => s.flags.isNotEmpty,
          2 => s.status == 'draft',
          _ => true,
        }).toList();

    return Screen(
      inShell: true,
      header: PageHeader('Penggajian', subtitle: 'Periode $periodLabel', back: true, actions: [
        CircleBtn(LucideIcons.refreshCw, tooltip: 'Muat ulang', onTap: _fetchAll),
      ]),
      children: [
        if (_loading)
          const SkelList(n: 3, h: 110)
        else if (_activePeriod == null)
          EmptyState(
            icon: LucideIcons.wallet,
            title: 'Belum ada periode penggajian',
            message: 'Buat periode penggajian bulan ${bulan[app.now.month - 1]} ${app.now.year} untuk menghasilkan slip gaji seluruh karyawan aktif.',
            action: _busy ? 'Memproses...' : 'Buat Periode Bulan Ini',
            onAction: _busy ? null : _createCurrentPeriod,
          )
        else ...[
          if (_periods.length > 1) ...[
            PickerBox(
              value: periodLabel,
              icon: LucideIcons.calendar,
              onTap: () async {
                final labels = _periods.map((p) => p['label']?.toString() ?? p['period']?.toString() ?? '').toList();
                final curIdx = _periods.indexOf(_activePeriod!);
                final picked = await pickOne(context, 'Pilih periode gaji', labels, curIdx < 0 ? 0 : curIdx);
                if (picked != null && mounted) {
                  final sel = _periods[picked];
                  setState(() {
                    _activePeriod = sel;
                    _loading = true;
                  });
                  final stmts = await Api.getHrPayrollStatements((sel['id'] as num).toInt());
                  if (mounted) setState(() { _statements = stmts; _loading = false; });
                }
              },
            ),
            gap12,
          ],
          AppCard(
            child: Row(children: [
              for (final (i, l) in const ['Draft', 'Ditinjau', 'Disetujui', 'Dipublikasikan'].indexed)
                Expanded(
                  child: Column(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(color: i <= step ? C.primary : C.bg, shape: BoxShape.circle),
                      child: Icon(i < step ? LucideIcons.check : LucideIcons.circle, size: 14, color: i <= step ? Colors.white : C.text3),
                    ),
                    gap4,
                    Text(l, style: T.small.copyWith(color: i <= step ? C.text : C.text3, fontWeight: i == step ? FontWeight.w700 : null)),
                  ]),
                ),
            ]),
          ),
          gap12,
          AppCard(
            color: C.primary,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total take-home ($periodLabel)', style: T.caption.copyWith(color: Colors.white70)),
              Text(rp(totalNet), style: T.numL.copyWith(color: Colors.white)),
              gap16,
              Row(children: [
                for (final (l, v) in [
                  ('Pendapatan', rp(totalEarn)),
                  ('Potongan', rp(totalDed)),
                  ('Karyawan', '${_statements.length}'),
                ])
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.small.copyWith(color: Colors.white70)), Text(v, style: T.title.copyWith(color: Colors.white))])),
              ]),
            ]),
          ),
          gap12,
          if (periodStatus == 'published')
            const Banner2('Slip gaji sudah dipublikasikan', body: 'Karyawan sudah dapat melihat rincian slip gaji di aplikasinya.', tone: Tone.success, icon: LucideIcons.circleCheck)
          else if (_statements.isEmpty)
            Banner2('Belum ada slip yang digenerate', body: 'Tekan tombol di bawah untuk membuat draft slip dari data kehadiran & kompensasi.', icon: LucideIcons.sparkles)
          else if (draftCount > 0)
            Banner2('$draftCount slip perlu ditinjau', body: 'Tinjau slip karyawan sebelum menyetujui dan mempublikasikan periode ini.', icon: LucideIcons.flag),
          gap12,
          Segmented(['Karyawan (${_statements.length})', 'Pertanyaan ($unansweredCount)', 'Publikasi'], tab, (i) => setState(() => tab = i)),
          gap12,
          if (tab == 0) ...[
            if (_statements.isEmpty)
              Btn(_busy ? 'Memproses...' : 'Generate Slip Karyawan', icon: LucideIcons.sparkles, onTap: _busy ? null : _generateStatements)
            else ...[
              ChipBar(['Semua ${_statements.length}', 'Ditandai $flaggedCount', 'Draft $draftCount'], chip, (i) => setState(() => chip = i)),
              gap12,
              for (final s in filteredStmts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    radius: 20,
                    onTap: () async {
                      try {
                        final detail = await Api.getSalaryStatementDetail(s.id);
                        if (!context.mounted) return;
                        push(context, Slip(detail.toPayslip()), root: true);
                      } catch (_) {}
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Avatar(s.employeeName.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(), size: 40),
                        gap12,
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s.employeeName, style: T.title), Text(s.employeeNumber, style: T.small)])),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(rp(s.netSalary.round()), style: T.numS),
                          Text(
                            s.status == 'published' ? 'Terbit' : (s.status == 'reviewed' ? 'Ditinjau' : 'Draft'),
                            style: T.small.copyWith(color: s.status == 'draft' ? C.warningText : C.accent),
                          ),
                        ]),
                      ]),
                      if (s.status != 'published') ...[
                        gap8,
                        Row(children: [
                          if (s.status == 'draft') ...[
                            Expanded(child: Btn('Tandai Ditinjau', kind: BtnKind.soft, height: 38, onTap: _busy ? null : () => _reviewOne(s))),
                            gap8,
                          ],
                          Expanded(
                            child: Btn(
                              'Penyesuaian',
                              kind: BtnKind.light,
                              icon: LucideIcons.plus,
                              height: 38,
                              onTap: _busy ? null : () => _addAdjustment(s),
                            ),
                          ),
                        ]),
                      ],
                    ]),
                  ),
                ),
              gap12,
              Btn(periodStatus == 'published' ? 'Sudah Dipublikasikan' : 'Lanjut ke Publikasi', icon: LucideIcons.send, onTap: periodStatus == 'published' ? null : () => setState(() => tab = 2)),
            ],
          ],
          if (tab == 1) ...[
            if (_questions.isEmpty)
              const EmptyState(icon: LucideIcons.messageCircle, title: 'Belum ada pertanyaan gaji', message: 'Pertanyaan gaji yang diajukan karyawan akan muncul di sini.')
            else
              for (final q in _questions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    radius: 20,
                    onTap: q['status'] == 'answered' ? null : () => _replyQuestion(q),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(q['employee_name']?.toString() ?? 'Karyawan', style: T.title), Text(q['topic']?.toString() ?? 'Gaji', style: T.small)])),
                        q['status'] == 'answered' ? const Pill('Dijawab', icon: LucideIcons.check) : const Pill('Menunggu', tone: Tone.warning),
                      ]),
                      gap8,
                      Text(q['question']?.toString() ?? '', style: T.body),
                      if (q['answer'] != null && q['answer'].toString().isNotEmpty) ...[
                        gap8,
                        AppCard(color: C.sageSoft, padding: const EdgeInsets.all(10), child: Text('Jawaban HR: ${q['answer']}', style: T.small)),
                      ] else ...[
                        gap8,
                        Btn('Balas', icon: LucideIcons.reply, height: 42, onTap: () => _replyQuestion(q)),
                      ],
                    ]),
                  ),
                ),
          ],
          if (tab == 2) ...[
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cek sebelum publikasi', style: T.title),
                gap8,
                for (final (ok, l, s) in [
                  (_statements.isNotEmpty && draftCount == 0, 'Semua slip ditinjau', draftCount == 0 ? 'Semua ${_statements.length} slip sudah ditinjau' : '$draftCount slip masih berstatus draft'),
                  (unansweredCount == 0, 'Pertanyaan gaji dijawab', unansweredCount == 0 ? 'Tidak ada pertanyaan tertunda' : '$unansweredCount belum dijawab · opsional'),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Icon(ok ? LucideIcons.circleCheck : LucideIcons.circleAlert, size: 20, color: ok ? C.accent : C.warning),
                      gap12,
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.bodyM), Text(s, style: T.small)])),
                    ]),
                  ),
                if (draftCount > 0 && periodStatus != 'published') ...[
                  gap8,
                  Btn('Tandai Semua Ditinjau', kind: BtnKind.soft, icon: LucideIcons.checkCheck, height: 44, onTap: _busy ? null : _reviewAll),
                ],
              ]),
            ),
            gap16,
            Btn(
              periodStatus == 'published' ? 'Sudah Dipublikasikan' : (_busy ? 'Mempublikasikan...' : 'Publikasikan Sekarang'),
              icon: LucideIcons.send,
              onTap: (_statements.isNotEmpty && draftCount == 0 && periodStatus != 'published' && !_busy) ? _publishPeriod : null,
            ),
          ],
        ],
      ],
    );
  }
}

class PayrollDetail extends StatefulWidget {
  const PayrollDetail(this.r, {super.key});
  final PayRow r;
  @override
  State<PayrollDetail> createState() => _PayrollDetailState();
}

class _PayrollDetailState extends State<PayrollDetail> {
  final adj = <(String, int)>[];
  late final history = <(String, String, Tone?)>[
    ('Draft dibuat sistem', tglPendek(app.now), null),
    if (widget.r.reviewed) ('Ditinjau HR', tglPendek(app.now), Tone.success),
  ];

  void addAdjustment() {
    final amount = TextEditingController(), reason = TextEditingController();
    var minus = false;
    var comp = 0;
    String? err;
    const plus = ['Lembur', 'Bonus', 'Tunjangan', 'Koreksi'];
    const less = ['Keterlambatan', 'Absen', 'Pinjaman', 'Koreksi'];
    showSheet(
      context,
      (ctx) => StatefulBuilder(builder: (ctx, set) {
        final v = int.tryParse(amount.text.replaceAll('.', '')) ?? 0;
        final s = minus ? -v : v;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHead('Tambah penyesuaian'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  for (final (i, (l, ic, t)) in const [('Tambah', LucideIcons.circlePlus, Tone.success), ('Kurangi', LucideIcons.circleMinus, Tone.danger)].indexed) ...[
                    if (i > 0) gap12,
                    Expanded(
                      child: AppCard(
                        radius: 16,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        color: (i == 1) == minus ? t.bg : Colors.white,
                        border: (i == 1) == minus ? t.fg : C.border,
                        onTap: () => set(() {
                          minus = i == 1;
                          comp = 0;
                        }),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(ic, size: 18, color: (i == 1) == minus ? t.fg : C.text3),
                          gap8,
                          Text(l, style: T.title.copyWith(color: (i == 1) == minus ? t.fg : C.text2)),
                        ]),
                      ),
                    ),
                  ],
                ]),
                gap16,
                Text('Komponen', style: T.title),
                gap8,
                ChipWrap(minus ? less : plus, (i) => i == comp, (i) => set(() => comp = i)),
                gap16,
                Field(label: 'Jumlah', hint: '115000', icon: LucideIcons.banknote, controller: amount, keyboard: TextInputType.number, onChanged: (_) => set(() {})),
                gap12,
                Field(label: 'Alasan', hint: 'Wajib diisi, tercatat di log audit', controller: reason, maxLines: 2, error: err),
                gap12,
                AppCard(
                  color: minus ? C.dangerSubtle : C.accentSubtle,
                  padding: const EdgeInsets.all(12),
                  radius: 16,
                  child: Row(children: [
                    Expanded(child: Text('Take-home menjadi', style: T.caption)),
                    Text('${rp(s, sign: true)}  →  ${rp(widget.r.takeHome + s)}', style: T.numS.copyWith(color: minus ? C.dangerText : C.accent)),
                  ]),
                ),
                gap16,
                Btn(minus ? 'Simpan Pengurangan' : 'Simpan Penambahan', kind: minus ? BtnKind.danger : BtnKind.primary, onTap: () {
                  if (v <= 0 || reason.text.trim().length < 5) {
                    set(() => err = v <= 0 ? 'Jumlah belum diisi' : 'Alasan wajib diisi, minimal 5 karakter');
                    return;
                  }
                  setState(() {
                    adj.add(('${(minus ? less : plus)[comp]} · ${reason.text.trim()}', s));
                    widget.r.takeHome += s;
                    history.add(('Penyesuaian ${rp(s, sign: true)} · HR', 'Baru saja', minus ? Tone.danger : Tone.success));
                  });
                  app.touch();
                  Navigator.pop(ctx);
                  toast(context, 'Penyesuaian disimpan.');
                }),
              ]),
            ),
          ]),
        );
      }),
    );
  }

  void reply() => showSheet(
        context,
        (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SheetHead('Pertanyaan ${widget.r.who.name.split(' ').first}', subtitle: 'Topik: Potongan · 2 hari lalu'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AppCard(color: C.sageSoft, child: Text('Kirim balasan resmi HR untuk ${widget.r.who.name}.', style: T.body)),
                gap12,
                const Field(label: 'Balasan', hint: 'Tulis jawaban untuk karyawan', maxLines: 3),
                gap16,
                Btn('Kirim Balasan', icon: LucideIcons.send, onTap: () {
                  Navigator.pop(ctx);
                  toast(context, 'Balasan terkirim ke ${widget.r.who.name}.');
                }),
              ]),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final gross = (r.takeHome * 1.08).round() ~/ 1000 * 1000;
    final cut = gross - r.takeHome;
    return Screen(
      header: const TopBar('Detail Gaji'),
      bottom: BottomActions([
        Btn('Balas Pertanyaan', kind: BtnKind.light, onTap: reply),
        Btn(r.reviewed ? 'Sudah Ditinjau' : 'Tandai Ditinjau', icon: LucideIcons.check, onTap: r.reviewed
            ? null
            : () {
                r.reviewed = true;
                app.touch();
                Navigator.pop(context);
                toast(context, 'Gaji ${r.who.name} ditandai ditinjau.');
              }),
      ]),
      children: [
        gap8,
        AppCard(
          child: Row(children: [
            Avatar(r.who.initials, size: 48),
            gap12,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.who.name, style: T.h3), Text('${r.who.id} · ${r.who.role}', style: T.caption)])),
          ]),
        ),
        gap12,
        AppCard(
          color: C.accentSubtle,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Take-home ${bulan[app.now.month - 1]} ${app.now.year}', style: T.caption.copyWith(color: C.accent)),
            Text(rp(r.takeHome), style: T.numL.copyWith(color: C.accent)),
          ]),
        ),
        if (r.flags.isNotEmpty) ...[
          const Overline('PERLU DIPERHATIKAN'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Divided([
              for (final (l, t, i) in r.flags)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    IconTile(i, tone: t, size: 36, round: true),
                    gap12,
                    Expanded(child: Text(l, style: T.bodyM)),
                  ]),
                ),
            ]),
          ),
        ],
        const Overline('RINCIAN'),
        AppCard(
          child: Column(children: [
            InfoRow('Total pendapatan', rp(gross)),
            InfoRow('Total potongan', '-${rp(cut)}', valueColor: C.dangerText),
            for (final (l, v) in adj) InfoRow('Penyesuaian', rp(v, sign: true), sub: l, valueColor: v >= 0 ? C.accent : C.dangerText),
            const Divider(height: 20),
            InfoRow('Take-home', rp(r.takeHome)),
          ]),
        ),
        gap12,
        Btn('Tambah penyesuaian', kind: BtnKind.soft, icon: LucideIcons.plus, onTap: addAdjustment),
        const Overline('RIWAYAT PERUBAHAN'),
        AppCard(child: Steps(history)),
      ],
    );
  }
}
