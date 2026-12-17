<?php

namespace App\Modules\Attendance\Application\Report;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * Builds the employee's attendance picture from real rows: clock records,
 * the active shift / work location assignment, and approved leave requests.
 *
 * Reads other modules' tables through the query builder only, so no
 * Infrastructure class crosses a module boundary.
 */
final class AttendanceReport
{
    public const TZ = 'Asia/Jakarta';
    public const GRACE_MINUTES = 5;

    /**
     * @return array{employee: ?object, shift: ?array<string, mixed>, location: ?array<string, mixed>, since: CarbonImmutable}
     */
    public function context(int $userId): array
    {
        $employee = DB::table('employees')->where('user_id', $userId)->first();
        $today = $this->today()->toDateString();

        $shift = null;
        $location = null;

        if ($employee !== null) {
            $row = DB::table('employee_shift_assignments as a')
                ->join('shifts as s', 's.id', '=', 'a.shift_id')
                ->where('a.employee_id', $employee->id)
                ->where('a.effective_from', '<=', $today)
                ->where(fn ($q) => $q->whereNull('a.effective_to')->orWhere('a.effective_to', '>=', $today))
                ->orderByDesc('a.effective_from')->orderByDesc('a.id')
                ->first(['s.id', 's.name', 's.start_time', 's.end_time', 's.is_overnight', 's.timezone']);

            if ($row !== null) {
                $shift = [
                    'id' => (int) $row->id,
                    'name' => $row->name,
                    'start_time' => substr((string) $row->start_time, 0, 5),
                    'end_time' => substr((string) $row->end_time, 0, 5),
                    'is_overnight' => (bool) $row->is_overnight,
                    'timezone' => $row->timezone ?: self::TZ,
                ];
            }

            $loc = DB::table('employee_work_location_assignments as a')
                ->join('work_locations as w', 'w.id', '=', 'a.work_location_id')
                ->where('a.employee_id', $employee->id)
                ->where('a.effective_from', '<=', $today)
                ->where(fn ($q) => $q->whereNull('a.effective_to')->orWhere('a.effective_to', '>=', $today))
                ->orderByDesc('a.effective_from')->orderByDesc('a.id')
                ->first(['w.id', 'w.name', 'w.address', 'w.latitude', 'w.longitude', 'w.geofence_radius_m']);

            if ($loc !== null) {
                $location = [
                    'id' => (int) $loc->id,
                    'name' => $loc->name,
                    'address' => $loc->address,
                    'latitude' => (float) $loc->latitude,
                    'longitude' => (float) $loc->longitude,
                    'radius_m' => (int) $loc->geofence_radius_m,
                ];
            }
        }

        // Days before the account existed must never count as "absen".
        $user = DB::table('users')->where('id', $userId)->first(['created_at']);
        $since = CarbonImmutable::parse($user?->created_at ?? 'now', 'UTC')->setTimezone(self::TZ)->startOfDay();
        if ($employee?->employment_start) {
            $start = CarbonImmutable::parse($employee->employment_start, self::TZ)->startOfDay();
            if ($start->greaterThan($since)) {
                $since = $start;
            }
        }

        return ['employee' => $employee, 'shift' => $shift, 'location' => $location, 'since' => $since];
    }

    public function today(): CarbonImmutable
    {
        return CarbonImmutable::now(self::TZ)->startOfDay();
    }

    /**
     * Minutes after shift start (minus nothing; grace is applied by callers).
     */
    public function lateMinutes(CarbonImmutable $clockInLocal, ?array $shift): int
    {
        if ($shift === null) {
            return 0;
        }
        [$h, $m] = array_map('intval', explode(':', $shift['start_time']));
        $start = $clockInLocal->setTime($h, $m);
        $diff = (int) floor(($clockInLocal->getTimestamp() - $start->getTimestamp()) / 60);

        return max(0, $diff);
    }

    /**
     * Haversine distance in metres.
     */
    public static function distance(float $lat1, float $lng1, float $lat2, float $lng2): int
    {
        $r = 6371000;
        $dLat = deg2rad($lat2 - $lat1);
        $dLng = deg2rad($lng2 - $lng1);
        $a = sin($dLat / 2) ** 2 + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLng / 2) ** 2;

        return (int) round($r * 2 * atan2(sqrt($a), sqrt(1 - $a)));
    }

    /**
     * Per-day status between two local dates (inclusive), newest first.
     *
     * @return list<array<string, mixed>>
     */
    public function days(int $userId, CarbonImmutable $from, CarbonImmutable $to, ?array $ctx = null): array
    {
        $ctx ??= $this->context($userId);
        $shift = $ctx['shift'];
        $today = $this->today();
        if ($to->greaterThan($today)) {
            $to = $today;
        }
        if ($from->greaterThan($to)) {
            return [];
        }

        $records = DB::table('clock_records')
            ->where('user_id', $userId)
            ->whereBetween('date', [$from->subDay()->toDateString(), $to->addDay()->toDateString()])
            ->get()
            ->keyBy(fn ($r) => substr((string) $r->date, 0, 10));

        $leaves = [];
        if ($ctx['employee'] !== null) {
            $leaves = DB::table('administrative_requests')
                ->where('employee_id', $ctx['employee']->id)
                ->where('status', 'approved')
                ->whereIn('request_type', ['cuti', 'izin'])
                ->where('start_date', '<=', $to->toDateString())
                ->where('end_date', '>=', $from->toDateString())
                ->get(['id', 'request_type', 'category', 'start_date', 'end_date', 'reason'])
                ->all();
        }

        $overtime = [];
        if ($ctx['employee'] !== null) {
            $overtime = DB::table('administrative_requests')
                ->where('employee_id', $ctx['employee']->id)
                ->where('status', 'approved')
                ->where('request_type', 'lembur')
                ->whereBetween('overtime_date', [$from->toDateString(), $to->toDateString()])
                ->pluck('overtime_hours', 'overtime_date')
                ->all();
        }

        $out = [];
        for ($d = $to; $d->greaterThanOrEqualTo($from); $d = $d->subDay()) {
            $key = $d->toDateString();
            $rec = $records->get($key);
            $row = [
                'id' => $rec?->id,
                'date' => $key,
                'status' => 'absen',
                'clock_in' => null,
                'clock_out' => null,
                'late_minutes' => 0,
                'worked_minutes' => 0,
                'distance_m' => $rec?->distance_m,
                'inside_area' => $rec?->inside_area === null ? null : (bool) $rec->inside_area,
                'latitude' => $rec?->latitude !== null ? (float) $rec->latitude : null,
                'longitude' => $rec?->longitude !== null ? (float) $rec->longitude : null,
                'overtime_hours' => isset($overtime[$key]) ? (float) $overtime[$key] : 0,
                'leave' => null,
            ];

            foreach ($leaves as $leave) {
                if ($key >= substr((string) $leave->start_date, 0, 10) && $key <= substr((string) $leave->end_date, 0, 10)) {
                    $row['leave'] = [
                        'id' => $leave->id,
                        'type' => $leave->request_type,
                        'category' => $leave->category,
                        'reason' => $leave->reason,
                    ];
                    break;
                }
            }

            if ($rec !== null && $rec->clock_in !== null) {
                $in = CarbonImmutable::parse($rec->clock_in, 'UTC')->setTimezone(self::TZ);
                $outT = $rec->clock_out ? CarbonImmutable::parse($rec->clock_out, 'UTC')->setTimezone(self::TZ) : null;
                $late = (int) ($rec->late_minutes ?? 0) ?: $this->lateMinutes($in, $shift);
                $row['clock_in'] = $in->toIso8601String();
                $row['clock_out'] = $outT?->toIso8601String();
                $row['late_minutes'] = $late;
                $row['worked_minutes'] = $outT ? (int) floor(($outT->getTimestamp() - $in->getTimestamp()) / 60) : 0;
                $row['status'] = $late > self::GRACE_MINUTES ? 'terlambat' : 'hadir';
            } elseif ($row['leave'] !== null) {
                $row['status'] = match (true) {
                    $row['leave']['category'] === 'sakit' => 'sakit',
                    $row['leave']['category'] === 'dinas_luar' => 'dinas',
                    $row['leave']['type'] === 'izin' => 'izin',
                    default => 'cuti',
                };
            } elseif ($d->isWeekend()) {
                $row['status'] = 'libur';
            } elseif ($d->equalTo($today)) {
                $row['status'] = 'belum';
            } elseif ($d->lessThan($ctx['since'])) {
                $row['status'] = 'belum_terdaftar';
            }

            $out[] = $row;
        }

        return $out;
    }

    /**
     * @param  list<array<string, mixed>>  $days
     * @return array<string, mixed>
     */
    public function summarize(array $days): array
    {
        $count = fn (array $statuses) => count(array_filter($days, fn ($d) => in_array($d['status'], $statuses, true)));

        $hadir = $count(['hadir']);
        $terlambat = $count(['terlambat']);
        $absen = $count(['absen']);
        $cuti = $count(['cuti', 'izin', 'sakit', 'dinas']);
        $attended = $hadir + $terlambat;
        $expected = $attended + $absen;
        $completed = count(array_filter($days, fn ($d) => in_array($d['status'], ['hadir', 'terlambat'], true) && $d['clock_out'] !== null));
        $lateTotal = array_sum(array_map(fn ($d) => $d['status'] === 'terlambat' ? $d['late_minutes'] : 0, $days));
        $workedTotal = array_sum(array_column($days, 'worked_minutes'));

        $components = null;
        $score = null;
        if ($expected > 0) {
            $punctual = $attended > 0 ? 40 * $hadir / $attended : 0;
            $presence = 40 * $attended / $expected;
            $complete = $attended > 0 ? 20 * $completed / $attended : 0;
            $score = (int) round($punctual + $presence + $complete);
            $components = [
                ['key' => 'punctuality', 'label' => 'Ketepatan waktu', 'score' => (int) round($punctual), 'max' => 40, 'note' => $terlambat > 0 ? "Terlambat {$terlambat} kali" : 'Selalu tepat waktu'],
                ['key' => 'presence', 'label' => 'Kehadiran', 'score' => (int) round($presence), 'max' => 40, 'note' => $absen > 0 ? "Absen {$absen} hari" : 'Tanpa absen'],
                ['key' => 'completeness', 'label' => 'Kelengkapan clock-out', 'score' => (int) round($complete), 'max' => 20, 'note' => ($attended - $completed) > 0 ? ($attended - $completed).' hari tanpa clock-out' : 'Semua lengkap'],
            ];
        }

        $inTimes = array_values(array_filter(array_map(function ($d) {
            if ($d['clock_in'] === null) {
                return null;
            }
            $t = CarbonImmutable::parse($d['clock_in']);

            return $t->hour * 60 + $t->minute;
        }, $days), fn ($v) => $v !== null));

        $avgIn = $inTimes === [] ? null : (int) round(array_sum($inTimes) / count($inTimes));

        return [
            'hadir' => $hadir,
            'terlambat' => $terlambat,
            'absen' => $absen,
            'cuti' => $cuti,
            'attended' => $attended,
            'expected' => $expected,
            'late_minutes_total' => $lateTotal,
            'worked_minutes_total' => $workedTotal,
            'avg_clock_in' => $avgIn === null ? null : sprintf('%02d.%02d', intdiv($avgIn, 60), $avgIn % 60),
            'score' => $score,
            'components' => $components,
        ];
    }

    /**
     * Consecutive on-time working days, newest first, skipping weekends,
     * leave and today-without-record.
     *
     * @param  list<array<string, mixed>>  $days
     */
    public function streak(array $days): int
    {
        $n = 0;
        foreach ($days as $d) {
            if (in_array($d['status'], ['libur', 'belum', 'cuti', 'izin', 'sakit', 'dinas'], true)) {
                continue;
            }
            if ($d['status'] !== 'hadir') {
                break;
            }
            $n++;
        }

        return $n;
    }

    /**
     * Rule-based tips derived from the employee's own data.
     *
     * @param  array<string, mixed>  $summary
     * @param  list<array<string, mixed>>  $days
     * @return list<array{icon: string, text: string}>
     */
    public function insights(array $summary, array $days, ?array $shift, int $streak): array
    {
        $tips = [];

        if ($summary['expected'] === 0) {
            return [['icon' => 'info', 'text' => 'Belum ada data kehadiran. Insight muncul setelah kamu mulai absen.']];
        }

        if ($summary['terlambat'] > 0) {
            $byDow = [];
            foreach ($days as $d) {
                if ($d['status'] === 'terlambat') {
                    $dow = CarbonImmutable::parse($d['date'])->locale('id')->dayName;
                    $byDow[$dow] = ($byDow[$dow] ?? 0) + 1;
                }
            }
            arsort($byDow);
            $topDay = array_key_first($byDow);
            $avg = (int) round($summary['late_minutes_total'] / max(1, $summary['terlambat']));
            $text = "Kamu terlambat {$summary['terlambat']} kali, rata-rata {$avg} menit.";
            if ($topDay !== null && $byDow[$topDay] > 1) {
                $text .= " Paling sering di hari {$topDay}.";
            }
            $text .= ' Coba berangkat '.max(10, $avg + 5).' menit lebih awal.';
            $tips[] = ['icon' => 'clock', 'text' => $text];
        } else {
            $tips[] = ['icon' => 'check', 'text' => 'Semua kehadiranmu di periode ini tepat waktu. Pertahankan!'];
        }

        if ($summary['absen'] > 0) {
            $tips[] = ['icon' => 'alert', 'text' => "Ada {$summary['absen']} hari kerja tanpa catatan absen. Ajukan koreksi atau izin jika ada kendala."];
        }

        $missingOut = $summary['attended'] - count(array_filter($days, fn ($d) => $d['clock_out'] !== null));
        if ($missingOut > 0) {
            $tips[] = ['icon' => 'logout', 'text' => "{$missingOut} hari belum clock-out. Jangan lupa absen pulang agar jam kerja terhitung."];
        }

        if ($streak > 0 && $streak < 5) {
            $tips[] = ['icon' => 'target', 'text' => (5 - $streak).' hari lagi tepat waktu berturut-turut untuk lencana "5 hari tepat waktu".'];
        }

        if ($summary['avg_clock_in'] !== null && $shift !== null) {
            $tips[] = ['icon' => 'trend', 'text' => "Rata-rata jam masukmu {$summary['avg_clock_in']}, jadwal shift {$shift['start_time']}."];
        }

        return $tips;
    }

    /**
     * @param  array<string, mixed>  $summary
     * @return list<array{key: string, label: string, earned: bool}>
     */
    public function badges(array $summary, int $streak): array
    {
        return [
            ['key' => 'streak5', 'label' => '5 hari tepat waktu', 'earned' => $streak >= 5],
            ['key' => 'no_absence', 'label' => 'Tanpa absen', 'earned' => $summary['expected'] > 0 && $summary['absen'] === 0],
            ['key' => 'perfect', 'label' => 'Sebulan sempurna', 'earned' => $summary['expected'] >= 15 && $summary['terlambat'] === 0 && $summary['absen'] === 0],
            ['key' => 'complete', 'label' => 'Selalu clock-out', 'earned' => ($summary['components'][2]['score'] ?? 0) === 20],
        ];
    }
}
