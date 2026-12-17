import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../api.dart';
import '../data.dart';
import '../models/administrative_request.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'hr_main.dart';
import 'hr_people.dart';
import 'leave.dart';
import 'tasks.dart';

String get _today => tglPendek(app.now);

/// HR's task list loaded from backend.
List<TaskItem> hrTaskList() => [
      ...app.hrTasks,
      ...app.tasks.where((t) => t.status == TaskStatus.review && !app.hrTasks.contains(t)),
    ];

// ---------------------------------------------------------------- C07 tugas

class HrTasks extends StatefulWidget {
  const HrTasks({super.key});
  @override
  State<HrTasks> createState() => _HrTasksState();
}

class _HrTasksState extends State<HrTasks> {
  int chip = 0;
  List<TaskItem> _tasks = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!Api.isAuthenticated) return;
    setState(() => _loading = true);
    try {
      final res = await Api.getHrTasks();
      final rawList = res['tasks'];
      if (rawList is List && mounted) {
        setState(() {
          _tasks = [
            for (final item in rawList)
              if (item is Map<String, dynamic>) TaskItem.fromHrApi(item),
          ];
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final all = Api.isAuthenticated ? _tasks : hrTaskList();
          final list = all
              .where((t) => switch (chip) {
                    1 => t.status == TaskStatus.proses || t.status == TaskStatus.revisi,
                    2 => t.status == TaskStatus.review,
                    3 => t.status == TaskStatus.terlambat || t.overdue,
                    4 => t.status == TaskStatus.selesai,
                    _ => true,
                  })
              .toList();
          final activeCount = all.where((t) => t.status == TaskStatus.proses || t.status == TaskStatus.revisi).length;
          final reviewCount = all.where((t) => t.status == TaskStatus.review).length;
          final lateCount = all.where((t) => t.status == TaskStatus.terlambat || t.overdue).length;
          final completedCount = all.where((t) => t.status == TaskStatus.selesai).length;
          final onTimeRate = all.isEmpty ? '100%' : '${((all.where((t) => !t.overdue).length / all.length) * 100).round()}%';

          return Stack(children: [
            RefreshIndicator(
              onRefresh: _fetch,
              child: Screen(
                inShell: true,
                header: const PageHeader('Tugas', subtitle: 'Semua divisi · Dinamis Database'),
                children: [
                  AppCard(
                    child: Row(children: [
                      for (final (v, l, c) in [
                        ('$activeCount', 'Tugas aktif', C.text),
                        (onTimeRate, 'Tepat waktu', C.accent),
                        ('$lateCount', 'Terlambat', C.dangerText),
                      ])
                        Expanded(child: Column(children: [Text(v, style: T.numM.copyWith(color: c)), Text(l, style: T.small)])),
                    ]),
                  ),
                  gap12,
                  if (lateCount > 0)
                    Banner2(
                      '$lateCount tugas lewat tenggat',
                      body: 'Terdapat tugas melewati batas waktu yang membutuhkan perhatian.',
                      tone: Tone.danger,
                      icon: LucideIcons.clockAlert,
                      trailing: TextButton(
                        onPressed: () async {
                          final overdueList = all.where((t) => t.overdue && t.id != null).toList();
                          if (Api.isAuthenticated && overdueList.isNotEmpty) {
                            var sent = 0;
                            for (final t in overdueList) {
                              try {
                                await Api.remindHrTask(t.id!);
                                sent++;
                              } catch (_) {}
                            }
                            if (context.mounted) {
                              toast(context, 'Pengingat dikirim untuk $sent tugas terlambat.', aboveNav: true);
                            }
                          } else {
                            toast(context, 'Pengingat dikirim ke $lateCount tugas.', aboveNav: true);
                          }
                        },
                        child: Text('Ingatkan', style: T.button.copyWith(color: C.dangerText)),
                      ),
                    ),
                  gap12,
                  ChipBar([
                    'Semua ${all.length}',
                    'Berjalan $activeCount',
                    'Review $reviewCount',
                    'Terlambat $lateCount',
                    'Selesai $completedCount',
                  ], chip, (i) => setState(() => chip = i), padding: EdgeInsets.zero),
                  gap12,
                  if (_loading && all.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (list.isEmpty)
                    const EmptyState(icon: LucideIcons.clipboardCheck, title: 'Tidak ada tugas', message: 'Belum ada tugas di kategori ini.')
                  else
                    for (final t in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TaskCard(
                          t,
                          hr: true,
                          onTap: () async {
                            await push(context, TaskReview(t), root: true);
                            _fetch();
                          },
                        ),
                      ),
                ],
              ),
            ),
            Positioned(
              right: 20,
              bottom: navClearance - 8,
              child: FloatingActionButton.extended(
                heroTag: 'task',
                backgroundColor: C.primary,
                foregroundColor: Colors.white,
                onPressed: () async {
                  final created = await push(context, const CreateTask(), root: true);
                  if (created == true) {
                    _fetch();
                  }
                },
                icon: const Icon(LucideIcons.plus, size: 20),
                label: Text('Buat Tugas', style: T.button.copyWith(color: Colors.white)),
              ),
            ),
          ]);
        },
      );
}

class CreateTask extends StatefulWidget {
  const CreateTask({super.key, this.assignee});
  final String? assignee;
  @override
  State<CreateTask> createState() => _CreateTaskState();
}

class _CreateTaskState extends State<CreateTask> {
  final title = TextEditingController(), desc = TextEditingController(), item = TextEditingController();
  final pickedEmpIds = <int>{};
  final checklist = <String>[];
  final remind = {0};
  int mode = 0, div = 0, prio = 1;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 2, hours: 4));
  bool proof = true, tried = false, busy = false;
  List<Map<String, dynamic>> _dbEmployees = [];
  List<Map<String, dynamic>> _dbDivisions = [];

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final res = await Api.getHrTaskOptions();
      if (mounted) {
        setState(() {
          final rawEmps = res['employees'] as List? ?? [];
          final rawDivs = res['divisions'] as List? ?? [];
          _dbEmployees = [
            for (final e in rawEmps)
              if (e is Map<String, dynamic>) e,
          ];
          _dbDivisions = [
            for (final d in rawDivs)
              if (d is Map<String, dynamic>) d,
          ];
          if (_dbEmployees.isNotEmpty && pickedEmpIds.isEmpty) {
            pickedEmpIds.add(_dbEmployees.first['id'] as int);
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [title, desc, item]) {
      c.dispose();
    }
    super.dispose();
  }

  List<int> get targetEmployeeIds {
    if (mode == 1) {
      if (_dbDivisions.isEmpty || div >= _dbDivisions.length) return [];
      final targetDivId = _dbDivisions[div]['id'];
      return [
        for (final e in _dbEmployees)
          if (e['division_id'] == targetDivId) e['id'] as int,
      ];
    }
    return pickedEmpIds.toList();
  }

  String get deadline => '${tglPendek(_dueDate)}, ${hm(_dueDate)} WIB';

  Future<void> create() async {
    setState(() => tried = true);
    final targetIds = targetEmployeeIds;
    if (title.text.trim().length < 5 || targetIds.isEmpty) return;
    setState(() => busy = true);

    try {
      final body = <String, dynamic>{
        'title': title.text.trim(),
        if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
        'priority': switch (prio) {
          0 => 'low',
          2 => 'high',
          _ => 'medium',
        },
        'assignee_ids': targetIds,
        'requires_photo_proof': proof,
        'due_at': _dueDate.toUtc().toIso8601String(),
        if (checklist.isNotEmpty)
          'checklist_template': [
            for (var i = 0; i < checklist.length; i++)
              {'key': 'item_$i', 'label': checklist[i]},
          ],
        if (mode == 1 && _dbDivisions.isNotEmpty && div < _dbDivisions.length)
          'division_id': _dbDivisions[div]['id'],
      };

      await Api.createHrTask(body);
      if (!mounted) return;
      toast(context, 'Tugas berhasil dibuat untuk ${targetIds.length} karyawan.', aboveNav: true);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, e is ApiError ? e.message : 'Gagal membuat tugas.', aboveNav: true);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final divNames = _dbDivisions.isNotEmpty
        ? [for (final d in _dbDivisions) d['name']?.toString() ?? '']
        : divisions;
    final empList = _dbEmployees;

    return Screen(
      header: const TopBar('Buat Tugas'),
      bottom: BottomActions([
        Btn('Batal', kind: BtnKind.light, onTap: () {
          Navigator.pop(context);
        }),
        Btn('Buat Tugas', icon: LucideIcons.send, busy: busy, onTap: busy ? null : create),
      ]),
      children: [
        gap8,
        Field(
          label: 'Judul tugas',
          hint: 'Contoh: Rekap stok barang gudang mingguan',
          controller: title,
          error: tried && title.text.trim().length < 5 ? 'Judul minimal 5 karakter' : null,
          onChanged: (_) => tried ? setState(() {}) : null,
        ),
        gap12,
        Field(
          label: 'Deskripsi',
          hint: 'Jelaskan instruksi dan hasil kerja yang diharapkan...',
          controller: desc,
          maxLines: 4,
          maxLength: 500,
        ),
        const Overline('TUGASKAN KE'),
        Segmented(const ['Individu', 'Divisi', 'Beberapa'], mode, (i) => setState(() {
              mode = i;
              if (i == 0 && pickedEmpIds.length > 1) {
                final first = pickedEmpIds.first;
                pickedEmpIds
                  ..clear()
                  ..add(first);
              }
            })),
        gap12,
        if (mode == 1) ...[
          ChipWrap(divNames, (i) => i == div, (i) => setState(() => div = i)),
          gap8,
          Text('${targetEmployeeIds.length} karyawan di ${divNames.isNotEmpty && div < divNames.length ? divNames[div] : "Divisi"}', style: T.small),
        ] else
          ChipWrap(
            [for (final e in empList) (e['full_name']?.toString() ?? 'Karyawan').split(' ').first],
            (i) {
              final id = empList[i]['id'] as int? ?? 0;
              return pickedEmpIds.contains(id);
            },
            (i) => setState(() {
              final id = empList[i]['id'] as int? ?? 0;
              if (mode == 0) {
                pickedEmpIds
                  ..clear()
                  ..add(id);
              } else {
                pickedEmpIds.contains(id) ? pickedEmpIds.remove(id) : pickedEmpIds.add(id);
              }
            }),
          ),
        if (tried && targetEmployeeIds.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Pilih minimal satu penerima tugas', style: T.small.copyWith(color: C.dangerText)),
          ),
        const Overline('PRIORITAS DAN TENGGAT'),
        ChipWrap(const ['Rendah', 'Sedang', 'Tinggi'], (i) => i == prio, (i) => setState(() => prio = i)),
        gap12,
        PickerBox(
          small: 'Tenggat Waktu',
          value: deadline,
          icon: LucideIcons.calendar,
          onTap: () async {
            final pickedDate = await showDatePicker(
              context: context,
              initialDate: _dueDate,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (pickedDate != null && mounted) {
              final pickedTime = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(_dueDate),
              );
              if (pickedTime != null && mounted) {
                setState(() {
                  _dueDate = DateTime(
                    pickedDate.year,
                    pickedDate.month,
                    pickedDate.day,
                    pickedTime.hour,
                    pickedTime.minute,
                  );
                });
              }
            }
          },
        ),
        const Overline('CHECKLIST'),
        for (final (i, c) in checklist.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              const CheckBox2(false),
              gap12,
              Expanded(child: Text(c, style: T.body)),
              IconButton(tooltip: 'Hapus', onPressed: () => setState(() => checklist.removeAt(i)), icon: const Icon(LucideIcons.x, size: 18, color: C.text3)),
            ]),
          ),
        Row(children: [
          Expanded(child: Field(hint: 'Tambah item checklist', controller: item)),
          gap8,
          CircleBtn(LucideIcons.plus, bg: C.sageSoft, fg: C.primary, tooltip: 'Tambah item', onTap: () {
            if (item.text.trim().isEmpty) return;
            setState(() => checklist.add(item.text.trim()));
            item.clear();
          }),
        ]),
        gap12,
        ToggleTile('Wajib bukti foto', proof, (v) => setState(() => proof = v), subtitle: 'Karyawan wajib mengunggah foto bukti penyelesaian tugas', dl: true),
      ],
    );
  }
}

// ---------------------------------------------------------------- C08 review tugas

class TaskReview extends StatefulWidget {
  const TaskReview(this.t, {super.key});
  final TaskItem t;
  @override
  State<TaskReview> createState() => _TaskReviewState();
}

class _TaskReviewState extends State<TaskReview> {
  final comment = TextEditingController();
  Map<String, dynamic>? _taskDetail;
  bool _loading = false;
  late TaskItem _task;

  @override
  void initState() {
    super.initState();
    _task = widget.t;
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    if (_task.id == null || !Api.isAuthenticated) return;
    setState(() => _loading = true);
    try {
      final res = await Api.getHrTaskDetail(_task.id!);
      final detail = res['task'];
      if (detail is Map<String, dynamic> && mounted) {
        setState(() {
          _taskDetail = detail;
          _task.updateFromDetail(detail);
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  TaskItem get t => _task;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  int? get _pendingSubmissionId {
    if (_taskDetail != null && _taskDetail!['submissions'] is List) {
      final subs = _taskDetail!['submissions'] as List;
      for (final s in subs) {
        if (s is Map && s['review_status'] == 'pending') {
          return s['id'] as int?;
        }
      }
      if (subs.isNotEmpty && subs.first is Map) {
        return subs.first['id'] as int?;
      }
    }
    return null;
  }

  void revise() {
    final c = TextEditingController();
    String? err;
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHead('Minta revisi', subtitle: 'Catatan ini dikirim ke penerima tugas'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(children: [
                ChipWrap(const ['Foto buram', 'Data belum lengkap', 'Format salah'], (_) => false, (i) {
                  c.text = const ['Foto bukti masih buram, mohon diulang dari jarak dekat.', 'Data laporan belum lengkap, mohon dilengkapi.', 'Format belum sesuai template standar.'][i];
                  set(() => err = null);
                }),
                gap12,
                Field(hint: 'Jelaskan bagian yang perlu diperbaiki', controller: c, maxLines: 3, error: err),
                gap16,
                Btn('Kirim Permintaan Revisi', icon: LucideIcons.rotateCcw, onTap: () async {
                  if (c.text.trim().length < 5) return set(() => err = 'Catatan wajib diisi, minimal 5 karakter');
                  final subId = _pendingSubmissionId;
                  if (subId != null && Api.isAuthenticated) {
                    try {
                      await Api.reviewTaskSubmission(subId, decision: 'revision_requested', note: c.text.trim());
                    } catch (_) {}
                  }
                  t
                    ..status = TaskStatus.revisi
                    ..revisionNote = c.text.trim();
                  app.touch();
                  Navigator.pop(ctx);
                  _fetchDetail();
                  toast(context, 'Permintaan revisi dikirim.');
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  void approve() {
    var stars = 4;
    final noteController = TextEditingController();
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHead('Setujui tugas', subtitle: 'Beri nilai kualitas hasil kerja'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      tooltip: '$i bintang',
                      iconSize: 36,
                      onPressed: () => set(() => stars = i),
                      icon: Icon(LucideIcons.star, color: i <= stars ? C.warning : C.border, fill: i <= stars ? 1 : 0),
                    ),
                ]),
                Text('$stars dari 5 · ${const ['Kurang', 'Cukup', 'Sedang', 'Baik', 'Sangat baik'][stars - 1]}', style: T.title),
                gap12,
                Field(hint: 'Komentar (opsional)', controller: noteController, maxLines: 2),
                gap16,
                Btn('Setujui Tugas', icon: LucideIcons.check, onTap: () async {
                  final subId = _pendingSubmissionId;
                  if (subId != null && Api.isAuthenticated) {
                    try {
                      await Api.reviewTaskSubmission(
                        subId,
                        decision: 'approved',
                        rating: stars,
                        note: noteController.text.trim().isNotEmpty ? noteController.text.trim() : null,
                      );
                    } catch (_) {}
                  }
                  t
                    ..status = TaskStatus.selesai
                    ..progress = 1
                    ..reviewRating = stars;
                  app.touch();
                  Navigator.pop(ctx);
                  _fetchDetail();
                  toast(context, 'Tugas disetujui.');
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<(String, String, Tone?)> _buildDynamicSteps() {
    final steps = <(String, String, Tone?)>[];

    // 1. Dibuat
    final createdTime = t.createdAt != null
        ? '${tglPendek(t.createdAt!)}, ${hm(t.createdAt!)} WIB'
        : t.created;
    steps.add(('Tugas dibuat oleh ${t.from}', createdTime, null));

    // 2. Penugasan
    final assigns = _taskDetail?['assignments'] as List? ?? [];
    if (assigns.isNotEmpty) {
      for (final a in assigns) {
        if (a is Map<String, dynamic>) {
          final name = a['employee_name'] as String? ?? 'Karyawan';
          final aDt = a['assigned_at'] != null ? DateTime.tryParse(a['assigned_at'].toString())?.toLocal() : null;
          final aTime = aDt != null ? '${tglPendek(aDt)}, ${hm(aDt)} WIB' : t.created;
          steps.add(('Ditugaskan ke $name', aTime, Tone.info));

          if (a['started_at'] != null) {
            final sDt = DateTime.tryParse(a['started_at'].toString())?.toLocal();
            final sTime = sDt != null ? '${tglPendek(sDt)}, ${hm(sDt)} WIB' : 'Sedang dikerjakan';
            steps.add(('$name mulai mengerjakan', sTime, Tone.info));
          }
        }
      }
    } else {
      for (final name in t.assignees) {
        steps.add(('Ditugaskan ke $name', t.created, Tone.info));
      }
    }

    // 3. Submissions
    final subs = _taskDetail?['submissions'] as List? ?? [];
    if (subs.isNotEmpty) {
      for (final s in subs) {
        if (s is Map<String, dynamic>) {
          final subDt = s['submitted_at'] != null ? DateTime.tryParse(s['submitted_at'].toString())?.toLocal() : null;
          final subTime = subDt != null ? '${tglPendek(subDt)}, ${hm(subDt)} WIB' : 'Hari ini';
          final note = s['note'] != null && s['note'].toString().isNotEmpty ? ' · "${s['note']}"' : '';
          steps.add(('Bukti tugas dikirimkan$note', subTime, Tone.success));

          if (s['reviewed_at'] != null) {
            final revDt = DateTime.tryParse(s['reviewed_at'].toString())?.toLocal();
            final revTime = revDt != null ? '${tglPendek(revDt)}, ${hm(revDt)} WIB' : 'Hari ini';
            final status = s['review_status'] as String?;
            if (status == 'approved') {
              final rating = s['review_rating'] != null ? ' (Nilai ${s['review_rating']}/5)' : '';
              steps.add(('Tugas disetujui HR$rating', revTime, Tone.success));
            } else if (status == 'revision_requested') {
              final revNote = s['review_note'] != null && s['review_note'].toString().isNotEmpty ? ': "${s['review_note']}"' : '';
              steps.add(('HR meminta revisi$revNote', revTime, Tone.warning));
            }
          }
        }
      }
    } else {
      if (t.status == TaskStatus.review) steps.add(('Bukti tugas dikirim', 'Hari ini', Tone.success));
      if (t.status == TaskStatus.revisi) steps.add(('Revisi diminta', 'Hari ini', Tone.warning));
      if (t.status == TaskStatus.selesai) steps.add(('Disetujui HR', 'Hari ini', Tone.success));
    }

    // 4. Pembatalan
    if (_taskDetail?['cancelled_at'] != null) {
      final cDt = DateTime.tryParse(_taskDetail!['cancelled_at'].toString())?.toLocal();
      final cTime = cDt != null ? '${tglPendek(cDt)}, ${hm(cDt)} WIB' : 'Dibatalkan';
      steps.add(('Tugas dibatalkan oleh HR', cTime, Tone.danger));
    }

    return steps;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final reviewing = t.status == TaskStatus.review;
          return Screen(
            header: const TopBar('Review Tugas'),
            bottom: reviewing
                ? BottomActions([
                    Btn('Minta Revisi', kind: BtnKind.light, icon: LucideIcons.rotateCcw, onTap: revise),
                    Btn('Setujui', icon: LucideIcons.check, onTap: approve),
                  ])
                : null,
            children: [
              if (_loading && _taskDetail == null) const LinearProgressIndicator(minHeight: 2),
              gap8,
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    Pill(t.status.label, icon: t.status.icon, tone: t.status.tone),
                    Pill(t.prio.label, icon: LucideIcons.flag, tone: t.prio.tone),
                    if (t.overdue) const Pill('Lewat tenggat', icon: LucideIcons.clock, tone: Tone.danger),
                  ]),
                  gap12,
                  Text(t.title, style: T.h3),
                  if (t.desc.isNotEmpty) ...[gap4, Text(t.desc, style: T.body.copyWith(color: C.text2))],
                  gap16,
                  const Divider(height: 1, color: C.border),
                  gap12,
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final (i, (icon, l, v)) in [
                      (LucideIcons.calendar, 'Tenggat', t.deadline),
                      (LucideIcons.building2, 'Divisi', t.division),
                      (LucideIcons.user, 'Dari', t.from.split(' ').first),
                    ].indexed) ...[
                      if (i > 0) gap8,
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Icon(icon, size: 13, color: C.text3), gap4, Text(l, style: T.small)]),
                          gap4,
                          Text(v, style: T.bodyM.copyWith(color: i == 0 && t.overdue ? C.dangerText : null), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ],
                  ]),
                ]),
              ),
              Overline('PENERIMA · ${t.status == TaskStatus.review || t.status == TaskStatus.selesai ? t.assignees.length : 0} DARI ${t.assignees.length} MENGIRIM BUKTI'),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Divided([
                  for (final n in t.assignees)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Avatar(
                          n.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(),
                          size: 36,
                        ),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(n, style: T.title),
                            gap4,
                            Bar(t.status == TaskStatus.review || t.status == TaskStatus.selesai ? 1.0 : t.progress.clamp(0.0, 1.0), height: 4),
                          ]),
                        ),
                        gap12,
                        t.status == TaskStatus.selesai
                            ? const Pill('Selesai', icon: LucideIcons.check)
                            : t.status == TaskStatus.review
                                ? const Pill('Dikirim', icon: LucideIcons.check)
                                : const Pill('Dalam proses', tone: Tone.info),
                      ]),
                    ),
                ]),
              ),
              if (t.status == TaskStatus.review || t.status == TaskStatus.selesai) ...[
                const Overline('BUKTI PEKERJAAN'),
                AppCard(
                  child: Row(children: [
                    const IconTile(LucideIcons.fileCheck, tone: Tone.success),
                    gap12,
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Bukti tugas telah dikirim', style: T.title),
                        Text(
                          t.desc.isNotEmpty ? t.desc : 'Karyawan telah menyerahkan progres untuk ditinjau HR.',
                          style: T.caption,
                        ),
                      ]),
                    ),
                  ]),
                ),
              ],
              if (t.checklist.isNotEmpty) ...[
                Overline('CHECKLIST · ${t.checklist.where((c) => c.done).length} DARI ${t.checklist.length}'),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(children: [
                    for (final c in t.checklist)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [CheckBox2(c.done), gap12, Expanded(child: Text(c.label, style: T.body))]),
                      ),
                  ]),
                ),
              ],
              const Overline('AKTIVITAS'),
              AppCard(
                child: Steps(_buildDynamicSteps()),
              ),
              Overline('KOMENTAR · ${t.comments.length}'),
              if (t.comments.isNotEmpty) ...[
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Divided([
                    for (final c in t.comments)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Avatar(
                            c.who.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join(),
                            size: 32,
                          ),
                          gap12,
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [Expanded(child: Text(c.who, style: T.bodyM)), Text(c.time, style: T.small)]),
                              gap4,
                              Text(c.text, style: T.body),
                            ]),
                          ),
                        ]),
                      ),
                  ]),
                ),
                gap12,
              ],
              Row(children: [
                Expanded(child: Field(hint: 'Tulis komentar', controller: comment)),
                gap8,
                CircleBtn(LucideIcons.send, bg: C.primary, fg: Colors.white, tooltip: 'Kirim', onTap: () async {
                  final text = comment.text.trim();
                  if (text.isEmpty) return;
                  if (t.id != null && Api.isAuthenticated) {
                    try {
                      await Api.addTaskComment(t.id!, text);
                    } catch (_) {}
                  }
                  t.comments.add(Comment('HR Admin', text, 'Hari ini ${hm(DateTime.now())}'));
                  comment.clear();
                  app.touch();
                  _fetchDetail();
                }),
              ]),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------- C09 persetujuan

/// Step order map keyed by request ID for live API decisions.
final _approvalStepOrder = <int, int>{};

/// Applies an HR decision via backend API when authenticated.
Future<bool> decide(BuildContext context, LeaveReq r, bool ok, {String? reason, bool aboveNav = false, VoidCallback? onDone}) async {
  if (Api.isAuthenticated && r.id != null) {
    final step = _approvalStepOrder[r.id!] ?? 2;
    final decision = ok ? 'approved' : 'rejected';
    try {
      try {
        await Api.decideApproval(
          r.id!,
          step,
          decision,
          note: reason,
        );
      } on ApiError catch (e) {
        // If HR tries to decide step 2 while step 1 (supervisor) is still pending,
        // decide step 1 first as HR (authorized in backend) and then step 2 if approved.
        if (step == 2 && (e.statusCode == 409 || e.message.toLowerCase().contains('tahap 1'))) {
          await Api.decideApproval(r.id!, 1, decision, note: reason);
          if (ok) {
            await Api.decideApproval(r.id!, 2, 'approved', note: reason);
          }
        } else {
          rethrow;
        }
      }
      r
        ..status = ok ? LeaveStatus.disetujui : LeaveStatus.ditolak
        ..note = ok ? 'Disetujui HR' : 'Ditolak HR: $reason';
      app.touch();
      onDone?.call();
      if (context.mounted) {
        toast(context, '${r.type.label} ${r.who.name} ${ok ? 'disetujui' : 'ditolak'}', aboveNav: aboveNav);
      }
      return true;
    } catch (e) {
      if (context.mounted) {
        toast(context, e is ApiError ? e.message : 'Gagal memproses keputusan.', aboveNav: aboveNav);
      }
      return false;
    }
  }
  r
    ..status = ok ? LeaveStatus.disetujui : LeaveStatus.ditolak
    ..note = ok ? 'Disetujui HR, $_today' : 'Ditolak HR: $reason';
  app.touch();
  onDone?.call();
  toast(context, '${r.type.label} ${r.who.name} ${ok ? 'disetujui' : 'ditolak'}', aboveNav: aboveNav);
  return true;
}

/// Reject sheet; returns the reason, or null when cancelled.
Future<String?> rejectReason(BuildContext context, LeaveReq r) {
  final c = TextEditingController();
  String? err;
  final first = r.who.name.split(' ').first;
  return showSheet<String>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SheetHead('Tolak pengajuan $first?', subtitle: '${r.type.label} · ${r.range}'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ChipWrap(const ['Bentrok jadwal tim', 'Periode sibuk', 'Kuota tidak cukup', 'Lainnya'], (_) => false, (i) {
                c.text = const [
                  'Bentrok jadwal tim, sudah ada 2 orang cuti di tanggal yang sama.',
                  'Periode sibuk akhir bulan, mohon ajukan tanggal lain.',
                  'Kuota tidak cukup untuk jumlah hari yang diajukan.',
                  '',
                ][i];
                set(() => err = null);
              }),
              gap12,
              Field(hint: 'Tulis alasan penolakan', controller: c, maxLines: 3, error: err, helper: err == null ? '$first akan melihat alasan ini' : null),
              gap16,
              Btn('Tolak Pengajuan', kind: BtnKind.danger, icon: LucideIcons.x, onTap: () {
                if (c.text.trim().length < 20) return set(() => err = 'Alasan wajib diisi, minimal 20 karakter. $first akan melihatnya.');
                Navigator.pop(ctx, c.text.trim());
              }),
            ]),
          ),
        ]),
      ),
    ),
  );
}

Future<void> approveOne(BuildContext context, LeaveReq r, {bool aboveNav = false, VoidCallback? onDone}) async =>
    decide(context, r, true, aboveNav: aboveNav, onDone: onDone);

Future<bool> rejectOne(BuildContext context, LeaveReq r, {bool aboveNav = false, VoidCallback? onDone}) async {
  final why = await rejectReason(context, r);
  if (why == null || !context.mounted) return false;
  return decide(context, r, false, reason: why, aboveNav: aboveNav, onDone: onDone);
}

class ApprovalCard extends StatelessWidget {
  const ApprovalCard(this.r, {super.key, this.selecting = false, this.selected = false, this.onSelect, this.aboveNav = false});
  final LeaveReq r;
  final bool selecting, selected, aboveNav;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final waiting = r.status == LeaveStatus.menunggu;
    return AppCard(
      border: selected ? C.primary : null,
      onTap: selecting ? onSelect : () => push(context, ApprovalDetail(r), root: true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (selecting) ...[CheckBox2(selected), gap12],
          Avatar(r.who.initials, size: 40),
          gap12,
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.who.name, style: T.title), Text('${r.who.role} · ${r.who.division}', style: T.small)])),
          Pill(waiting ? r.type.label : r.status.label, icon: waiting ? r.type.icon : r.status.icon, tone: waiting ? r.type.tone : r.status.tone),
        ]),
        gap12,
        Row(children: [const Icon(LucideIcons.calendar, size: 14, color: C.text3), gap8, Expanded(child: Text(r.range, style: T.bodyM))]),
        if (r.reason.isNotEmpty) ...[gap4, Text(r.reason, style: T.caption, maxLines: 2, overflow: TextOverflow.ellipsis)],
        if (r.extra != null && waiting) ...[gap4, Text(r.extra!, style: T.small)],
        if (r.conflict != null && waiting) ...[
          gap8,
          Row(children: [const Icon(LucideIcons.triangleAlert, size: 14, color: C.warningText), gap8, Expanded(child: Text(r.conflict!, style: T.small.copyWith(color: C.warningText, fontWeight: FontWeight.w600)))]),
        ],
        if (!waiting && r.note.isNotEmpty) ...[gap8, Text(r.note, style: T.small.copyWith(color: r.status.tone.fg))],
        if (waiting && !selecting) ...[
          gap12,
          Row(children: [
            Expanded(child: Btn('Tolak', kind: BtnKind.danger, height: 44, onTap: () => rejectOne(context, r, aboveNav: aboveNav))),
            gap12,
            Expanded(child: Btn('Setujui', height: 44, onTap: () => approveOne(context, r, aboveNav: aboveNav))),
          ]),
        ],
      ]),
    );
  }
}

class Approvals extends StatefulWidget {
  const Approvals({super.key});
  @override
  State<Approvals> createState() => _ApprovalsState();
}

class _ApprovalsState extends State<Approvals> {
  int tab = 0, sort = 0;
  bool selecting = false;
  bool _loading = false;
  List<LeaveReq> _dbApprovals = [];
  final picked = <LeaveReq>{};

  @override
  void initState() {
    super.initState();
    _fetchApprovals();
  }

  Future<void> _fetchApprovals() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    try {
      final raw = await Api.getPendingApprovals(status: 'all');
      final parsed = <LeaveReq>[];
      final seenReqIds = <int>{};
      for (final row in raw) {
        final reqMap = row['request'];
        if (reqMap is! Map<String, dynamic>) continue;
        final item = AdministrativeRequestItem.fromJson(reqMap);
        if (seenReqIds.contains(item.id)) continue;
        seenReqIds.add(item.id);
        final stepOrder = (row['step_order'] as num?)?.toInt() ?? 2;
        _approvalStepOrder[item.id] = stepOrder;

        final leaveReq = item.toLeaveReq();
        final approvalStatus = row['approval_status']?.toString();
        if (approvalStatus == 'approved') {
          leaveReq.status = LeaveStatus.disetujui;
        } else if (approvalStatus == 'rejected') {
          leaveReq.status = LeaveStatus.ditolak;
        } else {
          leaveReq.status = LeaveStatus.menunggu;
        }
        final decisionNote = row['decision_note']?.toString();
        if (decisionNote != null && decisionNote.isNotEmpty) {
          leaveReq.note = decisionNote;
        }
        parsed.add(leaveReq);
      }
      if (mounted) {
        setState(() {
          _dbApprovals = parsed;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> bulk(bool ok) async {
    final n = picked.length;
    if (ok) {
      if (!await confirm(context, title: 'Setujui $n pengajuan?', message: 'Semua karyawan terpilih akan mendapat notifikasi.', action: 'Setujui $n', icon: LucideIcons.circleCheck) || !mounted) return;
      for (final r in picked) {
        await decide(context, r, true, aboveNav: true);
      }
    } else {
      final why = await rejectReason(context, picked.first);
      if (why == null || !mounted) return;
      for (final r in picked) {
        await decide(context, r, false, reason: why, aboveNav: true);
      }
    }
    setState(() {
      picked.clear();
      selecting = false;
    });
    await _fetchApprovals();
    if (mounted) toast(context, '$n pengajuan ${ok ? 'disetujui' : 'ditolak'}', aboveNav: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final source = Api.isAuthenticated ? _dbApprovals : app.approvals;
          final waiting = source.where((r) => r.status == LeaveStatus.menunggu).length;
          var list = source.where((r) => r.status == LeaveStatus.values[tab]).toList();
          if (sort == 1) list = list.reversed.toList();
          return Screen(
              inShell: true,
              bottom: selecting
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: navClearance - 16),
                      child: BottomActions([
                        Btn('Tolak ${picked.length}', kind: BtnKind.danger, onTap: picked.isEmpty ? null : () => bulk(false)),
                        Btn('Setujui ${picked.length}', onTap: picked.isEmpty ? null : () => bulk(true)),
                      ]),
                    )
                  : null,
              header: PageHeader('Persetujuan', subtitle: 'Izin, cuti dan dinas luar', actions: [
                if (Api.isAuthenticated)
                  CircleBtn(LucideIcons.refreshCw, bg: C.sageSoft, tooltip: 'Muat ulang', onTap: _fetchApprovals),
                if (tab == 0 && list.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() {
                      selecting = !selecting;
                      picked.clear();
                    }),
                    child: Text(selecting ? 'Batal' : 'Pilih beberapa', style: T.button.copyWith(color: C.primary)),
                  ),
              ]),
              children: [
                Segmented(['Menunggu $waiting', 'Disetujui', 'Ditolak'], tab, (i) => setState(() {
                      tab = i;
                      selecting = false;
                      picked.clear();
                    })),
                gap12,
                Row(children: [
                  Expanded(child: Text(_loading ? 'Memuat...' : '${list.length} pengajuan', style: T.caption)),
                  SizedBox(
                    width: 170,
                    child: PickerBox(
                      value: const ['Terlama dulu', 'Terbaru dulu'][sort],
                      icon: LucideIcons.arrowUpDown,
                      onTap: () => setState(() => sort = 1 - sort),
                    ),
                  ),
                ]),
                if (tab == 0 && list.isNotEmpty && !selecting) ...[
                  gap8,
                  Row(children: [
                    const Icon(LucideIcons.moveHorizontal, size: 14, color: C.text3),
                    gap8,
                    Text('Geser kanan untuk setujui, kiri untuk tolak', style: T.small),
                  ]),
                ],
                gap12,
                if (_loading && list.isEmpty)
                  const SkelList(n: 3, h: 120)
                else if (list.isEmpty)
                  EmptyState(
                    icon: tab == 0 ? LucideIcons.inbox : LucideIcons.fileText,
                    title: tab == 0 ? 'Semua sudah diproses' : 'Belum ada pengajuan',
                    message: tab == 0 ? 'Tidak ada pengajuan yang menunggu persetujuanmu.' : 'Pengajuan yang ${tab == 1 ? 'disetujui' : 'ditolak'} muncul di sini.',
                  ),
                for (final r in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: tab == 0 && !selecting
                        ? Dismissible(
                            key: ObjectKey(r),
                            background: _swipeBg(true),
                            secondaryBackground: _swipeBg(false),
                            confirmDismiss: (d) async {
                              if (d == DismissDirection.startToEnd) {
                                return decide(context, r, true, aboveNav: true, onDone: _fetchApprovals);
                              }
                              return rejectOne(context, r, aboveNav: true, onDone: _fetchApprovals);
                            },
                            child: ApprovalCard(r, aboveNav: true),
                          )
                        : ApprovalCard(
                            r,
                            aboveNav: true,
                            selecting: selecting,
                            selected: picked.contains(r),
                            onSelect: () => setState(() => picked.contains(r) ? picked.remove(r) : picked.add(r)),
                          ),
                  ),
              ],
          );
        },
      );

  Widget _swipeBg(bool ok) => Container(
        alignment: ok ? Alignment.centerLeft : Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(color: ok ? C.accent : C.danger, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? LucideIcons.check : LucideIcons.x, color: Colors.white),
          gap8,
          Text(ok ? 'Setujui' : 'Tolak', style: T.button.copyWith(color: Colors.white)),
        ]),
      );
}

class ApprovalDetail extends StatelessWidget {
  const ApprovalDetail(this.r, {super.key});
  final LeaveReq r;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => Screen(
          header: const TopBar('Detail Pengajuan'),
          bottom: r.status == LeaveStatus.menunggu
              ? BottomActions([
                  Btn('Tolak', kind: BtnKind.danger, icon: LucideIcons.x, onTap: () async {
                    final nav = Navigator.of(context);
                    if (await rejectOne(context, r)) nav.pop();
                  }),
                  Btn('Setujui', icon: LucideIcons.check, onTap: () {
                    decide(context, r, true);
                    Navigator.pop(context);
                  }),
                ])
              : null,
          children: [
            gap8,
            AppCard(
              child: Row(children: [
                Avatar(r.who.initials, size: 48),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.who.name, style: T.h3), Text('${r.who.id} · ${r.who.role}', style: T.caption)])),
                Pill(r.status.label, icon: r.status.icon, tone: r.status.tone),
              ]),
            ),
            if (r.conflict != null && r.status == LeaveStatus.menunggu) ...[gap12, Banner2('Jadwal bentrok', body: r.conflict, icon: LucideIcons.triangleAlert)],
            if (r.status != LeaveStatus.menunggu && r.note.isNotEmpty) ...[gap12, Banner2(r.status.label, body: r.note, tone: r.status.tone, icon: r.status.icon)],
            gap12,
            AppCard(
              child: Column(children: [
                InfoRow('Jenis', r.type.label, icon: r.type.icon),
                InfoRow('Tanggal', r.range, icon: LucideIcons.calendar),
                if (r.extra != null) InfoRow('Keterangan', r.extra!, icon: LucideIcons.info),
              ]),
            ),
            if (r.file != null) ...[
              gap12,
              AppCard(
                onTap: () => showDialog(
                context: context,
                builder: (dctx) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  title: const Text('Lampiran Pengajuan'),
                  content: Text('Berkas "${r.file}" tersimpan di server pada pengajuan ${r.who.name}.', style: T.body),
                  actions: [Btn('Tutup', expand: false, onTap: () => Navigator.pop(dctx))],
                ),
              ),
                child: Row(children: [
                  const IconTile(LucideIcons.paperclip),
                  gap12,
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.file!, style: T.title), Text('Lampiran · ketuk untuk buka', style: T.small)])),
                  const Icon(LucideIcons.chevronRight, size: 18, color: C.text3),
                ]),
              ),
            ],
            const Overline('SISA CUTI'),
            _quota(),
            const Overline('ALUR PERSETUJUAN'),
            AppCard(
              child: Steps(r.steps.isNotEmpty
                  ? r.steps
                  : [
                      ('Diajukan ${r.who.name}', 'Diterima sistem', Tone.success),
                      ('Atasan · ${bossOf(r.who)}', 'Menunggu / Diproses', Tone.info),
                      (
                        'HR Admin',
                        switch (r.status) { LeaveStatus.menunggu => 'Menunggu keputusanmu', LeaveStatus.disetujui => 'Disetujui', _ => 'Ditolak' },
                        switch (r.status) { LeaveStatus.menunggu => Tone.warning, LeaveStatus.disetujui => Tone.success, _ => Tone.danger },
                      ),
                    ]),
            ),
            const Overline('SURAT PENGAJUAN'),
            Letter(r),
          ],
        ),
      );

  Widget _quota() {
    final m = RegExp(r'Sisa cuti (\d+) dari (\d+) hari, setelah ini (\d+)').firstMatch(r.extra ?? '');
    final left = int.tryParse(m?.group(1) ?? '') ?? 12 - r.who.name.length % 5;
    final total = int.tryParse(m?.group(2) ?? '') ?? 12;
    final after = int.tryParse(m?.group(3) ?? '') ?? left;
    final cut = r.type == LeaveType.tahunan;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconTile(LucideIcons.plane, tone: Tone.success),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sisa cuti tahunan ${r.who.name.split(' ').first}', style: T.caption),
              Text.rich(TextSpan(children: [TextSpan(text: '$left', style: T.numL.copyWith(color: C.primary)), TextSpan(text: ' dari $total hari', style: T.bodyM)])),
            ]),
          ),
          if (cut) Pill('Jadi $after hari', icon: LucideIcons.arrowRight, tone: after <= 3 ? Tone.warning : Tone.sage),
        ]),
        gap12,
        Bar(left / total, color: C.accent, height: 8),
        gap8,
        Text(cut ? 'Pengajuan ini memotong ${left - after} hari kuota' : '${r.type.label} tidak memotong kuota cuti tahunan', style: T.small),
      ]),
    );
  }
}
