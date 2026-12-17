import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../api.dart';
import '../data.dart';
import '../deeplink.dart';
import '../models/hr_dashboard.dart';
import '../state.dart';
import '../theme.dart';
import '../visuals.dart';
import '../widgets.dart';
import 'auth.dart';
import 'hr_main.dart';
import 'hr_work.dart';
import 'tasks.dart';

String _dec(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

const _shifts = ['Pagi 08.00-17.00', 'Siang 13.00-22.00', 'Malam 21.00-06.00'];

/// Demo shift assignment derived from the employee ID (0 pagi, 1 siang, 2 malam).
int shiftOf(Person p) => (int.tryParse(p.id.substring(3)) ?? 0) % 3;

String bossOf(Person p) => 'Belum diatur';

/// Bottom-sheet list picker; returns the chosen index.
Future<int?> pickOne(BuildContext context, String title, List<String> items, int current) => showSheet<int>(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        SheetHead(title),
        for (final (i, l) in items.indexed)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(l, style: T.bodyM),
            trailing: RadioDot(i == current),
            onTap: () => Navigator.pop(ctx, i),
          ),
        gap16,
      ]),
    );

// ---------------------------------------------------------------- C05 karyawan

class Employees extends StatefulWidget {
  const Employees({super.key});
  @override
  State<Employees> createState() => _EmployeesState();
}

class _EmployeesState extends State<Employees> {
  String q = '';
  int div = 0, status = 0, shift = 0;
  List<Person> _dbEmployees = [];
  bool _loading = false;
  static const _status = ['Semua status', 'Hadir', 'Terlambat', 'Absen', 'Cuti', 'Menunggu'];
  static const _shift = ['Semua shift', 'Pagi', 'Siang', 'Malam'];

  int get active => [div, status, shift].where((v) => v > 0).length;

  @override
  void initState() {
    super.initState();
    _fetchEmployees();
  }

  Future<void> _fetchEmployees() async {
    if (!Api.isAuthenticated) return;
    setState(() => _loading = true);
    try {
      final rows = await Api.getHrEmployees(
        search: q.isNotEmpty ? q : null,
        divisionId: div > 0 ? div : null,
      );
      if (!mounted) return;
      setState(() {
        _dbEmployees = rows.map((m) {
          final faceOk = m['face_registered'] == true;
          final statusStr = m['status'] as String? ?? '';
          final att = switch (statusStr) {
            'hadir' => Att.hadir,
            'terlambat' => Att.terlambat,
            'cuti' => Att.cuti,
            'menunggu' => Att.menunggu,
            _ => Att.absen,
          };
          return Person(
            m['name'] as String? ?? 'Karyawan',
            m['role'] as String? ?? 'Staf',
            m['division'] as String? ?? 'Operasional',
            m['employee_number'] as String? ?? 'HM-0001',
            status: att,
            faceOk: faceOk,
            score: (m['score'] as num?)?.toInt(),
            dbId: m['id'] as int?,
            email: m['email'] as String?,
            invitationToken: m['invitation_token'] as String?,
            invitationUrl: m['invitation_url'] as String?,
          );
        }).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void filter() {
    var (d, s, h) = (div, status, shift);
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SheetHead('Filter karyawan'),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
              Text('Divisi', style: T.title),
              gap8,
              ChipWrap(const ['Semua divisi', ...divisions], (i) => i == d, (i) => set(() => d = i)),
              gap16,
              Text('Status hari ini', style: T.title),
              gap8,
              ChipWrap(_status, (i) => i == s, (i) => set(() => s = i)),
              gap16,
              Text('Shift', style: T.title),
              gap8,
              ChipWrap(_shift, (i) => i == h, (i) => set(() => h = i)),
              gap20,
              Row(children: [
                Expanded(child: Btn('Reset', kind: BtnKind.light, onTap: () => set(() => (d, s, h) = (0, 0, 0)))),
                gap12,
                Expanded(
                  child: Btn('Terapkan', onTap: () {
                    setState(() {
                      div = d;
                      status = s;
                      shift = h;
                    });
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final all = Api.isAuthenticated
              ? _dbEmployees
              : app.newEmployees;
          final list = all.where((p) {
            if (q.isNotEmpty && !'${p.name} ${p.id} ${p.role}'.toLowerCase().contains(q.toLowerCase())) return false;
            if (div > 0 && p.division != divisions[div - 1]) return false;
            if (status > 0 && p.status != Att.values[status - 1]) return false;
            if (shift > 0 && shiftOf(p) != shift - 1) return false;
            return true;
          }).toList();
          return Stack(children: [
            Screen(
              inShell: true,
              header: PageHeader('Karyawan', subtitle: 'HadirMetrik · ${all.length} karyawan', actions: [
                CircleBtn(LucideIcons.download, tooltip: 'Salin CSV karyawan', onTap: () {
                  final csv = StringBuffer('ID,Nama,Jabatan,Divisi,Status\n');
                  for (final e in list) {
                    csv.writeln('${e.id},"${e.name}","${e.role}","${e.division}",${e.status.label}');
                  }
                  Clipboard.setData(ClipboardData(text: csv.toString()));
                  toast(context, 'Data ${list.length} karyawan (CSV) disalin ke clipboard.', aboveNav: true, icon: LucideIcons.copy);
                }),
              ]),
              children: [
                Row(children: [
                  Expanded(child: Field(hint: 'Cari nama, ID atau jabatan', icon: LucideIcons.search, onChanged: (v) {
                    setState(() => q = v);
                    _fetchEmployees();
                  })),
                  gap8,
                  Badge(
                    isLabelVisible: active > 0,
                    label: Text('$active'),
                    backgroundColor: C.accent,
                    child: CircleBtn(LucideIcons.slidersHorizontal, size: 52, bg: active > 0 ? C.accentSubtle : Colors.white, tooltip: 'Filter', onTap: filter),
                  ),
                ]),
                if (active > 0) ...[
                  gap8,
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final (v, l, clear) in [
                      (div, div > 0 ? divisions[div - 1] : '', () => div = 0),
                      (status, _status[status], () => status = 0),
                      (shift, 'Shift ${_shift[shift]}', () => shift = 0),
                    ])
                      if (v > 0)
                        InkWell(
                          onTap: () {
                            setState(clear);
                            _fetchEmployees();
                          },
                          borderRadius: BorderRadius.circular(99),
                          child: Pill(l, icon: LucideIcons.x, tone: Tone.sage),
                        ),
                  ]),
                ],
                if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: LinearProgressIndicator(minHeight: 2, color: C.accent)),
                gap12,
                Text(
                  Api.isAuthenticated
                      ? '${all.length} karyawan terdaftar di database'
                      : '${list.length} karyawan',
                  style: T.caption,
                ),
                gap8,
                if (list.isEmpty)
                  EmptyState(
                    icon: LucideIcons.users,
                    title: all.isEmpty ? 'Belum ada data karyawan' : 'Karyawan tidak ditemukan',
                    message: all.isEmpty
                        ? 'Database masih bersih. Klik tombol + di pojok kanan bawah untuk menambahkan karyawan pertama.'
                        : 'Coba kata kunci atau filter lain.',
                  ),
                for (final p in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      radius: 20,
                      onTap: () async {
                        final deleted = await push<bool>(context, EmployeeDetail(p), root: true);
                        if (deleted == true && mounted) {
                          _fetchEmployees();
                        }
                      },
                      child: Row(children: [
                        Avatar(p.initials, size: 44, dot: p.status.dot),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.name, style: T.title),
                            Text('${p.id} · ${p.role} · ${p.division}', style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            gap4,
                            Row(children: [
                              Icon(p.faceOk ? LucideIcons.scanFace : LucideIcons.circleAlert, size: 13, color: p.faceOk ? C.accent : C.warningText),
                              gap4,
                              Text(p.faceOk ? 'Wajah terdaftar' : 'Wajah belum terdaftar', style: T.small.copyWith(color: p.faceOk ? C.text3 : C.warningText)),
                            ]),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Pill(p.status.label, icon: p.status.icon, tone: p.status.tone),
                          if (p.score != null) ...[gap4, Text('Skor ${p.score}', style: T.small)],
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
            Positioned(
              right: 20,
              bottom: navClearance - 8,
              child: FloatingActionButton.extended(
                heroTag: 'emp',
                backgroundColor: C.primary,
                foregroundColor: Colors.white,
                onPressed: () async {
                  await push(context, const AddEmployee(), root: true);
                  _fetchEmployees();
                },
                icon: const Icon(LucideIcons.userPlus, size: 20),
                label: Text('Tambah Karyawan', style: T.button.copyWith(color: Colors.white)),
              ),
            ),
          ]);
        },
      );
}

class AddEmployee extends StatefulWidget {
  const AddEmployee({super.key});
  @override
  State<AddEmployee> createState() => _AddEmployeeState();
}

class _AddEmployeeState extends State<AddEmployee> {
  final name = TextEditingController(), email = TextEditingController(), phone = TextEditingController(), role = TextEditingController();
  final base = TextEditingController(text: '5.200.000'), transport = TextEditingController(text: '575.000'), meal = TextEditingController(text: '690.000');
  int div = 0, shift = 0, loc = 0, boss = 0;
  DateTime start = DateTime.now();
  bool invite = true, tried = false, busy = false, loading = true;
  String? loadError;

  List<Map<String, dynamic>> _divisions = [], _shifts = [], _locations = [], _managers = [];

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final data = await Api.get('/hr/employees/create-options');
      if (!mounted) return;
      final divisions = _rows(data['divisions']);
      final shifts = _rows(data['shifts']);
      final locations = _rows(data['work_locations']);
      final managers = _rows(data['managers']);
      setState(() {
        _divisions = divisions;
        _shifts = shifts;
        _locations = locations;
        _managers = managers;
        div = 0;
        shift = 0;
        loc = 0;
        boss = 0;
        loading = false;
        if (divisions.isEmpty || shifts.isEmpty || locations.isEmpty) {
          loadError = 'Master data divisi, shift, atau lokasi belum lengkap. Hubungi admin.';
        }
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Tidak bisa memuat data master. Periksa koneksi ke server.';
      });
    }
  }

  List<Map<String, dynamic>> _rows(Object? value) => (value as List? ?? const [])
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();

  String _label(List<Map<String, dynamic>> rows, int index) => (rows[index]['name'] as String?) ?? '-';

  List<String> _options(List<Map<String, dynamic>> rows) => [for (final row in rows) (row['name'] as String?) ?? '-'];

  int _n(TextEditingController c) => int.tryParse(c.text.replaceAll('.', '')) ?? 0;

  @override
  void dispose() {
    for (final c in [name, email, phone, role, base, transport, meal]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get nameErr => tried && name.text.trim().length < 3 ? 'Nama lengkap wajib diisi' : null;
  String? get emailErr => tried && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(email.text.trim()) ? 'Format email belum benar' : null;
  String? get phoneErr => tried && phone.text.replaceAll(RegExp(r'\D'), '').length < 10 ? 'Nomor WhatsApp minimal 10 digit' : null;
  String? get roleErr => tried && role.text.trim().isEmpty ? 'Jabatan wajib diisi' : null;

  Future<void> save() async {
    setState(() => tried = true);
    if ([nameErr, emailErr, phoneErr, roleErr].any((e) => e != null)) return;
    if (loading || loadError != null || _divisions.isEmpty || _shifts.isEmpty || _locations.isEmpty) {
      toast(context, loadError ?? 'Data master belum siap.', icon: LucideIcons.triangleAlert);
      return;
    }
    setState(() => busy = true);
    final n = name.text.trim();
    try {
      final data = await Api.createEmployee({
        'full_name': n,
        'email': email.text.trim(),
        'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
        'division_id': _divisions[div]['id'],
        'job_title': role.text.trim(),
        'manager_id': _managers.isEmpty ? null : _managers[boss]['id'],
        'employment_start': start.toIso8601String().split('T').first,
        'employment_status': 'probation',
        'shift_id': _shifts[shift]['id'],
        'work_location_id': _locations[loc]['id'],
        'compensation': {
          'base_salary': _n(base),
          'transport_allowance': _n(transport),
          'meal_allowance': _n(meal),
        },
        'send_invitation': invite,
        'invitation_channels': ['email'],
        'invitation_expires_in_days': 3,
      });
      if (!mounted) return;

      final employee = Map<String, dynamic>.from(data['employee'] as Map? ?? const {});
      final employeeNumber = (employee['employee_number'] as String?) ?? '-';
      final invitation = data['invitation'] is Map ? Map<String, dynamic>.from(data['invitation'] as Map) : null;
      final invitationToken = invitation?['token'] as String?;
      final invitationUrl = invitation?['url'] as String?;
      final password = (data['initial_password'] as String?) ?? '-';

      if (!Api.isAuthenticated) {
        app.newEmployees.insert(0, Person(n, role.text.trim(), _label(_divisions, div), employeeNumber, status: Att.menunggu, faceOk: false, location: _label(_locations, loc)));
        app.touch();
      }
      setState(() => busy = false);

      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: IconTile(invitation != null ? LucideIcons.send : LucideIcons.userCheck, tone: Tone.success, size: 52, round: true)),
              gap12,
              Text(invitation != null ? 'Undangan dibuat' : 'Karyawan ditambahkan', style: T.h2, textAlign: TextAlign.center),
              gap4,
              Text(
                invitation != null
                    ? 'Email undangan dikirim ke ${email.text.trim()}. Karyawan membuat kata sandinya sendiri dari link tersebut.'
                    : '$n tersimpan tanpa undangan registrasi.',
                style: T.small,
                textAlign: TextAlign.center,
              ),
              gap12,
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppCard(
                        color: C.sageSoft,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        child: Divided([
                          for (final (l, v) in [
                            ('Nama', n),
                            ('ID karyawan', employeeNumber),
                            ('Email', email.text.trim()),
                            ('Divisi · jabatan', '${_label(_divisions, div)} · ${role.text.trim()}'),
                            if (_managers.isNotEmpty) ('Atasan', _label(_managers, boss)),
                            ('Shift', _label(_shifts, shift)),
                            ('Lokasi', _label(_locations, loc)),
                            ('Mulai', tanggal(start)),
                            ('Total gaji', rp(_n(base) + _n(transport) + _n(meal))),
                          ])
                            InfoRow(l, v),
                          if (invitation == null) _PasswordRow(password),
                        ]),
                      ),
                      if (invitation != null && invitationToken != null) ...[
                        gap12,
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(LucideIcons.sparkles, size: 16, color: Color(0xFF15803D)),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Akses Cepat Presentasi / Demo',
                                    style: T.caption.copyWith(
                                      color: const Color(0xFF15803D),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Kamu bisa langsung mendemokan aktivasi akun & rekam wajah tanpa harus mengecek inbox email:',
                                style: T.caption.copyWith(color: const Color(0xFF166534)),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: invitationUrl ?? invitationToken));
                                        toast(ctx, 'Link undangan disalin!', icon: LucideIcons.copy);
                                      },
                                      icon: const Icon(LucideIcons.copy, size: 14),
                                      label: const Text('Salin Link', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                        foregroundColor: const Color(0xFF15803D),
                                        side: const BorderSide(color: Color(0xFF86EFAC)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        Navigator.pop(context);
                                        DeepLink.remember(invitationToken);
                                        Navigator.of(context).push(fadeRoute(const InvitationSetPassword()));
                                      },
                                      icon: const Icon(LucideIcons.externalLink, size: 14),
                                      label: const Text('Aktivasi Sekarang', style: TextStyle(fontSize: 12)),
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                        backgroundColor: const Color(0xFF16A34A),
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (invitation == null) ...[
                gap8,
                Text('Tampilkan kata sandi ini sekali saja, lalu sampaikan ke karyawan lewat kanal terpisah.', style: T.caption, textAlign: TextAlign.center),
              ],
              gap16,
              Btn('Selesai', onTap: () => Navigator.pop(ctx)),
            ]),
          ),
        ),
      );
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (!mounted) return;
      toast(context, _errorText(e), icon: LucideIcons.triangleAlert);
    } catch (_) {
      if (!mounted) return;
      toast(context, 'Tidak bisa terhubung ke server', icon: LucideIcons.triangleAlert);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _errorText(ApiError error) {
    for (final value in error.errors?.values ?? const []) {
      if (value is List && value.isNotEmpty) return value.first.toString();
      if (value is String && value.isNotEmpty) return value;
    }
    return error.message;
  }

  @override
  Widget build(BuildContext context) {
    if (loading || loadError != null) {
      return Screen(
        header: const TopBar('Tambah Karyawan'),
        bottom: BottomActions([Btn('Kembali', kind: BtnKind.light, onTap: () => Navigator.pop(context))]),
        children: [
          gap24,
          if (loading) ...[
            const Center(child: CircularProgressIndicator()),
            gap16,
            Text('Memuat divisi, shift, dan lokasi kerja...', textAlign: TextAlign.center, style: T.body),
          ] else ...[
            const Center(child: Icon(LucideIcons.triangleAlert, size: 44, color: C.danger)),
            gap12,
            Text(loadError!, textAlign: TextAlign.center, style: T.body),
            gap16,
            Btn('Coba Lagi', icon: LucideIcons.refreshCw, onTap: _loadOptions),
          ],
        ],
      );
    }

    final divisionNames = _options(_divisions);
    final shiftNames = _options(_shifts);
    final locationNames = _options(_locations);
    final managerNames = _options(_managers);

    return Screen(
        header: const TopBar('Tambah Karyawan'),
        bottom: BottomActions([
          Btn('Batal', kind: BtnKind.light, onTap: () => Navigator.pop(context)),
          Btn('Simpan & Undang', icon: LucideIcons.send, busy: busy, onTap: busy ? null : save),
        ]),
        children: [
          const Overline('DATA DIRI'),
          Field(label: 'Nama lengkap', hint: 'Sesuai KTP', icon: LucideIcons.user, controller: name, error: nameErr, onChanged: (_) => tried ? setState(() {}) : null),
          gap12,
          Field(label: 'ID karyawan', initial: 'Otomatis', icon: LucideIcons.idCard, readOnly: true, helper: 'Dibuat otomatis oleh sistem'),
          gap12,
          Field(label: 'Email kantor', hint: 'nama@perusahaan.co.id', icon: LucideIcons.mail, controller: email, keyboard: TextInputType.emailAddress, error: emailErr, onChanged: (_) => tried ? setState(() {}) : null),
          gap12,
          Field(label: 'No. WhatsApp', hint: '0812 3456 7890', icon: LucideIcons.phone, controller: phone, keyboard: TextInputType.phone, error: phoneErr, onChanged: (_) => tried ? setState(() {}) : null),
          const Overline('PEKERJAAN'),
          PickerBox(
            small: 'Divisi',
            value: _label(_divisions, div),
            icon: LucideIcons.building2,
            onTap: () async {
              final r = await pickOne(context, 'Divisi', divisionNames, div);
              if (r != null) setState(() => div = r);
            },
          ),
          gap12,
          Field(label: 'Jabatan', hint: 'Contoh: Staf Gudang', icon: LucideIcons.briefcase, controller: role, error: roleErr, onChanged: (_) => tried ? setState(() {}) : null),
          gap12,
          PickerBox(
            small: 'Atasan langsung',
            value: _managers.isEmpty ? 'Tanpa atasan' : _label(_managers, boss),
            icon: LucideIcons.userCheck,
            onTap: _managers.isEmpty
                ? null
                : () async {
                    final r = await pickOne(context, 'Atasan langsung', managerNames, boss);
                    if (r != null) setState(() => boss = r);
                  },
          ),
          gap12,
          PickerBox(
            small: 'Tanggal mulai',
            value: tanggal(start),
            icon: LucideIcons.calendar,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                firstDate: DateTime(2025, 1, 1),
                lastDate: DateTime(2027, 12, 31),
                initialDate: start,
                helpText: 'Tanggal mulai',
                cancelText: 'Batal',
                confirmText: 'Pilih',
                builder: (ctx, child) => Theme(
                  data: Theme.of(ctx).copyWith(colorScheme: Theme.of(ctx).colorScheme.copyWith(primary: C.accent, onPrimary: Colors.white)),
                  child: child!,
                ),
              );
              if (d != null) setState(() => start = d);
            },
          ),
          gap16,
          Text('Shift', style: T.title),
          gap8,
          ChipWrap(shiftNames, (i) => i == shift, (i) => setState(() => shift = i)),
          gap16,
          Text('Lokasi kerja', style: T.title),
          gap8,
          ChipWrap(locationNames, (i) => i == loc, (i) => setState(() => loc = i)),
          const Overline('GAJI'),
          Field(label: 'Gaji pokok', icon: LucideIcons.banknote, controller: base, keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
          gap12,
          Row(children: [
            Expanded(child: Field(label: 'Transport', controller: transport, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
            gap12,
            Expanded(child: Field(label: 'Makan', controller: meal, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
          ]),
          gap12,
          AppCard(
            color: C.sageSoft,
            child: Row(children: [
              Expanded(child: Text('Total per bulan', style: T.bodyM)),
              Text(rp(_n(base) + _n(transport) + _n(meal)), style: T.numS.copyWith(color: C.primary)),
            ]),
          ),
          gap12,
          ToggleTile('Kirim undangan registrasi wajah', invite, (v) => setState(() => invite = v), subtitle: 'Lewat email kantor'),
        ],
      );
  }
}

// ---------------------------------------------------------------- C06 detail karyawan

class EmployeeDetail extends StatefulWidget {
  const EmployeeDetail(this.p, {super.key});
  final Person p;
  @override
  State<EmployeeDetail> createState() => _EmployeeDetailState();
}

class _EmployeeDetailState extends State<EmployeeDetail> {
  int tab = 0;
  final notes = <String>[];
  Map<String, dynamic>? _detailData;
  bool _detailLoading = false;
  bool _deleting = false;

  Person get p => widget.p;
  int get score => (_detailData?['attendance']?['score'] as num?)?.toInt() ?? (p.score ?? 0);

  Att get currentStatus {
    final sStr = _detailData?['attendance']?['status_today'] as String?;
    if (sStr != null) {
      return switch (sStr) {
        'hadir' => Att.hadir,
        'terlambat' => Att.terlambat,
        'cuti' => Att.cuti,
        'menunggu' => Att.menunggu,
        _ => Att.absen,
      };
    }
    return p.status;
  }

  String? _invitationToken;
  String? _invitationUrl;
  bool _invitationLoading = false;

  @override
  void initState() {
    super.initState();
    _invitationToken = widget.p.invitationToken;
    _invitationUrl = widget.p.invitationUrl;
    _loadDetail();
    if ((widget.p.status == Att.menunggu || !widget.p.faceOk) && _invitationToken == null && Api.isAuthenticated) {
      _fetchInvitation();
    }
  }

  Future<void> _loadDetail() async {
    final empId = widget.p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(widget.p.id)?.group(0) ?? '') ?? 0;
    if (empId <= 0 || !Api.isAuthenticated) return;
    setState(() => _detailLoading = true);
    try {
      final res = await Api.getHrEmployeeDetail(empId);
      final raw = res['data'] is Map ? res['data'] as Map<String, dynamic> : res;
      if (mounted) {
        setState(() {
          _detailData = raw;
          _detailLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _detailLoading = false);
    }
  }

  Future<void> _deleteEmployee() async {
    final confirmed = await confirm(
      context,
      title: 'Hapus karyawan ${p.name}?',
      message: 'Perhatian: Seluruh data profil karyawan, akun login, presensi, tugas, dan biometrik wajah akan dihapus secara permanen dari sistem.',
      action: 'Hapus Karyawan',
      danger: true,
      icon: LucideIcons.trash2,
    );
    if (!confirmed || !mounted) return;

    final empId = widget.p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(widget.p.id)?.group(0) ?? '') ?? 0;
    setState(() => _deleting = true);
    try {
      if (Api.isAuthenticated && empId > 0) {
        await Api.deleteHrEmployee(empId);
      } else {
        app.newEmployees.removeWhere((e) => e.name == p.name || e.id == p.id);
      }
      if (mounted) {
        toast(context, 'Karyawan ${p.name} berhasil dihapus.', icon: LucideIcons.trash2);
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _deleting = false);
        toast(context, 'Gagal menghapus karyawan: $e');
      }
    }
  }

  Future<void> _fetchInvitation() async {
    final empId = widget.p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(widget.p.id)?.group(0) ?? '') ?? 0;
    if (empId <= 0) return;
    setState(() => _invitationLoading = true);
    try {
      final res = await Api.resendEmployeeInvitation(empId);
      final raw = res['data'] is Map ? res['data'] : res;
      final inv = raw['invitation'] is Map ? raw['invitation'] as Map<String, dynamic> : null;
      if (mounted) {
        setState(() {
          _invitationToken = inv?['token'] as String?;
          _invitationUrl = inv?['url'] as String?;
          _invitationLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _invitationLoading = false);
    }
  }

  Future<(String?, String?)> _ensureInvitation() async {
    if (_invitationToken != null && _invitationToken!.isNotEmpty) {
      return (_invitationToken, _invitationUrl);
    }
    final empId = widget.p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(widget.p.id)?.group(0) ?? '') ?? 0;
    if (!Api.isAuthenticated || empId <= 0) {
      const demoToken = 'demo-invitation-token';
      return (demoToken, 'http://localhost:3000/?token=$demoToken');
    }
    setState(() => _invitationLoading = true);
    try {
      final res = await Api.resendEmployeeInvitation(empId);
      final raw = res['data'] is Map ? res['data'] : res;
      final inv = raw['invitation'] is Map ? raw['invitation'] as Map<String, dynamic> : null;
      final tok = inv?['token'] as String?;
      final u = inv?['url'] as String?;
      if (mounted) {
        setState(() {
          _invitationToken = tok;
          _invitationUrl = u;
          _invitationLoading = false;
        });
      }
      return (tok, u);
    } catch (e) {
      if (mounted) {
        setState(() => _invitationLoading = false);
        toast(context, 'Gagal mengambil tautan undangan.');
      }
      return (null, null);
    }
  }

  void _copyLink() async {
    final (tok, u) = await _ensureInvitation();
    if (tok == null) return;
    final link = u ?? 'http://localhost:8000/invitations/$tok';
    Clipboard.setData(ClipboardData(text: link));
    if (mounted) {
      toast(context, 'Link aktivasi disalin ke clipboard!', icon: LucideIcons.copy);
    }
  }

  void _openFromApp() async {
    final (tok, _) = await _ensureInvitation();
    if (tok == null) return;
    DeepLink.remember(tok);
    if (mounted) {
      Navigator.of(context).push(fadeRoute(const InvitationSetPassword()));
    }
  }

  Widget _buildActivationCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFBBF7D0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16A34A).withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(LucideIcons.sparkles, size: 18, color: Color(0xFF16A34A)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aktivasi Akun & Registrasi Wajah',
                      style: T.title.copyWith(fontSize: 14, color: const Color(0xFF15803D)),
                    ),
                    Text(
                      'Karyawan belum registrasi kata sandi & wajah',
                      style: T.caption.copyWith(fontSize: 11, color: const Color(0xFF166534)),
                    ),
                  ],
                ),
              ),
              if (_invitationLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF16A34A)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Salin link untuk dikirim ke karyawan, atau langsung buka dari aplikasi ini untuk verifikasi:',
            style: T.small.copyWith(color: const Color(0xFF166534), height: 1.3),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _invitationLoading ? null : _copyLink,
                  icon: const Icon(LucideIcons.copy, size: 15),
                  label: const Text('Salin Link', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    foregroundColor: const Color(0xFF15803D),
                    side: const BorderSide(color: Color(0xFF86EFAC)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _invitationLoading ? null : _openFromApp,
                  icon: const Icon(LucideIcons.smartphone, size: 15),
                  label: const Text('Buka dari APK', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void addNote() {
    final c = TextEditingController();
    final empId = p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(p.id)?.group(0) ?? '') ?? 0;
    showSheet(
      context,
      (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SheetHead('Catatan untuk ${p.name.split(' ').first}', subtitle: 'Hanya terlihat oleh HR'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(children: [
              Field(hint: 'Tulis catatan', controller: c, maxLines: 3),
              gap16,
              Btn('Simpan Catatan', onTap: () async {
                final text = c.text.trim();
                if (text.isEmpty) return;
                if (Api.isAuthenticated && empId > 0) {
                  try {
                    await Api.addHrEmployeeNote(empId, text);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadDetail();
                    if (mounted) toast(context, 'Catatan HR disimpan ke database.');
                    return;
                  } catch (e) {
                    if (mounted) toast(context, e is ApiError ? e.message : 'Gagal menyimpan catatan.');
                    return;
                  }
                }
                setState(() => notes.insert(0, text));
                Navigator.pop(ctx);
                toast(context, 'Catatan disimpan.');
              }),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _ringkasan() {
    final score = this.score;
    final riskLevel = _detailData?['security']?['risk_level'] as String? ?? (score < 70 ? 'Tinggi' : (score < 85 ? 'Sedang' : 'Rendah'));
    final isHighRisk = riskLevel == 'Tinggi';

    final managerName = _detailData?['employee']?['manager']?['full_name'] as String? ?? bossOf(p);
    final shiftName = _detailData?['shift_assignment']?['name'] as String? ?? _shifts[shiftOf(p)];
    final locationName = _detailData?['work_location_assignment']?['name'] as String? ?? p.location;
    final divRole = '${_detailData?['employee']?['division']?['name'] ?? p.division} · ${_detailData?['employee']?['job_title'] ?? p.role}';
    final joinedDate = _detailData?['employee']?['employment_start'] as String? ?? '-';

    final attMap = _detailData?['attendance'] as Map<String, dynamic>?;
    final hadirCount = attMap?['hadir_count'] ?? 0;
    final terlambatCount = attMap?['terlambat_count'] ?? 0;
    final absenCount = attMap?['absen_count'] ?? 0;

    final comp = _detailData?['compensation'] as Map<String, dynamic>?;
    final totalMo = comp?['total_monthly'] != null ? double.tryParse(comp!['total_monthly'].toString()) : null;
    final salaryPreview = totalMo != null ? rp(totalMo.round()) : 'Belum diatur';
    final serverNotes = (_detailData?['hr_notes'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final secEvents = (_detailData?['security']?['events'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Row(children: [
          Ring(score / 100, size: 84, stroke: 9, color: score >= 85 ? C.accent : (score >= 70 ? C.warning : C.danger), child: Text('$score', style: T.numM)),
          gap16,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Skor kehadiran', style: T.caption),
              Text('$score/100', style: T.h3),
              gap4,
              score >= 85
                  ? const Pill('Sangat baik', icon: LucideIcons.thumbsUp)
                  : (score >= 70 ? const Pill('Cukup', icon: LucideIcons.minus, tone: Tone.warning) : const Pill('Perlu perhatian', icon: LucideIcons.triangleAlert, tone: Tone.danger)),
            ]),
          ),
        ]),
      ),
      const Overline('INFORMASI PEKERJAAN'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Divided([
          InfoRow('Atasan langsung', managerName, icon: LucideIcons.userCheck),
          InfoRow('Shift', shiftName, icon: LucideIcons.clock),
          InfoRow('Lokasi kerja', locationName, icon: LucideIcons.mapPin),
          InfoRow('Divisi · jabatan', divRole, icon: LucideIcons.briefcase),
          InfoRow('Bergabung', joinedDate, icon: LucideIcons.calendar),
        ]),
      ),
      const Overline('PROFIL RISIKO'),
      Builder(builder: (_) {
        final serverTasks = (_detailData?['tasks'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
        final completedTasks = serverTasks.where((t) => t['status'] == 'completed').length;
        final taskRate = serverTasks.isEmpty ? 1.0 : (completedTasks / serverTasks.length).clamp(0.0, 1.0);
        final secRisk = (secEvents.length / 5.0).clamp(0.0, 1.0);
        final absenRisk = ((absenCount as num).toDouble() / 10.0).clamp(0.0, 1.0);
        final lateRisk = ((terlambatCount as num).toDouble() / 10.0).clamp(0.0, 1.0);
        final taskRisk = (1.0 - taskRate).clamp(0.0, 1.0);
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Tingkat risiko', style: T.bodyM)),
              isHighRisk
                  ? const Pill('Tinggi', icon: LucideIcons.triangleAlert, tone: Tone.danger)
                  : (score < 85 ? const Pill('Sedang', icon: LucideIcons.minus, tone: Tone.warning) : const Pill('Rendah', icon: LucideIcons.shieldCheck)),
            ]),
            gap12,
            for (final (l, v) in [
              ('Insiden keamanan', secRisk),
              ('Pola absen', absenRisk),
              ('Keterlambatan', lateRisk),
              ('Beban tugas belum selesai', taskRisk),
            ])
              barRow(l, v, _dec(v), color: v >= .7 ? C.danger : (v >= .5 ? C.warning : C.primary)),
          ]),
        );
      }),
      const Overline('30 HARI TERAKHIR'),
      AppCard(
        child: Row(children: [
          for (final (v, l, c) in [('$hadirCount', 'Hadir', C.accent), ('$terlambatCount', 'Terlambat', C.warningText), ('$absenCount', 'Absen', C.dangerText)])
            Expanded(child: Column(children: [Text(v, style: T.numM.copyWith(color: c)), Text(l, style: T.small)])),
        ]),
      ),
      gap12,
      Row(children: [
        Expanded(
          child: Builder(builder: (_) {
            final serverTasks = (_detailData?['tasks'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
            final completedTasks = serverTasks.where((t) => t['status'] == 'completed').length;
            final ratio = serverTasks.isEmpty ? 0.0 : (completedTasks / serverTasks.length).clamp(0.0, 1.0);
            final pctStr = serverTasks.isEmpty ? '-' : '${(ratio * 100).round()}%';
            return AppCard(
              radius: 20,
              onTap: () => setState(() => tab = 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tugas selesai', style: T.small),
                Text(pctStr, style: T.numM),
                gap8,
                Bar(ratio),
              ]),
            );
          }),
        ),
        gap12,
        Expanded(
          child: AppCard(
            radius: 20,
            onTap: () => setState(() => tab = 3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Estimasi Gaji', style: T.small),
              Text(salaryPreview, style: T.title),
              gap8,
              Text('Terdaftar di HR', style: T.small.copyWith(color: C.accent)),
            ]),
          ),
        ),
      ]),
      const Overline('RIWAYAT KEAMANAN'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Divided([
          if (secEvents.isNotEmpty)
            for (final ev in secEvents)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  const IconTile(LucideIcons.shieldAlert, tone: Tone.warning, size: 34, round: true),
                  gap12,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ev['event_type']?.toString() ?? 'Kejadian keamanan', style: T.bodyM),
                      Text(ev['created_at']?.toString() ?? '', style: T.small),
                    ]),
                  ),
                ]),
              )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                IconTile(LucideIcons.shieldCheck, tone: Tone.success, size: 34, round: true),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Tidak ada insiden keamanan', style: T.bodyM), Text('Presensi dan login lolos verifikasi', style: T.small)])),
              ]),
            ),
        ]),
      ),
      if (serverNotes.isNotEmpty || notes.isNotEmpty) ...[
        const Overline('CATATAN HR'),
        for (final sn in serverNotes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              color: C.sageSoft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sn['body']?.toString() ?? '', style: T.body),
                gap4,
                Text('${sn['author_name'] ?? 'HR'} · ${sn['created_at'] ?? ''}', style: T.small),
              ]),
            ),
          ),
        for (final n in notes) Padding(padding: const EdgeInsets.only(bottom: 8), child: AppCard(color: C.sageSoft, child: Text(n, style: T.body))),
      ],
      const Overline('TINDAKAN AKUN'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(children: [
          MenuRow(LucideIcons.keyRound, 'Reset kata sandi', subtitle: 'Buat password sementara baru untuk karyawan ini', onTap: () async {
            final empId = p.dbId ?? 0;
            if (!await confirm(context, title: 'Reset kata sandi ${p.name}?', message: 'Password sementara baru akan dibuat dan sesi lama akan dicabut.', action: 'Reset Sandi', icon: LucideIcons.keyRound) || !mounted) return;
            if (Api.isAuthenticated && empId > 0) {
              try {
                final res = await Api.resetEmployeePassword(empId);
                final tempPw = res['temporary_password']?.toString() ?? res['password']?.toString();
                if (!mounted) return;
                if (tempPw != null && tempPw.isNotEmpty) {
                  await showDialog(
                    context: context,
                    builder: (dctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      title: const Text('Password Sementara Baru'),
                      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Sampaikan password ini ke ${p.name} secara terpisah (tampil sekali saja):', style: T.caption),
                        gap12,
                        SelectableText(tempPw, style: T.h3.copyWith(color: C.primary)),
                      ]),
                      actions: [
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: tempPw));
                            toast(context, 'Password disalin ke clipboard.');
                          },
                          icon: const Icon(LucideIcons.copy, size: 16),
                          label: const Text('Salin'),
                        ),
                        Btn('Tutup', expand: false, onTap: () => Navigator.pop(dctx)),
                      ],
                    ),
                  );
                } else {
                  toast(context, 'Kata sandi ${p.name} berhasil direset.');
                }
              } catch (e) {
                if (mounted) toast(context, e is ApiError ? e.message : 'Gagal mereset kata sandi.');
              }
            }
          }),
          MenuRow(LucideIcons.smartphone, 'Reset perangkat', subtitle: 'Karyawan harus login ulang di perangkat baru', onTap: () async {
            final empId = p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(p.id)?.group(0) ?? '') ?? 0;
            if (!await confirm(context, title: 'Reset perangkat ${p.name}?', message: 'Perangkat lama akan keluar otomatis dan sesi aktif dicabut.', action: 'Reset', icon: LucideIcons.smartphone) || !mounted) return;
            if (Api.isAuthenticated && empId > 0) {
              try {
                final res = await Api.resetHrEmployeeDevice(empId);
                if (mounted) toast(context, res['message']?.toString() ?? 'Perangkat ${p.name} berhasil direset.');
              } catch (e) {
                if (mounted) toast(context, e is ApiError ? e.message : 'Gagal mereset perangkat.');
              }
            } else {
              toast(context, 'Perangkat ${p.name} direset.');
            }
          }),
          MenuRow(LucideIcons.trash2, 'Hapus karyawan permanen', subtitle: 'Hapus data profil, akun, dan presensi karyawan ini', danger: true, onTap: _deleting ? null : _deleteEmployee),
        ]),
      ),
    ]);
  }

  Widget _kehadiran() {
    final attMap = _detailData?['attendance'] as Map<String, dynamic>?;
    final recentDays = (attMap?['recent_days'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(children: [
          CardTitle('Presensi Terkini (${bulan[app.now.month - 1]} ${app.now.year})'),
          gap8,
          MonthGrid(
            year: app.now.year,
            month: app.now.month,
            today: app.now.day,
            dots: {
              for (final r in recentDays)
                if (r['day'] is int)
                  r['day'] as int: (r['status'] == 'hadir'
                      ? C.accent
                      : (r['status'] == 'terlambat' ? C.warning : (r['status'] == 'cuti' ? C.info : C.danger))),
            },
          ),
          gap12,
          const Legend([('Hadir', C.accent), ('Terlambat', C.warning), ('Absen', C.danger), ('Cuti', C.info)]),
        ]),
      ),
      gap12,
      AppCard(
        child: Column(children: [
          if (recentDays.isNotEmpty)
            for (final r in recentDays)
              InfoRow(r['label'] as String? ?? '', r['clock_in'] == '-' ? 'Belum clock-in' : '${r['clock_in']} - ${r['clock_out']}', icon: LucideIcons.calendarDays)
          else
            for (final (d, i, o) in const [('Hari ini', '-', '-'), ('Kemarin', '-', '-')])
              InfoRow(d, i == '-' ? 'Belum clock-in' : '$i - $o', icon: LucideIcons.calendarDays),
        ]),
      ),
    ]);
  }

  Widget _tugas() {
    final serverTasks = (_detailData?['tasks'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    if (Api.isAuthenticated && _detailData != null) {
      if (serverTasks.isEmpty) {
        return const EmptyState(icon: LucideIcons.clipboardList, title: 'Belum ada tugas', message: 'Tugas yang diberikan akan muncul di sini.');
      }
      return Column(children: [
        for (final t in serverTasks)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(t['title']?.toString() ?? 'Tugas', style: T.title)),
                  Pill(
                    switch (t['status']?.toString()) {
                      'completed' => 'Selesai',
                      'submitted' => 'Review',
                      'in_progress' => 'Berjalan',
                      'revision_requested' => 'Revisi',
                      _ => 'Ditugaskan',
                    },
                    tone: t['status'] == 'completed' ? Tone.success : (t['status'] == 'revision_requested' ? Tone.warning : Tone.info),
                  ),
                ]),
                if ((t['description']?.toString() ?? '').isNotEmpty) ...[
                  gap4,
                  Text(t['description'].toString(), style: T.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
                gap8,
                Bar(((t['progress_percent'] as num?)?.toDouble() ?? 0) / 100, height: 5),
              ]),
            ),
          ),
      ]);
    }
    final mine = app.hrTasks.where((t) => t.assignees.contains(p.name)).toList();
    if (mine.isEmpty) return const EmptyState(icon: LucideIcons.clipboardList, title: 'Belum ada tugas', message: 'Tugas yang diberikan akan muncul di sini.');
    return Column(children: [
      for (final t in mine) Padding(padding: const EdgeInsets.only(bottom: 10), child: TaskCard(t, hr: true, onTap: () => push(context, TaskReview(t), root: true))),
    ]);
  }

  Widget _gaji() {
    final row = app.payroll.where((r) => r.who == p).firstOrNull;
    final comp = _detailData?['compensation'] as Map<String, dynamic>?;
    final baseSalary = comp?['base_salary'] != null ? rp(double.tryParse(comp!['base_salary'].toString())?.round() ?? 0) : 'Belum diatur';
    final transAllowance = comp?['transport_allowance'] != null ? rp(double.tryParse(comp!['transport_allowance'].toString())?.round() ?? 0) : 'Rp 0';
    final mealAllowance = comp?['meal_allowance'] != null ? rp(double.tryParse(comp!['meal_allowance'].toString())?.round() ?? 0) : 'Rp 0';
    final takeHomeStr = comp?['total_monthly'] != null ? rp(double.tryParse(comp!['total_monthly'].toString())?.round() ?? 0) : (row != null ? rp(row.takeHome) : 'Belum diatur');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(children: [
          InfoRow('Gaji pokok', baseSalary, icon: LucideIcons.banknote),
          InfoRow('Transport', transAllowance, icon: LucideIcons.bus),
          InfoRow('Makan', mealAllowance, icon: LucideIcons.utensils),
          const Divider(height: 20),
          InfoRow('Total Bulanan', takeHomeStr),
        ]),
      ),
      if (row != null) ...[
        gap12,
        Btn('Buka Detail Gaji', kind: BtnKind.soft, onTap: () => push(context, PayrollDetail(row))),
      ],
    ]);
  }

  Widget _izin() {
    final serverReqs = (_detailData?['requests'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    if (Api.isAuthenticated && _detailData != null) {
      if (serverReqs.isEmpty) {
        return const EmptyState(icon: LucideIcons.fileText, title: 'Belum ada pengajuan', message: 'Izin dan cuti karyawan muncul di sini.');
      }
      return Column(children: [
        for (final r in serverReqs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text((r['type']?.toString() ?? 'Izin').toUpperCase(), style: T.title)),
                  Pill(
                    switch (r['status']?.toString()) {
                      'approved' => 'Disetujui',
                      'rejected' => 'Ditolak',
                      'cancelled' => 'Dibatalkan',
                      _ => 'Menunggu',
                    },
                    tone: r['status'] == 'approved' ? Tone.success : (r['status'] == 'rejected' ? Tone.danger : Tone.warning),
                  ),
                ]),
                gap4,
                Text('${r['start_date'] ?? '-'} s/d ${r['end_date'] ?? '-'}', style: T.small),
                if ((r['reason']?.toString() ?? '').isNotEmpty) ...[
                  gap4,
                  Text(r['reason'].toString(), style: T.body),
                ],
              ]),
            ),
          ),
      ]);
    }
    final list = app.approvals.where((r) => r.who == p).toList();
    if (list.isEmpty) return const EmptyState(icon: LucideIcons.fileText, title: 'Belum ada pengajuan', message: 'Izin dan cuti karyawan muncul di sini.');
    return Column(children: [for (final r in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: ApprovalCard(r))]);
  }

  @override
  Widget build(BuildContext context) {
    final st = currentStatus;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Screen(
        header: TopBar('Detail Karyawan', actions: [
          CircleBtn(LucideIcons.trash2, fg: C.danger, bg: C.dangerSubtle, tooltip: 'Hapus Karyawan', onTap: _deleting ? null : _deleteEmployee),
          CircleBtn(LucideIcons.ellipsisVertical, tooltip: 'Lainnya', onTap: addNote),
        ]),
        children: [
          if (_detailLoading) const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: LinearProgressIndicator(minHeight: 2, color: C.accent)),
          gap8,
          Center(child: Avatar(p.initials, size: 72, dot: st.dot)),
          gap12,
          Center(child: Text(p.name, style: T.h2)),
          Center(child: Text('${p.id} · ${p.role} · ${p.division}', style: T.caption)),
          gap8,
          Center(child: Pill('${st.label} hari ini', icon: st.icon, tone: st.tone)),
          if (st == Att.menunggu || !p.faceOk) ...[
            gap12,
            _buildActivationCard(),
          ],
          gap16,
          Row(children: [
            for (final (icon, l, on) in [
              (
                LucideIcons.bellRing,
                'Kirim pengingat',
                () async {
                  final empId = p.dbId ?? int.tryParse(RegExp(r'\d+').firstMatch(p.id)?.group(0) ?? '') ?? 0;
                  if (Api.isAuthenticated && empId > 0) {
                    try {
                      final res = await Api.remindHrEmployee(empId);
                      if (mounted) toast(context, res['message']?.toString() ?? 'Pengingat dikirim ke ${p.name}.');
                    } catch (e) {
                      if (mounted) toast(context, e is ApiError ? e.message : 'Gagal mengirim pengingat.');
                    }
                  } else {
                    toast(context, 'Pengingat dikirim ke ${p.name}.');
                  }
                }
              ),
              (LucideIcons.clipboardPlus, 'Beri tugas', () => push(context, CreateTask(assignee: p.name))),
              (LucideIcons.notebookPen, 'Tambah catatan', addNote),
              (
                LucideIcons.phone,
                'Hubungi',
                () {
                  final phone = _detailData?['employee']?['phone_e164']?.toString() ?? '';
                  if (phone.isNotEmpty) {
                    Clipboard.setData(ClipboardData(text: phone));
                    toast(context, 'Nomor $phone disalin ke clipboard.', icon: LucideIcons.copy);
                  } else {
                    toast(context, 'Nomor telepon ${p.name} belum terdaftar.');
                  }
                }
              ),
            ])
              Expanded(
                child: InkWell(
                  onTap: on,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [IconTile(icon, size: 44, round: true), gap4, Text(l, style: T.small, textAlign: TextAlign.center)]),
                  ),
                ),
              ),
          ]),
          gap16,
          ChipBar(const ['Ringkasan', 'Kehadiran', 'Tugas', 'Gaji', 'Izin'], tab, (i) => setState(() => tab = i), padding: EdgeInsets.zero),
          gap12,
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: KeyedSubtree(key: ValueKey(tab), child: [_ringkasan, _kehadiran, _tugas, _gaji, _izin][tab]()),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- C02 pantau lokasi

class LiveMonitor extends StatefulWidget {
  const LiveMonitor({super.key, this.tab = 0});
  final int tab;
  @override
  State<LiveMonitor> createState() => _LiveMonitorState();
}

class _LiveMonitorState extends State<LiveMonitor> {
  late int tab = widget.tab;
  String q = '';
  bool _loading = false;
  List<LiveAttendanceItem> _live = [];
  List<SecurityIncidentItem> _incidents = [];
  final _incidentIds = <Incident, int>{};

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!Api.isAuthenticated) return;
    if (mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        Api.getHrLiveAttendance().catchError((_) => <LiveAttendanceItem>[]),
        Api.getHrIncidents(status: 'pending').catchError((_) => <SecurityIncidentItem>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _live = results[0] as List<LiveAttendanceItem>;
        _incidents = results[1] as List<SecurityIncidentItem>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Incident _toIncident(SecurityIncidentItem item) {
    final p = Person(item.name, item.role, item.division, item.employeeNumber);
    final sigs = <(IconData, String, String)>[
      for (final s in item.signals)
        (LucideIcons.shieldAlert, s['title']?.toString() ?? 'Sinyal anomali', s['detail']?.toString() ?? ''),
    ];
    final inc = Incident(
      p,
      item.time,
      item.place,
      item.reason,
      item.risk,
      sigs,
      device: item.device,
      os: item.os,
    );
    _incidentIds[inc] = item.id;
    return inc;
  }

  Future<void> open(Incident inc) async {
    final r = await push<String>(context, IncidentDetail(inc));
    if (r == null || !mounted) return;
    final incId = _incidentIds[inc];
    if (Api.isAuthenticated && incId != null && incId > 0) {
      try {
        await Api.resolveHrIncident(incId, action: r == 'tolak' ? 'reject' : 'valid');
        await _fetch();
      } catch (e) {
        if (mounted) toast(context, e is ApiError ? e.message : 'Gagal memperbarui insiden.');
        return;
      }
    }
    if (!mounted) return;
    toast(
      context,
      r == 'tolak' ? 'Absen ${inc.who.name} ditolak' : 'Absen ${inc.who.name} ditandai valid',
    );
  }

  bool _match(Person p) => q.isEmpty || p.name.toLowerCase().contains(q.toLowerCase());

  Widget _incidentCard(Incident inc) => AppCard(
        padding: const EdgeInsets.all(14),
        radius: 20,
        border: inc.high ? C.danger.withValues(alpha: .4) : null,
        onTap: () => open(inc),
        child: Row(children: [
          Avatar(inc.who.initials, size: 42, dot: C.danger),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(inc.who.name, style: T.title),
              Text(inc.reason, style: T.small, maxLines: 2, overflow: TextOverflow.ellipsis),
              gap4,
              Text('${inc.time} · ${inc.place}', style: T.small.copyWith(color: C.text3)),
            ]),
          ),
          gap8,
          Column(children: [
            Text(_dec(inc.risk), style: T.numS.copyWith(color: inc.high ? C.dangerText : C.warningText)),
            Text('risiko', style: T.small),
          ]),
        ]),
      );

  Widget _liveCard(LiveAttendanceItem e) {
    final p = Person(e.name, e.jobTitle, e.division, e.employeeNumber, dbId: e.employeeId);
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 20,
      onTap: () => push(context, EmployeeDetail(p)),
      child: Row(children: [
        Avatar(e.initials, size: 42, dot: e.state == 'luar' ? C.warning : (e.clockIn != null ? C.accent : C.text3)),
        gap12,
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.name, style: T.title),
            Text(e.distance ?? '${e.statusLabel} · ${e.place}', style: T.small),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(e.clockIn ?? '--.--', style: T.numS),
          e.state == 'luar'
              ? const Pill('Di luar area', tone: Tone.warning)
              : (e.clockIn != null ? Pill(e.statusLabel, icon: LucideIcons.check) : const Pill('Belum absen', tone: Tone.neutral)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final allIncidents = _incidents.map(_toIncident).toList();
          final inc = allIncidents.where((i) => _match(i.who)).toList();
          final live = _live.where((e) => (q.isEmpty || e.name.toLowerCase().contains(q.toLowerCase())) && (tab != 1 || e.state == 'luar')).toList();
          final totalClockIn = _live.where((e) => e.clockIn != null).length;
          final totalOutside = _live.where((e) => e.state == 'luar').length;
          final officeItem = _live.where((e) => e.officeLat != null && e.officeLng != null).firstOrNull;
          final geoPins = <GeoPin>[
            for (final e in _live)
              if (e.latitude != null && e.longitude != null)
                GeoPin(
                  e.latitude!,
                  e.longitude!,
                  e.state == 'luar' ? C.warning : C.accent,
                  label: e.initials,
                  size: e.state == 'luar' ? 15 : 13,
                ),
            for (final i in _incidents)
              if (i.latitude != null && i.longitude != null)
                GeoPin(i.latitude!, i.longitude!, C.danger, label: i.initials, size: 16),
          ];
          return Scaffold(
            backgroundColor: C.bg,
            body: Stack(children: [
              Positioned.fill(
                child: MapBox(
                  height: double.infinity,
                  radius: 0,
                  latitude: officeItem?.officeLat,
                  longitude: officeItem?.officeLng,
                  fenceRadiusM: (officeItem?.officeRadiusM ?? 100).toDouble(),
                  geoPins: geoPins,
                  zoom: 16.0,
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(children: [
                    CircleBtn(LucideIcons.arrowLeft, bg: Colors.white, tooltip: 'Kembali', onTap: () => Navigator.pop(context)),
                    gap8,
                    Expanded(
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        elevation: 2,
                        shadowColor: Colors.black12,
                        child: TextField(
                          onChanged: (v) => setState(() => q = v),
                          style: T.body,
                          decoration: InputDecoration(
                            hintText: 'Cari karyawan',
                            hintStyle: T.body.copyWith(color: C.text3),
                            prefixIcon: const Icon(LucideIcons.search, size: 18, color: C.text3),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                    ),
                    gap8,
                    CircleBtn(LucideIcons.refreshCw, bg: Colors.white, tooltip: 'Muat ulang', onTap: _fetch),
                  ]),
                ),
              ),
              DraggableScrollableSheet(
                initialChildSize: .52,
                minChildSize: .2,
                maxChildSize: .9,
                snap: true,
                builder: (context, sc) => Container(
                  decoration: const BoxDecoration(
                    color: C.bg,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24, offset: Offset(0, -4))],
                  ),
                  child: ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 10, 20, 32), children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2)))),
                    gap12,
                    Text('Aktivitas lokasi hari ini', style: T.h3),
                    Text(_loading ? 'Memuat data kehadiran...' : '$totalClockIn clock-in · diperbarui ${hm(app.now)}', style: T.caption),
                    gap12,
                    ChipBar(['Semua ${_live.length}', 'Di Luar Area $totalOutside', 'Anomali ${allIncidents.length}'], tab, (i) => setState(() => tab = i), padding: EdgeInsets.zero),
                    gap12,
                    if (tab != 1 && allIncidents.isNotEmpty) ...[
                      AppCard(
                        color: C.dangerSubtle,
                        padding: const EdgeInsets.all(14),
                        radius: 20,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(LucideIcons.shieldAlert, size: 16, color: C.dangerText),
                            gap8,
                            Expanded(child: Text('Risiko anomali lokasi & keamanan', style: T.title.copyWith(color: C.dangerText))),
                            Text('${allIncidents.where((i) => i.high).length} tinggi', style: T.small.copyWith(color: C.dangerText)),
                          ]),
                          gap8,
                          StackBar([for (final i in allIncidents) (1 / allIncidents.length, i.high ? C.danger : C.warning)], height: 8),
                        ]),
                      ),
                      gap12,
                    ],
                    if (tab == 2 && inc.isEmpty) const EmptyState(icon: LucideIcons.shieldCheck, title: 'Semua sudah ditinjau', message: 'Tidak ada anomali yang tersisa.'),
                    if (tab != 1) for (final i in inc) Padding(padding: const EdgeInsets.only(bottom: 10), child: _incidentCard(i)),
                    if (tab != 2) ...[
                      if (tab == 0) const Overline('KEHADIRAN HARI INI', padding: EdgeInsets.fromLTRB(4, 8, 4, 10)),
                      if (_loading && live.isEmpty)
                        const SkelList(n: 3, h: 72)
                      else if (live.isEmpty)
                        const EmptyState(icon: LucideIcons.mapPin, title: 'Belum ada aktivitas', message: 'Data clock-in karyawan hari ini akan muncul di sini.')
                      else
                        for (final e in live) Padding(padding: const EdgeInsets.only(bottom: 10), child: _liveCard(e)),
                    ],
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}

class IncidentDetail extends StatefulWidget {
  const IncidentDetail(this.inc, {super.key});
  final Incident inc;
  @override
  State<IncidentDetail> createState() => _IncidentDetailState();
}

class _IncidentDetailState extends State<IncidentDetail> {
  final note = TextEditingController();

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inc = widget.inc;
    final name = inc.who.name;
    return Screen(
      header: const TopBar('Detail Kejadian'),
      bottom: BottomActions([
        Btn('Tandai Valid', kind: BtnKind.light, icon: LucideIcons.check, onTap: () => Navigator.pop(context, 'valid')),
        Btn('Tolak Absen', kind: BtnKind.danger, icon: LucideIcons.x, onTap: () async {
          final ok = await confirm(context, title: 'Tolak absen $name?', message: 'Clock-in pukul ${inc.time} dicatat sebagai absen dan $name mendapat notifikasi.', action: 'Tolak Absen', icon: LucideIcons.circleX, danger: true);
          if (ok && context.mounted) Navigator.pop(context, 'tolak');
        }),
      ]),
      children: [
        gap8,
        AppCard(
          color: inc.high ? C.dangerSubtle : C.warningSubtle,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar(inc.who.initials, size: 44),
              gap12,
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: T.title), Text('${inc.who.id} · ${inc.who.role}', style: T.small)])),
            ]),
            gap16,
            Text('Terindikasi lokasi palsu', style: T.h3.copyWith(color: inc.high ? C.dangerText : C.warningText)),
            Text('${inc.time} · ${inc.place}', style: T.caption),
            gap12,
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_dec(inc.risk), style: T.numXL.copyWith(color: inc.high ? C.dangerText : C.warningText)),
              gap8,
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pill(inc.high ? 'Risiko tinggi' : 'Risiko sedang', icon: LucideIcons.triangleAlert, tone: inc.high ? Tone.danger : Tone.warning, solid: true),
              ),
            ]),
            gap8,
            Bar(inc.risk, color: inc.high ? C.danger : C.warning, bg: Colors.white),
            gap4,
            Text('Skor risiko anomali', style: T.small),
          ]),
        ),
        Overline('SINYAL TERDETEKSI · ${inc.signals.length} DARI 6'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Divided([
            for (final (icon, t, s) in inc.signals)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  IconTile(icon, tone: t.startsWith('Wajah') ? Tone.success : Tone.danger, size: 34, round: true),
                  gap12,
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: T.bodyM), Text(s, style: T.small)])),
                ]),
              ),
          ]),
        ),
        const Overline('BUKTI CLOCK-IN'),
        Row(children: [
          Expanded(child: AspectRatio(aspectRatio: .8, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: const FaceArt()))),
          gap12,
          const Expanded(
            child: AspectRatio(
              aspectRatio: .8,
              child: MapBox(height: double.infinity, interactive: false, zoom: 15.0),
            ),
          ),
        ]),
        gap8,
        Text('Lokasi terdeteksi di luar radius ${inc.place}', style: T.small),
        const Overline('PERANGKAT'),
        AppCard(
          child: Column(children: [
            InfoRow('Perangkat', inc.device, icon: LucideIcons.smartphone),
            InfoRow('Sistem', inc.os, icon: LucideIcons.cpu),
            InfoRow('Waktu kejadian', inc.time, icon: LucideIcons.clock),
            InfoRow('Lokasi', inc.place, icon: LucideIcons.mapPin),
          ]),
        ),
        const Overline('CATATAN AUDIT'),
        Field(hint: 'Opsional, tersimpan di log audit', controller: note, maxLines: 2),
      ],
    );
  }
}

/// Temporary password row: selectable and copyable so HR can pass it on.
class _PasswordRow extends StatelessWidget {
  const _PasswordRow(this.value);
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kata sandi sementara', style: T.body),
              Text('Ketuk atau salin untuk dikirim ke karyawan', style: T.small),
            ]),
          ),
          gap8,
          Flexible(child: SelectableText(value, textAlign: TextAlign.right, style: T.numS.copyWith(color: C.text))),
          IconButton(
            tooltip: 'Salin kata sandi',
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.copy, size: 18),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) toast(context, 'Kata sandi disalin', icon: LucideIcons.check);
            },
          ),
        ]),
      );
}
