import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../data.dart';
import '../main.dart';
import '../state.dart';
import '../theme.dart';
import '../visuals.dart';
import '../widgets.dart';
import 'auth.dart';
import 'face.dart';
import 'leave.dart';
import 'tasks.dart';

String _money(int v) => app.hideSalary ? 'Rp •••••••' : rp(v);

// ---------------------------------------------------------------- B12 profil

class Profile extends StatelessWidget {
  const Profile({super.key});

  Future<void> _logout(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Keluar dari HadirMetrik?',
      message: 'Kamu perlu masuk lagi dengan ID dan kata sandi. Riwayat absen tetap tersimpan.',
      action: 'Keluar',
      icon: LucideIcons.logOut,
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await Api.logout();
    } catch (_) {
      Api.token = null;
    } finally {
      await app.logout();
      if (context.mounted) resetTo(context, const Login());
    }
  }

  void _info(BuildContext context, String title, String body) => showSheet(
        context,
        (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SheetHead(title),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: Text(body, style: T.body.copyWith(height: 1.55))),
        ]),
      );

  void _password(BuildContext context) {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();
    String? err;
    var busy = false;
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHead('Ubah kata sandi', subtitle: 'Minimal 8 karakter, campur huruf dan angka'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(children: [
                Field(controller: curCtrl, label: 'Kata sandi lama', icon: LucideIcons.lock, obscure: true),
                gap12,
                Field(controller: newCtrl, label: 'Kata sandi baru', icon: LucideIcons.lockKeyhole, obscure: true),
                gap12,
                Field(controller: confCtrl, label: 'Ulangi kata sandi baru', icon: LucideIcons.lockKeyhole, obscure: true, error: err),
                gap20,
                Btn(busy ? 'Menyimpan...' : 'Simpan', busy: busy, onTap: busy ? null : () async {
                  final cur = curCtrl.text;
                  final nxt = newCtrl.text;
                  final cnf = confCtrl.text;
                  if (cur.isEmpty) {
                    setS(() => err = 'Kata sandi lama wajib diisi.');
                    return;
                  }
                  if (nxt.length < 8) {
                    setS(() => err = 'Kata sandi baru minimal 8 karakter.');
                    return;
                  }
                  if (nxt != cnf) {
                    setS(() => err = 'Konfirmasi kata sandi tidak cocok.');
                    return;
                  }
                  setS(() {
                    err = null;
                    busy = true;
                  });
                  try {
                    if (Api.isAuthenticated) {
                      await Api.changePassword(current: cur, next: nxt);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    if (context.mounted) {
                      toast(context, 'Kata sandi berhasil diperbarui.', aboveNav: true);
                    }
                  } catch (e) {
                    setS(() {
                      busy = false;
                      err = e is ApiError ? e.message : 'Gagal mengubah kata sandi.';
                    });
                  }
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _notifSettings(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final v = [
      prefs.getBool('notif_pref_0') ?? true,
      prefs.getBool('notif_pref_1') ?? true,
      prefs.getBool('notif_pref_2') ?? true,
      prefs.getBool('notif_pref_3') ?? false,
    ];
    if (!context.mounted) return;
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHead('Notifikasi'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(children: [
              for (final (i, (t, s)) in const [
                ('Pengingat absen', 'Sebelum shift mulai dan selesai'),
                ('Tugas dan revisi', 'Tugas baru, komentar, revisi'),
                ('Gaji dan pengajuan', 'Slip terbit, status izin dan cuti'),
                ('Pengumuman perusahaan', 'Info dari HR'),
              ].indexed)
                ToggleTile(t, v[i], (x) {
                  set(() => v[i] = x);
                  prefs.setBool('notif_pref_$i', x);
                }, subtitle: s),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Screen(
        inShell: true,
        header: const PageHeader('Profil'),
        children: [
          AppCard(
            child: Column(children: [
              Avatar(app.profile?.employee.initials ?? 'PK', size: 76, dot: C.accent),
              gap12,
              Text(app.profile?.employee.fullName ?? '-', style: T.h2),
              Text('${app.profile?.employee.jobTitle ?? '-'} · ${app.profile?.employee.division?.name ?? '-'}', style: T.caption),
              gap12,
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Pill(app.profile?.employee.employeeNumber ?? '-', icon: LucideIcons.idCard, tone: Tone.neutral),
                gap8,
                const Pill('Terverifikasi', icon: LucideIcons.badgeCheck),
              ]),
            ]),
          ),
          gap12,
          Row(children: [
            for (final (icon, label, page) in [
              (LucideIcons.calendarDays, 'Riwayat', const History() as Widget),
              (LucideIcons.chartLine, 'Statistik', const Stats()),
              (LucideIcons.wallet, 'Gaji', const Pay()),
            ]) ...[
              if (label != 'Riwayat') gap12,
              Expanded(
                child: AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  radius: 20,
                  onTap: () => push(context, page),
                  child: Column(children: [IconTile(icon, size: 36), gap8, Text(label, style: T.title)]),
                ),
              ),
            ],
          ]),
          const Overline('DATA WAJAH'),
          const FaceDataCard(),
          const Overline('SINKRONISASI OFFLINE'),
          const SyncCard(),
          const Overline('PERANGKAT & KERJA'),
          AppCard(
            child: Divided([
              Row(children: [
                const IconTile(LucideIcons.smartphone),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Perangkat Aktif', style: T.title), Text('Sesi terikat ke akun HadirMetrik', style: T.caption)])),
                const Pill('Terikat', icon: LucideIcons.link),
              ]),
              InfoRow('Shift', app.clockToday?.shiftName ?? app.profile?.shiftAssignment?.name ?? 'Belum diatur', icon: LucideIcons.clock),
              InfoRow('Lokasi', app.clockToday?.locationName ?? app.profile?.workLocationAssignment?.name ?? 'Belum diatur', icon: LucideIcons.mapPin),
              InfoRow('Atasan', app.profile?.manager?.fullName ?? 'Belum diatur', icon: LucideIcons.userCheck),
              InfoRow('Email', app.profile?.employee.workEmail ?? '-', icon: LucideIcons.mail),
            ]),
          ),
          const Overline('PENGATURAN'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              MenuRow(LucideIcons.keyRound, 'Ubah kata sandi', onTap: () => _password(context)),
              MenuRow(LucideIcons.bell, 'Notifikasi', subtitle: 'Pengingat, tugas, gaji', onTap: () => _notifSettings(context)),
              MenuRow(LucideIcons.languages, 'Bahasa', subtitle: 'Bahasa Indonesia', onTap: () => _info(context, 'Bahasa', 'HadirMetrik saat ini tersedia dalam Bahasa Indonesia. Bahasa lain menyusul.')),
              MenuRow(LucideIcons.lifeBuoy, 'Bantuan', onTap: () => _info(context, 'Bantuan', 'Ada kendala absen, gaji, atau pengajuan? Silakan hubungi tim HR perusahaan Anda pada jam kerja.')),
              MenuRow(LucideIcons.shieldCheck, 'Kebijakan Privasi', onTap: () => _info(context, 'Kebijakan Privasi', 'Foto wajah dan lokasi hanya diambil saat kamu absen, disimpan terenkripsi, dan hanya dipakai untuk verifikasi kehadiran. Data tidak dibagikan ke pihak lain di luar perusahaan.')),
              MenuRow(LucideIcons.logOut, 'Keluar', danger: true, onTap: () => _logout(context)),
            ]),
          ),
          gap16,
          Center(child: Text('HadirMetrik versi 1.0.0', style: T.small)),
        ],
      );
}

// ---------------------------------------------------------------- B08 gaji

class Pay extends StatefulWidget {
  const Pay({super.key});
  @override
  State<Pay> createState() => _PayState();
}

class _PayState extends State<Pay> {
  List<Payslip> slips = [];
  int i = 0;
  bool loading = false;
  Payslip? get p => slips.isNotEmpty ? slips[i.clamp(0, slips.length - 1)] : null;

  @override
  void initState() {
    super.initState();
    _loadSlips();
  }

  Future<void> _loadSlips() async {
    if (!Api.isAuthenticated) return;
    setState(() => loading = true);
    try {
      final list = await Api.getSalaryStatements();
      if (list.isNotEmpty) {
        final loaded = <Payslip>[];
        for (final item in list) {
          try {
            final detail = await Api.getSalaryStatementDetail(item.id);
            loaded.add(detail.toPayslip());
          } catch (_) {}
        }
        if (mounted) {
          setState(() {
            slips = loaded;
            i = 0;
            loading = false;
          });
          return;
        }
      } else {
        if (mounted) {
          setState(() {
            slips = [];
            loading = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  void period() => showSheet(
        context,
        (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHead('Pilih periode'),
          for (final (j, s) in slips.indexed)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(s.month, style: T.title),
              subtitle: Text(s.paid, style: T.caption),
              trailing: RadioDot(j == i),
              onTap: () {
                setState(() => i = j);
                Navigator.pop(ctx);
              },
            ),
          gap12,
        ]),
      );

  void lateSheet() {
    final lateDeductions = p?.deductions.where((d) => d.label.toLowerCase().contains('terlambat')).toList() ?? const [];
    final totalLateCut = lateDeductions.fold<int>(0, (sum, d) => sum + d.amount);
    showSheet(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        const SheetHead('Potongan keterlambatan', subtitle: 'Berdasarkan data presensi periode ini'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(children: [
            if (lateDeductions.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Tidak ada potongan keterlambatan pada periode ini.', style: T.caption),
              )
            else
              for (final d in lateDeductions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    color: C.sageSoft,
                    child: Row(children: [
                      const IconTile(LucideIcons.clock, tone: Tone.warning),
                      gap12,
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.label, style: T.title), if (d.note.isNotEmpty) Text(d.note, style: T.caption)])),
                      Text('-${rp(d.amount)}', style: T.numS.copyWith(color: C.dangerText)),
                    ]),
                  ),
                ),
            Row(children: [Expanded(child: Text('Total potongan', style: T.title)), Text(totalLateCut > 0 ? '-${rp(totalLateCut)}' : 'Rp 0', style: T.numM.copyWith(color: C.dangerText))]),
            gap20,
            Row(children: [
              Expanded(
                child: Btn('Ajukan koreksi', kind: BtnKind.light, onTap: () {
                  Navigator.pop(ctx);
                  push(context, const History());
                  toast(context, 'Pilih tanggal yang ingin dikoreksi di Riwayat Kehadiran.', aboveNav: true);
                }),
              ),
              gap12,
              Expanded(
                child: Btn('Buka Riwayat', onTap: () {
                  Navigator.pop(ctx);
                  push(context, const History());
                }),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }

  void ask() {
    var topic = 0;
    const topics = ['Potongan', 'Lembur', 'Tunjangan', 'Pajak', 'Lainnya'];
    final qCtrl = TextEditingController();
    String? err;
    var sending = false;
    showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SheetHead('Ajukan pertanyaan gaji', subtitle: 'Periode ${p?.month ?? "${bulan[app.now.month - 1]} ${app.now.year}"}'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Topik', style: T.title),
                gap8,
                ChipWrap(topics, (j) => j == topic, (j) => set(() => topic = j)),
                gap16,
                Field(
                  controller: qCtrl,
                  label: 'Pertanyaan',
                  hint: 'Tulis rincian pertanyaan mengenai slip gajimu',
                  maxLines: 4,
                  maxLength: 300,
                  error: err,
                ),
                gap12,
                Btn(sending ? 'Mengirim...' : 'Kirim ke HR', icon: LucideIcons.send, onTap: sending ? null : () async {
                  final text = qCtrl.text.trim();
                  if (text.length < 5) {
                    set(() => err = 'Pertanyaan minimal 5 karakter');
                    return;
                  }
                  set(() { sending = true; err = null; });
                  try {
                    if (Api.isAuthenticated) {
                      await Api.submitSalaryQuestion(
                        topic: topics[topic],
                        question: text,
                        periodLabel: p?.month ?? '${bulan[app.now.month - 1]} ${app.now.year}',
                      );
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, 'Pertanyaan terkirim ke HR. Biasanya dijawab dalam 1 hari kerja.', aboveNav: true);
                  } catch (e) {
                    set(() {
                      sending = false;
                      err = e is ApiError ? e.message : 'Gagal mengirim pertanyaan.';
                    });
                  }
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _lines(String title, List<PayLine> lines, int total, bool minus) => AppCard(
        child: Column(children: [
          CardTitle(title, trailing: '${minus ? '-' : '+'}${_money(total)}'),
          for (final l in lines)
            InkWell(
              onTap: l.label == 'Keterlambatan' && l.amount > 0 && i == 0 ? lateSheet : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.label, style: T.bodyM),
                      Text(l.note, style: T.small.copyWith(color: l.label == 'Keterlambatan' && i == 0 ? C.warningText : C.text3)),
                    ]),
                  ),
                  Text(app.hideSalary ? '•••••' : num0(l.amount), style: T.numS.copyWith(color: minus && l.amount > 0 ? C.dangerText : C.text)),
                  if (l.label == 'Keterlambatan' && l.amount > 0 && i == 0) const Icon(LucideIcons.chevronRight, size: 16, color: C.text3),
                ]),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (loading) {
            return const Screen(
              inShell: true,
              header: PageHeader('Gaji', back: true),
              children: [
                Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
              ],
            );
          }
          final current = p;
          if (current == null) {
            return Screen(
              inShell: true,
              header: PageHeader('Gaji', subtitle: '${app.profile?.employee.fullName ?? '-'} · ${app.profile?.employee.division?.name ?? '-'}', back: true),
              children: const [
                gap24,
                EmptyState(
                  icon: LucideIcons.wallet,
                  title: 'Belum ada slip gaji',
                  message: 'Slip gaji resmi belum diterbitkan untuk akun ini oleh HR.',
                ),
              ],
            );
          }
          final prev = i + 1 < slips.length ? slips[i + 1] : null;
          final diff = prev == null ? 0 : current.net - prev.net;
          final tunj = current.earnings.where((e) => e.label.startsWith('Tunjangan')).fold(0, (a, b) => a + b.amount);
          final pokok = current.earnings.isNotEmpty ? current.earnings.first.amount : 0;
          final extra = current.gross - pokok - tunj;
          return Screen(
            inShell: true,
            header: PageHeader('Gaji', subtitle: '${app.profile?.employee.fullName ?? '-'} · ${app.profile?.employee.division?.name ?? '-'}', back: true, actions: [
              CircleBtn(LucideIcons.circleQuestionMark, tooltip: 'Cara perhitungan gaji', onTap: () => _howTo(context)),
            ]),
            children: [
              Row(children: [
                Expanded(child: PickerBox(value: current.month, icon: LucideIcons.calendar, onTap: period)),
                gap12,
                current.final_ ? const Pill('Final', icon: LucideIcons.circleCheck) : const Pill('Estimasi berjalan', icon: LucideIcons.hourglass, tone: Tone.warning),
              ]),
              gap12,
              AppCard(
                color: C.primary,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(current.final_ ? 'Take-home pay' : 'Estimasi take-home pay', style: T.caption.copyWith(color: Colors.white70)),
                    const Spacer(),
                    CircleBtn(app.hideSalary ? LucideIcons.eyeOff : LucideIcons.eye, size: 36, bg: Colors.white.withValues(alpha: .14), fg: Colors.white, tooltip: app.hideSalary ? 'Tampilkan gaji' : 'Sembunyikan gaji', onTap: app.toggleSalary),
                  ]),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Text(_money(current.net), key: ValueKey('${app.hideSalary}$i'), style: T.numXL.copyWith(color: Colors.white)),
                  ),
                  gap8,
                  if (prev != null && !app.hideSalary)
                    Row(children: [
                      Icon(diff >= 0 ? LucideIcons.trendingUp : LucideIcons.trendingDown, size: 14, color: C.mid),
                      gap4,
                      Text('${diff >= 0 ? 'Naik' : 'Turun'} ${rp(diff.abs())} dari ${prev.month.split(' ').first}', style: T.small.copyWith(color: C.mid)),
                    ]),
                  gap4,
                  Text(current.paid, style: T.small.copyWith(color: Colors.white70)),
                ]),
              ),
              const Overline('KOMPOSISI GAJI'),
              AppCard(
                child: Column(children: [
                  CardTitle('Bruto', trailing: _money(current.gross)),
                  StackBar([(current.gross > 0 ? (pokok / current.gross).clamp(0.0, 1.0) : 0.0, C.primary), (current.gross > 0 ? (tunj / current.gross).clamp(0.0, 1.0) : 0.0, C.mid), (current.gross > 0 ? (extra / current.gross).clamp(0.0, 1.0) : 0.0, C.warning)], height: 10),
                  gap12,
                  for (final (l, v, c) in [('Gaji Pokok', pokok, C.primary), ('Tunjangan', tunj, C.mid), ('Lembur & Bonus', extra, C.warning)])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                        gap8,
                        Expanded(child: Text(l, style: T.body)),
                        Text(_money(v), style: T.numS),
                      ]),
                    ),
                  const Divider(height: 20),
                  Row(children: [Expanded(child: Text('Potongan', style: T.body)), Text('-${_money(current.cut)}', style: T.numS.copyWith(color: C.dangerText))]),
                ]),
              ),
              gap12,
              _lines('Pendapatan', current.earnings, current.gross, false),
              gap12,
              _lines('Potongan', current.deductions, current.cut, true),
              gap12,
              AppCard(
                color: C.accentSubtle,
                child: Row(children: [
                  Expanded(child: Text('Take-home pay', style: T.h3.copyWith(color: C.accent))),
                  Text(_money(current.net), style: T.numM.copyWith(color: C.accent)),
                ]),
              ),
              gap12,
              Btn('Cara perhitungan gaji', kind: BtnKind.light, icon: LucideIcons.calculator, height: 48, onTap: () => _howTo(context)),
              if (slips.length > 1) ...[
                const Overline('RIWAYAT SLIP'),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Divided([
                    for (final s in slips.skip(1))
                      InkWell(
                        onTap: () => push(context, Slip(s), root: true),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            const IconTile(LucideIcons.receiptText),
                            gap12,
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s.month, style: T.title), Text(s.paid, style: T.small)])),
                            Text(_money(s.net), style: T.numS),
                            const Icon(LucideIcons.chevronRight, size: 16, color: C.text3),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ],
              gap16,
              Btn('Ajukan pertanyaan gaji', kind: BtnKind.soft, icon: LucideIcons.messageCircleQuestionMark, onTap: ask),
            ],
          );
        },
      );

  void _howTo(BuildContext context) => showSheet(
        context,
        (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SheetHead('Cara perhitungan gaji'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(children: [
              for (final (n, t, d) in const [
                ('1', 'Pendapatan', 'Gaji pokok ditambah tunjangan transport dan makan per hari hadir, lembur per jam, lalu bonus.'),
                ('2', 'Potongan', 'BPJS dan PPh 21 sesuai aturan, ditambah Rp 25.000 untuk tiap keterlambatan di atas 5 menit.'),
                ('3', 'Take-home', 'Pendapatan dikurangi potongan. Estimasi berubah setiap hari sampai slip final terbit.'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(radius: 13, backgroundColor: C.bg, child: Text(n, style: T.small.copyWith(color: C.primary, fontWeight: FontWeight.w700))),
                    gap12,
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: T.title), Text(d, style: T.body)])),
                  ]),
                ),
            ]),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- B09 slip

class Slip extends StatelessWidget {
  const Slip(this.p, {super.key});
  final Payslip p;

  @override
  Widget build(BuildContext context) {
    Widget line(String l, int v, {bool minus = false, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(l, style: bold ? T.title : T.body)),
            Text('${minus && v > 0 ? '-' : ''}${num0(v)}', style: T.numS.copyWith(fontWeight: bold ? FontWeight.w800 : null, color: minus && bold ? C.dangerText : C.text)),
          ]),
        );
    final paidDay = p.paid.replaceFirst('Dibayar ', '');
    String buildSlipText() {
      final buf = StringBuffer()
        ..writeln('SLIP GAJI — HadirMetrik')
        ..writeln('Periode : ${p.month}')
        ..writeln('Nama    : ${app.profile?.employee.fullName ?? "-"} (${app.profile?.employee.employeeNumber ?? "-"})')
        ..writeln('----------------------------------------')
        ..writeln('PENDAPATAN:');
      for (final l in p.earnings) {
        buf.writeln('  + ${l.label}: ${rp(l.amount)}');
      }
      buf
        ..writeln('  Total Pendapatan: ${rp(p.gross)}')
        ..writeln('')
        ..writeln('POTONGAN:');
      for (final l in p.deductions) {
        buf.writeln('  - ${l.label}: ${rp(l.amount)}');
      }
      buf
        ..writeln('  Total Potongan: ${rp(p.cut)}')
        ..writeln('========================================')
        ..writeln('TAKE-HOME PAY: ${rp(p.net)}');
      return buf.toString();
    }

    Future<void> exportSlip(String actionLabel) async {
      var text = buildSlipText();
      final matchedStmt = app.salaryStatements.where((s) => s.period == p.month).firstOrNull;
      if (Api.isAuthenticated && matchedStmt != null) {
        try {
          final res = await Api.exportSalaryStatement(matchedStmt.id);
          if (res['text'] is String && (res['text'] as String).isNotEmpty) {
            text = res['text'] as String;
          }
        } catch (_) {}
      }
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        toast(context, '$actionLabel — Ringkasan slip gaji ${p.month} disalin ke clipboard.', icon: LucideIcons.copy);
      }
    }

    return Screen(
      header: const TopBar('Slip Gaji'),
      bottom: BottomActions([
        Btn('Bagikan', kind: BtnKind.light, icon: LucideIcons.share2, onTap: () => exportSlip('Siap dibagikan')),
        Btn('Salin Slip', icon: LucideIcons.download, onTap: () => exportSlip('Slip diunduh')),
      ]),
      children: [
        gap8,
        AppCard(
          radius: 16,
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Logo(size: 36),
              gap12,
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('HadirMetrik', style: T.title), Text('Slip Gaji Resmi Karyawan', style: T.small)])),
            ]),
            const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(thickness: 1.5, color: C.text)),
            Row(children: [
              Expanded(child: Text('SLIP GAJI ${p.month}', style: T.h3)),
              p.final_ ? const Pill('Dibayar', icon: LucideIcons.circleCheck) : const Pill('Estimasi', tone: Tone.warning),
            ]),
            gap12,
            for (final (k, v) in [
              ('Nama', app.profile?.employee.fullName ?? '-'),
              ('ID karyawan', app.profile?.employee.employeeNumber ?? '-'),
              ('Jabatan', '${app.profile?.employee.jobTitle ?? '-'}, ${app.profile?.employee.division?.name ?? '-'}'),
              ('Periode', p.month),
              ('Dibayar', paidDay),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [Text(k, style: T.caption), gap12, Expanded(child: Text(v, textAlign: TextAlign.right, style: T.bodyM))]),
              ),
            const Overline('PENDAPATAN', padding: EdgeInsets.fromLTRB(0, 18, 0, 6)),
            for (final l in p.earnings) line(l.label, l.amount),
            const Divider(),
            line('Total pendapatan', p.gross, bold: true),
            const Overline('POTONGAN', padding: EdgeInsets.fromLTRB(0, 18, 0, 6)),
            for (final l in p.deductions) line(l.label, l.amount, minus: true),
            const Divider(),
            line('Total potongan', p.cut, minus: true, bold: true),
            gap16,
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.accentSubtle, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Gaji bersih', style: T.caption.copyWith(color: C.accent)),
                Text(rp(p.net), style: T.numL.copyWith(color: C.accent)),
                gap4,
                Text(terbilang(p.net), style: T.small.copyWith(fontStyle: FontStyle.italic, color: C.accent)),
              ]),
            ),
            gap12,
            Text('Slip gaji resmi atas nama ${app.profile?.employee.fullName ?? 'Karyawan'}', style: T.caption),
            gap16,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(LucideIcons.shieldCheck, color: C.accent, size: 20),
                gap8,
                Expanded(child: Text('Terverifikasi digital oleh HR. Slip ini sah tanpa tanda tangan basah.', style: T.small)),
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- B04 riwayat

class History extends StatefulWidget {
  const History({super.key});
  @override
  State<History> createState() => _HistoryState();
}

class _HistoryState extends State<History> {
  int filter = 0;
  late int year = app.now.year;
  late int month = app.now.month;
  List<AttDay>? serverDays;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (!Api.isAuthenticated) return;
    setState(() => loading = true);
    try {
      final res = await Api.getHistory(month: '$year-${month.toString().padLeft(2, '0')}');
      final list = res['days'];
      if (list is List && mounted) {
        setState(() {
          serverDays = list
              .where((item) => item['status'] != 'libur' && item['status'] != 'belum' && item['status'] != 'belum_terdaftar')
              .map((item) => AttDay.fromJson(item as Map<String, dynamic>))
              .toList();
          loading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  bool isToday(AttDay d) => d.month == app.now.month && d.day == app.now.day && (d.year == null || d.year == app.now.year);

  AttDay? get today => app.clockIn == null
      ? null
      : AttDay(
          app.now.day,
          app.lateMinutes(app.clockIn!) > 0 ? Att.terlambat : Att.hadir,
          year: app.now.year,
          month: app.now.month,
          inT: hm(app.clockIn!),
          outT: app.clockOut == null ? null : hm(app.clockOut!),
          lateMin: app.lateMinutes(app.clockIn!).clamp(0, 999),
        );

  List<AttDay> get days {
    if (serverDays != null) return serverDays!;
    return [?today];
  }

  void daySheet(AttDay d) => showSheet(
        context,
        (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SheetHead(tanggal(d.date), subtitle: d.status == Att.cuti ? 'Cuti disetujui' : (app.clockToday?.shiftName ?? 'Shift Reguler 08.00 - 17.00')),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
              if (d.status == Att.cuti)
                Banner2('Kamu izin/cuti di tanggal ini', body: d.note ?? 'Pengajuan telah disetujui.', tone: Tone.info, icon: LucideIcons.plane)
              else ...[
                Row(children: [
                  for (final (l, v) in [('Clock-In', d.inT ?? '--.--'), ('Clock-Out', d.outT ?? 'sekarang'), ('Durasi', d.outT == null ? dur(app.worked) : dur(d.worked))]) ...[
                    if (l != 'Clock-In') gap8,
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: C.sageSoft, borderRadius: BorderRadius.circular(16)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.small), Text(v, style: T.numS)]),
                      ),
                    ),
                  ],
                ]),
                gap12,
                MapBox(
                  height: 140,
                  latitude: d.latitude,
                  longitude: d.longitude,
                  fence: d.latitude == null,
                  interactive: false,
                  zoom: 16.0,
                  geoPins: [
                    if (d.latitude != null && d.longitude != null)
                      GeoPin(d.latitude!, d.longitude!, d.lateMin > 0 ? C.warning : C.accent, size: 15),
                  ],
                ),
                gap12,
                Wrap(spacing: 8, runSpacing: 8, children: const [
                  Pill('Wajah cocok', icon: LucideIcons.scanFace),
                  Pill('Lokasi asli', icon: LucideIcons.mapPin),
                  Pill('Perangkat terikat', icon: LucideIcons.smartphone),
                  Pill('Liveness OK', icon: LucideIcons.eye),
                ]),
                if (d.note != null) ...[gap12, Banner2('Catatan', body: d.note, tone: Tone.neutral, icon: LucideIcons.stickyNote)],
                if (d.lateMin > 0) ...[gap12, Banner2('Terlambat ${d.lateMin} menit', body: 'Tercatat melewati batas toleransi jam masuk shift.', tone: Tone.warning, icon: LucideIcons.clock)],
                if (d.overtime > 0) ...[gap12, Banner2('Lembur ${d.overtime} jam', body: 'Lembur tercatat dan disetujui.', tone: Tone.info, icon: LucideIcons.timer)],
                gap16,
                Btn('Ajukan Koreksi Kehadiran', kind: BtnKind.soft, icon: LucideIcons.pencil, onTap: () {
                  Navigator.pop(ctx);
                  final reasonCtrl = TextEditingController();
                  String? corrErr;
                  var busy = false;
                  final dateIso = '$year-${month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                  showSheet(
                    context,
                    (sctx) => StatefulBuilder(
                      builder: (sctx, setS) => Padding(
                        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sctx).bottom),
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SheetHead('Koreksi Kehadiran', subtitle: '${d.day} ${bulan[month - 1]} $year'),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Field(
                                controller: reasonCtrl,
                                label: 'Alasan koreksi',
                                hint: 'Jelaskan jam masuk/pulang yang benar dan kendalanya (min. 10 karakter)',
                                maxLines: 3,
                                error: corrErr,
                              ),
                              gap16,
                              Btn(busy ? 'Mengirim...' : 'Kirim Koreksi ke HR', icon: LucideIcons.send, onTap: busy ? null : () async {
                                final rText = reasonCtrl.text.trim();
                                if (rText.length < 10) {
                                  setS(() => corrErr = 'Alasan minimal 10 karakter');
                                  return;
                                }
                                setS(() { busy = true; corrErr = null; });
                                try {
                                  await Api.createAdministrativeRequest({
                                    'type': 'izin',
                                    'start_date': dateIso,
                                    'end_date': dateIso,
                                    'duration_type': 'full_day',
                                    'reason': '[Koreksi Kehadiran $dateIso] $rText',
                                  });
                                  await app.fetchRequests();
                                  if (!sctx.mounted) return;
                                  Navigator.pop(sctx);
                                  toast(context, 'Koreksi kehadiran terkirim ke HR.', aboveNav: true);
                                } catch (e) {
                                  setS(() {
                                    busy = false;
                                    corrErr = e is ApiError ? e.message : 'Gagal mengirim koreksi.';
                                  });
                                }
                              }),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  );
                }),
              ],
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final all = days;
          final shown = switch (filter) { 1 => all.where((d) => d.status == Att.hadir), 2 => all.where((d) => d.status == Att.terlambat), 3 => all.where((d) => d.status == Att.cuti), _ => all }.toList();
          final count = {for (final a in Att.values) a: all.where((d) => d.status == a).length};
          final total = all.fold(Duration.zero, (a, d) => a + (isToday(d) ? app.worked : d.worked));
          return Screen(
            inShell: true,
            header: PageHeader('Riwayat Kehadiran', subtitle: '${bulan[month - 1]} $year', back: true),
            children: [
              AppCard(
                child: Column(children: [
                  Row(children: [
                    CircleBtn(LucideIcons.chevronLeft, size: 40, bg: C.sageSoft, tooltip: 'Bulan sebelumnya', onTap: () {
                      setState(() {
                        if (month == 1) {
                          month = 12;
                          year--;
                        } else {
                          month--;
                        }
                      });
                      _loadHistory();
                    }),
                    Expanded(child: Text('${bulan[month - 1]} $year', textAlign: TextAlign.center, style: T.h3)),
                    CircleBtn(LucideIcons.chevronRight, size: 40, bg: C.sageSoft, tooltip: 'Bulan berikutnya', onTap: () {
                      setState(() {
                        if (month == 12) {
                          month = 1;
                          year++;
                        } else {
                          month++;
                        }
                      });
                      _loadHistory();
                    }),
                  ]),
                  gap12,
                  MonthGrid(
                    year: year,
                    month: month,
                    today: (month == app.now.month && year == app.now.year) ? app.now.day : null,
                    dots: {for (final d in all) d.day: d.status.dot},
                    onTap: (day) {
                      final d = all.where((x) => x.day == day).firstOrNull;
                      if (d != null) daySheet(d);
                    },
                  ),
                  gap8,
                  Legend([for (final a in [Att.hadir, Att.terlambat, Att.absen, Att.cuti]) (a.label, a.dot)]),
                ]),
              ),
              const Overline('RINGKASAN'),
              AppCard(
                child: Column(children: [
                  Row(children: [
                    for (final a in [Att.hadir, Att.terlambat, Att.absen, Att.cuti])
                      Expanded(
                        child: Column(children: [
                          Text('${count[a]}', style: T.numL.copyWith(color: a.tone.fg)),
                          Text(a.label, style: T.small),
                        ]),
                      ),
                  ]),
                  const Divider(height: 24),
                  Row(children: [
                    const Icon(LucideIcons.timer, size: 16, color: C.primary),
                    gap8,
                    Expanded(child: Text('Total jam kerja', style: T.body)),
                    Text('${total.inHours} j ${total.inMinutes.remainder(60).toString().padLeft(2, '0')} m', style: T.numS),
                  ]),
                ]),
              ),
              gap16,
              ChipBar(const ['Semua', 'Hadir', 'Terlambat', 'Cuti'], filter, (i) => setState(() => filter = i)),
              gap12,
              for (final d in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    radius: 20,
                    onTap: () => daySheet(d),
                    child: Row(children: [
                      Container(
                        width: 48,
                        height: 52,
                        decoration: BoxDecoration(color: isToday(d) ? C.primary : C.sageSoft, borderRadius: BorderRadius.circular(14)),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(d.day.toString().padLeft(2, '0'), style: T.numS.copyWith(color: isToday(d) ? Colors.white : C.text)),
                          Text(hariPendek[d.date.weekday - 1], style: T.small.copyWith(color: isToday(d) ? Colors.white70 : C.text3)),
                        ]),
                      ),
                      gap12,
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.status == Att.cuti ? 'Cuti Tahunan' : '${d.inT} → ${d.outT ?? 'sekarang'}', style: T.title),
                          Text(d.status == Att.cuti ? 'Disetujui' : (isToday(d) && d.outT == null ? 'Sedang bekerja · ${dur(app.worked)}' : dur(d.worked)), style: T.caption),
                        ]),
                      ),
                      Pill(d.status.label, icon: d.status.icon, tone: d.status.tone),
                    ]),
                  ),
                ),
              if (shown.isEmpty) EmptyState(icon: LucideIcons.calendarX, title: 'Tidak ada data', message: 'Belum ada data ${['', 'hadir', 'terlambat', 'cuti'][filter]} pada ${bulan[month - 1]} $year.'),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------- B05 statistik

class Stats extends StatefulWidget {
  const Stats({super.key});
  @override
  State<Stats> createState() => _StatsState();
}

class _StatsState extends State<Stats> {
  int range = 1;

  @override
  void initState() {
    super.initState();
    app.fetchAttendanceStats(range: 'month');
  }

  void scoreSheet() {
    final stats = app.attendanceStats;
    final comps = stats != null && stats.components.isNotEmpty
        ? [for (final c in stats.components) (c.label, c.score, c.max, c.note)]
        : const <(String, int, int, String)>[];
    final total = stats?.score ?? (app.attendanceSummary?.score ?? 0);
    showSheet(
        context,
        (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHead('Rincian skor disiplin', subtitle: 'Dihitung ulang setiap hari pukul 00.00'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(children: [
              for (final (l, v, m, s) in comps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text(l, style: T.title)), Text('$v/$m', style: T.numS)]),
                    gap4,
                    Bar(m > 0 ? (v / m).clamp(0.0, 1.0) : 0.0, color: v == m ? C.accent : C.warning),
                    gap4,
                    Text(s, style: T.small),
                  ]),
                ),
              const Divider(),
              Row(children: [Expanded(child: Text('Total', style: T.h3)), Text('$total/100', style: T.numM.copyWith(color: C.primary))]),
            ]),
          ),
        ]),
      );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final stats = app.attendanceStats;
    final score = stats?.score ?? (app.attendanceSummary?.score ?? 0);
    final scoreRatio = (score / 100.0).clamp(0.0, 1.0);
    final scoreLabel = score >= 90 ? 'Sangat disiplin' : (score >= 75 ? 'Cukup disiplin' : (score > 0 ? 'Perlu ditingkatkan' : 'Belum ada data'));
    final insights = stats?.insights ?? const [];
    final badges = stats?.badges ?? const [];

    final hours = (stats != null && stats.dailyHours.length == 5)
        ? stats.dailyHours
        : const [0.0, 0.0, 0.0, 0.0, 0.0];
    final activeHourDays = hours.where((h) => h > 0).toList();
    final avgDailyHours = activeHourDays.isEmpty ? 0.0 : activeHourDays.reduce((a, b) => a + b) / activeHourDays.length;
    final maxHour = hours.reduce((a, b) => a > b ? a : b);

    final lateValues = (stats != null && stats.weeklyLateMinutes.isNotEmpty)
        ? stats.weeklyLateMinutes
        : const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    final lateLabels = (stats != null && stats.weeklyLateLabels.length == lateValues.length)
        ? stats.weeklyLateLabels
        : const ['M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M7', 'M8'];
    final maxLate = lateValues.reduce((a, b) => a > b ? a : b);
    final chartMax = maxLate <= 10 ? 50.0 : ((maxLate / 10).ceil() * 10.0);

    final avgIn = stats?.avgClockIn ?? app.attendanceSummary?.avgClockIn ?? '--.--';
    final avgOut = stats?.avgClockOut ?? '--.--';

    return Screen(
      inShell: true,
      header: Column(children: [
        const PageHeader('Statistik Saya', back: true),
        Padding(
          padding: pagePad,
          child: Segmented(const ['Minggu ini', 'Bulan ini', '3 Bulan'], range, (i) {
            setState(() => range = i);
            final rStr = switch (i) { 0 => 'week', 2 => '3month', _ => 'month' };
            app.fetchAttendanceStats(range: rStr);
          }),
        ),
        gap8,
      ]),
      children: [
        gap8,
        AppCard(
          onTap: scoreSheet,
          child: Row(children: [
            Ring(scoreRatio, size: 108, child: Column(mainAxisSize: MainAxisSize.min, children: [Text('$score', style: T.numXL.copyWith(color: C.primary)), Text('dari 100', style: T.small)])),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Skor disiplin', style: T.caption),
                Text(scoreLabel, style: T.h2),
                gap4,
                const Pill('Skor aktual', icon: LucideIcons.trendingUp),
                gap8,
                Text('Ketuk untuk lihat rincian', style: T.small.copyWith(color: C.primary)),
              ]),
            ),
          ]),
        ),
        const Overline('TREN KETERLAMBATAN'),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Menit terlambat per minggu', style: T.title), Text('8 minggu terakhir', style: T.small)])),
              Pill(maxLate == 0 ? 'Nol terlambat' : 'Terkendali', icon: LucideIcons.trendingDown),
            ]),
            gap16,
            LineChart(
              series: [Series(lateValues, C.primary)],
              count: lateValues.length,
              labels: lateLabels,
              max: chartMax,
              yTicks: [0, chartMax / 2, chartMax],
            ),
          ]),
        ),
        gap12,
        Row(children: [
          for (final (l, v, icon) in [('Rata-rata masuk', avgIn, LucideIcons.logIn), ('Rata-rata pulang', avgOut, LucideIcons.logOut)]) ...[
            if (l != 'Rata-rata masuk') gap12,
            Expanded(
              child: AppCard(
                radius: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 18, color: C.primary), gap8, Text(l, style: T.small), Text(v, style: T.numL)]),
              ),
            ),
          ],
        ]),
        const Overline('JAM KERJA PER HARI'),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text('Rata-rata ${avgDailyHours.toStringAsFixed(1).replaceAll('.', ',')} jam', style: T.title)), Text('Target 8 jam', style: T.small)]),
            gap12,
            Bars(hours, const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum'], highlight: maxHour > 0 ? hours.indexOf(maxHour) : null, valueLabels: [for (final h in hours) h.toStringAsFixed(1).replaceAll('.', ',')], height: 110, key: ValueKey(range)),
          ]),
        ),
        const Overline('PENCAPAIAN'),
        if (badges.isNotEmpty)
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: .95,
            children: [
              for (final b in badges)
                AppCard(
                  padding: const EdgeInsets.all(10),
                  radius: 20,
                  color: b.earned ? Colors.white : C.sageSoft,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconTile(b.earned ? LucideIcons.award : LucideIcons.lock, tone: b.earned ? Tone.insight : Tone.neutral, round: true),
                    gap8,
                    Text(b.label, textAlign: TextAlign.center, maxLines: 2, style: T.small.copyWith(color: b.earned ? C.text : C.text3, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ],
          )
        else
          AppCard(
            color: C.sageSoft,
            child: Text('Lencana pencapaian akan muncul setelah ada data kehadiran.', style: T.caption),
          ),
        const Overline('INSIGHT & SARAN'),
        AppCard(
          color: C.insightSubtle,
          child: Column(children: [
            if (insights.isNotEmpty)
              for (final ins in insights)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(LucideIcons.sparkles, size: 18, color: C.insight),
                    gap12,
                    Expanded(child: Text(ins.text, style: T.body.copyWith(color: C.insightText))),
                  ]),
                )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(LucideIcons.sparkles, size: 18, color: C.insight),
                  gap12,
                  Expanded(child: Text('Belum ada insight. Data analisis akan muncul otomatis setelah kamu melakukan absensi.', style: T.body.copyWith(color: C.insightText))),
                ]),
              ),
          ]),
        ),
      ],
    );
        },
      );
}

// ---------------------------------------------------------------- B11 notifikasi

class Notifs extends StatefulWidget {
  const Notifs({super.key});
  @override
  State<Notifs> createState() => _NotifsState();
}

class _NotifsState extends State<Notifs> {
  int filter = 0;
  static const filters = ['Semua', 'Absensi', 'Tugas', 'Gaji', 'Pengajuan'];

  void open(Notif n) {
    if (n.id != null && Api.isAuthenticated) {
      Api.markNotificationRead(n.id!);
    }
    n.read = true;
    app.touch();
    switch (n.cat) {
      case NCat.tugas:
        if (app.tasks.length > 1) {
          push(context, TaskDetail(app.tasks[1]), root: true);
        }
      case NCat.revisi:
        if (app.tasks.length > 3) {
          push(context, TaskDetail(app.tasks[3]), root: true);
        }
      case NCat.gaji:
        push(context, const Pay(), root: true);
      case NCat.pengajuan:
        leaveTab.value = 1;
        Shell.go(3);
      case NCat.absensi || NCat.pengingat:
        push(context, const History());
      case NCat.keamanan || NCat.info:
        showSheet(
          context,
          (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SheetHead(n.title, subtitle: '${n.group == 'HARI INI' ? 'Hari ini' : 'Kemarin'}, ${n.time}'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.body, style: T.body),
                gap20,
                Btn('Mengerti', onTap: () => Navigator.pop(ctx)),
              ]),
            ),
          ]),
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final list = app.notifList.where((n) => filter == 0 || n.cat.filter == filters[filter]).toList();
          return Screen(
            inShell: true,
            header: Column(children: [
              PageHeader('Notifikasi', subtitle: app.unread == 0 ? 'Semua sudah dibaca' : '${app.unread} belum dibaca', back: true),
              ChipBar(filters, filter, (i) => setState(() => filter = i), padding: pagePad),
              gap4,
            ]),
            children: [
              Row(children: [
                Expanded(child: Text('${list.where((n) => !n.read).length} belum dibaca', style: T.caption)),
                TextButton(
                  onPressed: app.unread == 0
                      ? null
                      : () {
                          final before = app.markAllRead();
                          toast(context, 'Semua notifikasi ditandai dibaca', action: 'Batalkan', onAction: () => app.restoreRead(before), aboveNav: true);
                        },
                  child: const Text('Tandai semua dibaca'),
                ),
              ]),
              if (list.isEmpty) const EmptyState(icon: LucideIcons.bellOff, title: 'Belum ada notifikasi', message: 'Notifikasi untuk kategori ini akan muncul di sini.'),
              for (final g in ['HARI INI', 'KEMARIN', 'SEBELUMNYA'])
                if (list.any((n) => n.group == g)) ...[
                  Overline(g, padding: const EdgeInsets.fromLTRB(4, 8, 4, 8)),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Column(children: [
                      for (final n in list.where((n) => n.group == g))
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => open(n),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: n.read ? null : C.accentSubtle.withValues(alpha: .6), borderRadius: BorderRadius.circular(18)),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              IconTile(n.cat.icon, tone: n.cat.tone, round: true),
                              gap12,
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(child: Text(n.title, style: T.title.copyWith(fontWeight: n.read ? FontWeight.w600 : FontWeight.w800))),
                                    Text(n.time, style: T.small),
                                  ]),
                                  gap4,
                                  Text(n.body, style: T.caption),
                                ]),
                              ),
                              if (!n.read) Container(width: 8, height: 8, margin: const EdgeInsets.only(left: 8, top: 6), decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle)),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                ],
            ],
          );
        },
      );
}
