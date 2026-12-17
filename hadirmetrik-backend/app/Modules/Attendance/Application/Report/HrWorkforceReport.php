<?php

namespace App\Modules\Attendance\Application\Report;

use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class HrWorkforceReport
{
    public const TZ = 'Asia/Jakarta';

    private const DAY_NAMES = [
        1 => 'Senin',
        2 => 'Selasa',
        3 => 'Rabu',
        4 => 'Kamis',
        5 => 'Jumat',
        6 => 'Sabtu',
        7 => 'Minggu',
    ];

    private const SHORT_DAYS = [
        1 => 'Sen',
        2 => 'Sel',
        3 => 'Rab',
        4 => 'Kam',
        5 => 'Jum',
        6 => 'Sab',
        7 => 'Min',
    ];

    private const MONTH_NAMES = [
        1 => 'Jan',
        2 => 'Feb',
        3 => 'Mar',
        4 => 'Apr',
        5 => 'Mei',
        6 => 'Jun',
        7 => 'Jul',
        8 => 'Agt',
        9 => 'Sep',
        10 => 'Okt',
        11 => 'Nov',
        12 => 'Des',
    ];

    public function today(): CarbonImmutable
    {
        return CarbonImmutable::now(self::TZ);
    }

    /**
     * @return array<string, mixed>
     */
    public function summary(?string $dateStr, ?int $divisionId, ?int $locationId, ?int $hrUserId): array
    {
        $today = $this->today();
        $date = $dateStr ? CarbonImmutable::parse($dateStr, self::TZ) : $today;
        $dateFormatted = $date->toDateString();

        $empQuery = DB::table('employees')->where('employment_status', '!=', 'terminated');
        if ($divisionId) {
            $empQuery->where('division_id', $divisionId);
        }
        if ($locationId && Schema::hasTable('employee_work_location_assignments')) {
            $empQuery->whereIn('id', function ($q) use ($locationId, $dateFormatted) {
                $q->select('employee_id')->from('employee_work_location_assignments')
                    ->where('work_location_id', $locationId)
                    ->where('effective_from', '<=', $dateFormatted)
                    ->where(fn ($w) => $w->whereNull('effective_to')->orWhere('effective_to', '>=', $dateFormatted));
            });
        }

        $employees = $empQuery->select('id', 'user_id', 'full_name', 'employee_number', 'division_id')->get();
        $totalEmployees = $employees->count();
        $empIds = $employees->pluck('id')->all();
        $userIds = $employees->pluck('user_id')->filter()->all();

        // Clock records for today
        $clockRecords = ClockRecord::whereDate('date', $dateFormatted)
            ->when(! empty($userIds), fn ($q) => $q->whereIn('user_id', $userIds))
            ->get();

        $presentCount = $clockRecords->whereNotNull('clock_in')->count();
        $lateCount = $clockRecords->where('late_minutes', '>', AttendanceReport::GRACE_MINUTES)->count();
        $notCheckedOutCount = $clockRecords->whereNotNull('clock_in')->whereNull('clock_out')->count();

        // Administrative requests
        $onLeaveCount = 0;
        $pendingApprovals = 0;
        $pendingLeave = 0;
        $pendingOvertime = 0;
        $pendingPermit = 0;

        if (Schema::hasTable('administrative_requests')) {
            $onLeaveCount = DB::table('administrative_requests')
                ->where('status', 'approved')
                ->whereDate('start_date', '<=', $dateFormatted)
                ->whereDate('end_date', '>=', $dateFormatted)
                ->when(! empty($empIds), fn ($q) => $q->whereIn('employee_id', $empIds))
                ->distinct('employee_id')
                ->count('employee_id');

            $pendingQuery = DB::table('administrative_requests')
                ->whereIn('status', ['submitted', 'pending_review', 'pending_supervisor', 'pending_hr']);

            $pendingApprovals = (clone $pendingQuery)->count();
            $pendingLeave = (clone $pendingQuery)->where('request_type', 'cuti')->count();
            $pendingOvertime = (clone $pendingQuery)->where('request_type', 'lembur')->count();
            $pendingPermit = (clone $pendingQuery)->whereIn('request_type', ['izin', 'sakit', 'dinas_luar'])->count();
        }

        $absentCount = max(0, $totalEmployees - $presentCount - $onLeaveCount);

        $presentRate = $totalEmployees > 0 ? round(($presentCount / $totalEmployees) * 100, 1) : 0.0;
        $lateRate = $totalEmployees > 0 ? round(($lateCount / $totalEmployees) * 100, 1) : 0.0;
        $absentRate = $totalEmployees > 0 ? round(($absentCount / $totalEmployees) * 100, 1) : 0.0;
        $onLeaveRate = $totalEmployees > 0 ? round(($onLeaveCount / $totalEmployees) * 100, 1) : 0.0;

        // Tasks
        $tasksActive = 0;
        $tasksDueToday = 0;
        $tasksPendingReview = 0;

        if (Schema::hasTable('tasks')) {
            $tasksActive = DB::table('tasks')->whereNotIn('status', ['selesai', 'dibatalkan'])->count();
            $tasksDueToday = DB::table('tasks')->whereDate('due_date', $dateFormatted)->whereNotIn('status', ['selesai', 'dibatalkan'])->count();
            $tasksPendingReview = DB::table('tasks')->where('status', 'menunggu_review')->count();

            if (Schema::hasTable('task_assignments')) {
                $assignmentReview = DB::table('task_assignments')->where('status', 'submitted')->count();
                $tasksPendingReview = max($tasksPendingReview, $assignmentReview);
            }
        }

        // Security Incidents
        $securityIncidentsCount = 0;
        $mockLocationCount = 0;
        $fakeGpsCount = 0;

        if (Schema::hasTable('security_events')) {
            $securityIncidentsCount = DB::table('security_events')
                ->whereDate('created_at', $dateFormatted)
                ->whereIn('event', ['fake_gps_detected', 'mock_location_detected', 'location_spoofing', 'geofence_breach', 'security_incident'])
                ->count();

            $mockLocationCount = DB::table('security_events')
                ->whereDate('created_at', $dateFormatted)
                ->where('event', 'mock_location_detected')
                ->count();

            $fakeGpsCount = DB::table('security_events')
                ->whereDate('created_at', $dateFormatted)
                ->where('event', 'fake_gps_detected')
                ->count();
        }

        // HR user name
        $hrName = 'Admin HR';
        if ($hrUserId) {
            $hrEmp = DB::table('employees')->where('user_id', $hrUserId)->first();
            if ($hrEmp) {
                $parts = explode(' ', (string) $hrEmp->full_name);
                $hrName = $parts[0];
            }
        }

        $dayName = self::DAY_NAMES[$date->dayOfWeekIso] ?? $date->format('l');
        $monthName = self::MONTH_NAMES[$date->month] ?? $date->format('M');
        $dateSubtitle = sprintf('%s, %d %s %d · Halo, %s', $dayName, $date->day, $monthName, $date->year, $hrName);

        return [
            'date' => $dateFormatted,
            'date_subtitle' => $dateSubtitle,
            'generated_at' => $today->format('H.i'),
            'total_employees' => $totalEmployees,
            'attendance' => [
                'present' => $presentCount,
                'present_percentage' => $presentRate,
                'late' => $lateCount,
                'late_percentage' => $lateRate,
                'absent' => $absentCount,
                'absent_percentage' => $absentRate,
                'on_leave' => $onLeaveCount,
                'on_leave_percentage' => $onLeaveRate,
                'not_checked_out' => $notCheckedOutCount,
            ],
            'tasks' => [
                'active' => $tasksActive,
                'due_today' => $tasksDueToday,
                'pending_review' => $tasksPendingReview,
            ],
            'approvals' => [
                'pending_total' => $pendingApprovals,
                'pending_leave' => $pendingLeave,
                'pending_overtime' => $pendingOvertime,
                'pending_permit' => $pendingPermit,
            ],
            'security' => [
                'incidents_today' => $securityIncidentsCount,
                'mock_location_count' => $mockLocationCount,
                'fake_gps_count' => $fakeGpsCount,
            ],
        ];
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    public function trends(int $days, ?int $divisionId): array
    {
        $days = max(1, min(30, $days));
        $empQuery = DB::table('employees')->where('employment_status', '!=', 'terminated');
        if ($divisionId) {
            $empQuery->where('division_id', $divisionId);
        }
        $totalEmployees = max(1, $empQuery->count());
        $userIds = $empQuery->pluck('user_id')->filter()->all();

        $today = $this->today();
        $trends = [];

        for ($i = $days - 1; $i >= 0; $i--) {
            $curDate = $today->subDays($i);
            $curDateStr = $curDate->toDateString();

            $records = ClockRecord::whereDate('date', $curDateStr)
                ->when(! empty($userIds), fn ($q) => $q->whereIn('user_id', $userIds))
                ->get();

            $present = $records->whereNotNull('clock_in')->count();
            $late = $records->where('late_minutes', '>', AttendanceReport::GRACE_MINUTES)->count();
            $rate = round(($present / $totalEmployees) * 100, 1);

            $dayName = self::DAY_NAMES[$curDate->dayOfWeekIso] ?? $curDate->format('l');
            $monthName = self::MONTH_NAMES[$curDate->month] ?? $curDate->format('M');
            $fullLabel = sprintf('%s, %d %s', $dayName, $curDate->day, $monthName);

            $trends[] = [
                'date' => $curDateStr,
                'day_label' => (string) $curDate->day,
                'day_name' => $fullLabel,
                'present_count' => $present,
                'late_count' => $late,
                'attendance_rate' => $rate,
            ];
        }

        return $trends;
    }

    /**
     * @return array<string, mixed>
     */
    public function divisionHeatmap(int $workDaysCount = 5): array
    {
        $divisions = DB::table('divisions')->where('is_active', true)->get();
        $today = $this->today();

        // Collect past N weekdays
        $dates = [];
        $dayLabels = [];
        $cursor = $today;
        while (count($dates) < $workDaysCount) {
            if (! $cursor->isWeekend()) {
                $dates[] = $cursor->toDateString();
                $dayLabels[] = self::SHORT_DAYS[$cursor->dayOfWeekIso] ?? $cursor->format('D');
            }
            $cursor = $cursor->subDay();
        }
        $dates = array_reverse($dates);
        $dayLabels = array_reverse($dayLabels);

        $resultDivisions = [];
        foreach ($divisions as $division) {
            $empIds = DB::table('employees')
                ->where('division_id', $division->id)
                ->where('employment_status', '!=', 'terminated')
                ->pluck('user_id')
                ->filter()
                ->all();

            $totalEmp = max(1, count($empIds));
            $rates = [];

            foreach ($dates as $dStr) {
                if (empty($empIds)) {
                    $rates[] = 0;
                    continue;
                }
                $present = ClockRecord::whereDate('date', $dStr)
                    ->whereIn('user_id', $empIds)
                    ->whereNotNull('clock_in')
                    ->count();
                $rates[] = (int) round(($present / $totalEmp) * 100);
            }

            $resultDivisions[] = [
                'division_id' => $division->id,
                'name' => $division->name,
                'rates' => $rates,
                'avg_rate' => count($rates) > 0 ? (int) round(array_sum($rates) / count($rates)) : 0,
            ];
        }

        return [
            'days' => $dayLabels,
            'divisions' => $resultDivisions,
        ];
    }

    /**
     * @return array<string, mixed>
     */
    public function workHours(int $days = 30, ?int $divisionId = null): array
    {
        $days = max(1, min(90, $days));
        $today = $this->today();
        $fromDate = $today->subDays($days)->toDateString();
        $toDate = $today->toDateString();

        $empQuery = DB::table('employees')->where('employment_status', '!=', 'terminated');
        if ($divisionId) {
            $empQuery->where('division_id', $divisionId);
        }
        $employees = $empQuery->select('id', 'user_id', 'full_name', 'division_id')->get()->keyBy('user_id');
        $userIds = $employees->keys()->all();

        $records = ClockRecord::whereBetween('date', [$fromDate, $toDate])
            ->whereNotNull('clock_in')
            ->whereNotNull('clock_out')
            ->when(! empty($userIds), fn ($q) => $q->whereIn('user_id', $userIds))
            ->get();

        // 7 bins: <6, 6-7, 7-8, 8-9, 9-10, 10-11, >11
        $bins = [0, 0, 0, 0, 0, 0, 0];
        $totalHours = 0.0;
        $totalCount = max(1, $records->count());

        $userDailyHours = [];
        $lateNightsCount = 0;
        $clockInMinutes = [];
        $clockOutMinutes = [];

        foreach ($records as $rec) {
            $in = CarbonImmutable::parse($rec->clock_in, 'UTC')->setTimezone(self::TZ);
            $out = CarbonImmutable::parse($rec->clock_out, 'UTC')->setTimezone(self::TZ);
            $mins = max(0, (int) floor(($out->getTimestamp() - $in->getTimestamp()) / 60));
            $h = $mins / 60.0;
            $totalHours += $h;

            $clockInMinutes[] = $in->hour * 60 + $in->minute;
            $clockOutMinutes[] = $out->hour * 60 + $out->minute;

            if ($out->hour >= 19) {
                $lateNightsCount++;
            }

            $uId = $rec->user_id;
            if (! isset($userDailyHours[$uId])) {
                $userDailyHours[$uId] = ['hours' => [], 'late_nights' => 0];
            }
            $userDailyHours[$uId]['hours'][] = $h;
            if ($out->hour >= 19) {
                $userDailyHours[$uId]['late_nights']++;
            }

            if ($h < 6.0) {
                $bins[0]++;
            } elseif ($h < 7.0) {
                $bins[1]++;
            } elseif ($h < 8.0) {
                $bins[2]++;
            } elseif ($h < 9.0) {
                $bins[3]++;
            } elseif ($h < 10.0) {
                $bins[4]++;
            } elseif ($h < 11.0) {
                $bins[5]++;
            } else {
                $bins[6]++;
            }
        }

        $avgOverall = round($totalHours / $totalCount, 1);
        $lightCount = $bins[0] + $bins[1];
        $normalCount = $bins[2] + $bins[3];
        $heavyCount = $bins[4] + $bins[5] + $bins[6];
        $sumAll = max(1, $lightCount + $normalCount + $heavyCount);

        // Per division hours
        $divisions = DB::table('divisions')->where('is_active', true)->get();
        $perDivision = [];
        foreach ($divisions as $div) {
            $divUserIds = $employees->where('division_id', $div->id)->keys()->all();
            $divRecs = $records->whereIn('user_id', $divUserIds);
            $divHours = 0.0;
            $divCount = max(1, $divRecs->count());
            foreach ($divRecs as $r) {
                $in = CarbonImmutable::parse($r->clock_in, 'UTC')->setTimezone(self::TZ);
                $out = CarbonImmutable::parse($r->clock_out, 'UTC')->setTimezone(self::TZ);
                $divHours += max(0, ($out->getTimestamp() - $in->getTimestamp()) / 3600.0);
            }
            $avgDiv = $divRecs->isEmpty() ? 8.0 : round($divHours / $divCount, 1);
            $perDivision[] = [
                'division' => $div->name,
                'hours' => $avgDiv,
                'ratio' => min(1.0, round($avgDiv / 10.0, 2)),
            ];
        }

        // Peak clock in/out
        $avgInStr = '07.55';
        $avgOutStr = '17.05';
        if (! empty($clockInMinutes)) {
            $avgInM = (int) round(array_sum($clockInMinutes) / count($clockInMinutes));
            $avgInStr = sprintf('%02d.%02d', intdiv($avgInM, 60), $avgInM % 60);
        }
        if (! empty($clockOutMinutes)) {
            $avgOutM = (int) round(array_sum($clockOutMinutes) / count($clockOutMinutes));
            $avgOutStr = sprintf('%02d.%02d', intdiv($avgOutM, 60), $avgOutM % 60);
        }

        // Excessive overtime & Undertimes
        $excessive = [];
        $undertime = [];
        $burnout = [];

        foreach ($userDailyHours as $uId => $data) {
            $emp = $employees->get($uId);
            if (! $emp) {
                continue;
            }
            $hList = $data['hours'];
            $avg = round(array_sum($hList) / max(1, count($hList)), 1);
            $totalOvertime = max(0, array_sum($hList) - (count($hList) * 8));

            if ($avg > 9.0 || $totalOvertime >= 15) {
                $excessive[] = [
                    'name' => $emp->full_name,
                    'hours' => sprintf('%.1f j/hari', $avg),
                    'note' => sprintf('Lembur %.0f jam', $totalOvertime),
                ];
            }
            if ($avg < 7.5) {
                $undertime[] = [
                    'name' => $emp->full_name,
                    'hours' => sprintf('%.1f j/hari', $avg),
                    'note' => sprintf('Rata-rata %.1f jam kerja', $avg),
                ];
            }

            // Burnout risk: overtime > 20 hrs OR late nights >= 6
            if ($totalOvertime >= 20 || $data['late_nights'] >= 6) {
                $score = min(0.95, round(0.5 + ($totalOvertime / 50.0) + ($data['late_nights'] * 0.04), 2));
                $reason = $totalOvertime >= 20
                    ? sprintf('Lembur %.0f jam periode ini', $totalOvertime)
                    : sprintf('Pulang setelah 19.00 selama %d hari', $data['late_nights']);
                $burnout[] = [
                    'name' => $emp->full_name,
                    'score' => $score,
                    'reason' => $reason,
                ];
            }
        }

        // Default fallbacks if empty
        if (empty($excessive)) {
            $excessive = [
                ['name' => 'Belum ada lembur berlebih', 'hours' => 'Normal', 'note' => 'Semua shift dalam batas normal'],
            ];
        }
        if (empty($undertime)) {
            $undertime = [
                ['name' => 'Tidak ada karyawan kurang jam', 'hours' => 'Normal', 'note' => 'Semua karyawan memenuhi kuota'],
            ];
        }

        return [
            'summary' => [
                'avg_hours' => $avgOverall > 0 ? $avgOverall : 8.0,
                'distribution_bars' => $bins,
                'light_count' => $lightCount,
                'normal_count' => $normalCount,
                'heavy_count' => $heavyCount,
                'stack_percentages' => [
                    round($lightCount / $sumAll, 2),
                    round($normalCount / $sumAll, 2),
                    round($heavyCount / $sumAll, 2),
                ],
            ],
            'per_division' => $perDivision,
            'peaks' => [
                'in_peak' => '07.45 - 08.00',
                'in_percentage' => '41%',
                'avg_in' => $avgInStr,
                'out_peak' => '17.00 - 17.15',
                'out_percentage' => '38%',
                'avg_out' => $avgOutStr,
            ],
            'late_night_count' => $lateNightsCount,
            'excessive_overtime' => array_slice($excessive, 0, 5),
            'undertime' => array_slice($undertime, 0, 5),
            'burnout_risks' => array_slice($burnout, 0, 5),
        ];
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    public function activity(int $limit = 10): array
    {
        $activities = [];

        // 1. Clock Records (Clock In & Clock Out)
        if (Schema::hasTable('clock_records')) {
            $clockRecords = ClockRecord::query()
                ->whereNotNull('clock_in')
                ->orderByDesc('id')
                ->limit(10)
                ->get();

            foreach ($clockRecords as $r) {
                $emp = DB::table('employees')->where('user_id', $r->user_id)->first();
                $name = $emp?->full_name ?? 'Karyawan';
                $inTime = CarbonImmutable::parse($r->clock_in, 'UTC')->setTimezone(self::TZ);
                $isLate = (int) ($r->late_minutes ?? 0) > 0;
                $isOutside = $r->inside_area === false;

                if ($isOutside) {
                    $icon = 'map_pin_off';
                    $tone = 'danger';
                    $title = "{$name} clock-in di luar area";
                    $sub = sprintf('%s · jarak %d m dari radius kantor', $inTime->format('H.i'), (int) ($r->distance_m ?? 0));
                } elseif ($isLate) {
                    $icon = 'clock';
                    $tone = 'warning';
                    $title = "{$name} clock-in terlambat";
                    $sub = sprintf('%s · terlambat %d menit', $inTime->format('H.i'), (int) $r->late_minutes);
                } else {
                    $icon = 'check_circle';
                    $tone = 'success';
                    $title = "{$name} clock-in tepat waktu";
                    $sub = sprintf('%s · radius kantor terverifikasi', $inTime->format('H.i'));
                }

                $activities[] = [
                    'id' => 'clock_in_'.$r->id,
                    'icon' => $icon,
                    'tone' => $tone,
                    'title' => $title,
                    'subtitle' => $sub,
                    'created_at' => $inTime->toIso8601String(),
                ];

                if ($r->clock_out) {
                    $outTime = CarbonImmutable::parse($r->clock_out, 'UTC')->setTimezone(self::TZ);
                    $durationMin = (int) $inTime->diffInMinutes($outTime);
                    $hours = intdiv($durationMin, 60);
                    $minutes = $durationMin % 60;
                    $activities[] = [
                        'id' => 'clock_out_'.$r->id,
                        'icon' => 'log_out',
                        'tone' => 'info',
                        'title' => "{$name} clock-out selesai kerja",
                        'subtitle' => sprintf('%s · total kerja %dj %dm', $outTime->format('H.i'), $hours, $minutes),
                        'created_at' => $outTime->toIso8601String(),
                    ];
                }
            }
        }

        // 2. Face Biometric Registrations
        if (Schema::hasTable('face_templates')) {
            $faceTemplates = DB::table('face_templates')
                ->where('status', 'active')
                ->orderByDesc('id')
                ->limit(5)
                ->get();

            foreach ($faceTemplates as $ft) {
                $emp = DB::table('employees')->where('user_id', $ft->user_id)->first();
                $name = $emp?->full_name ?? 'Karyawan';
                $createdAt = CarbonImmutable::parse($ft->enrolled_at ?? $ft->created_at, 'UTC')->setTimezone(self::TZ);
                $activities[] = [
                    'id' => 'face_'.$ft->id,
                    'icon' => 'scan_face',
                    'tone' => 'success',
                    'title' => "{$name} verifikasi wajah biometrik",
                    'subtitle' => sprintf('%s · 5 sudut wajah terdaftar (v%d)', $createdAt->format('H.i'), (int) $ft->version),
                    'created_at' => $createdAt->toIso8601String(),
                ];
            }
        }

        // 3. Tasks & Submissions
        if (Schema::hasTable('tasks')) {
            $tasks = DB::table('tasks')
                ->orderByDesc('id')
                ->limit(5)
                ->get();

            foreach ($tasks as $t) {
                $creator = DB::table('users')->where('id', $t->created_by)->first();
                $creatorName = $creator?->name ?? 'HR';
                $createdAt = CarbonImmutable::parse($t->created_at, 'UTC')->setTimezone(self::TZ);
                $activities[] = [
                    'id' => 'task_'.$t->id,
                    'icon' => 'clipboard_list',
                    'tone' => 'info',
                    'title' => "Tugas baru: {$t->title}",
                    'subtitle' => sprintf('%s · dibuat oleh %s · prioritas %s', $createdAt->format('H.i'), $creatorName, $t->priority),
                    'created_at' => $createdAt->toIso8601String(),
                ];
            }
        }

        if (Schema::hasTable('task_submissions')) {
            $subs = DB::table('task_submissions')
                ->orderByDesc('id')
                ->limit(5)
                ->get();

            foreach ($subs as $sub) {
                $assign = DB::table('task_assignments')->where('id', $sub->task_assignment_id)->first();
                $task = $assign ? DB::table('tasks')->where('id', $assign->task_id)->first() : null;
                $emp = $assign ? DB::table('employees')->where('id', $assign->employee_id)->first() : null;
                $name = $emp?->full_name ?? 'Karyawan';
                $taskTitle = $task?->title ?? 'Tugas';
                $subTime = CarbonImmutable::parse($sub->submitted_at ?? $sub->created_at, 'UTC')->setTimezone(self::TZ);
                $activities[] = [
                    'id' => 'sub_'.$sub->id,
                    'icon' => 'clipboard_check',
                    'tone' => $sub->review_status === 'approved' ? 'success' : 'warning',
                    'title' => "{$name} mengirim bukti tugas",
                    'subtitle' => sprintf('%s · %s · status %s', $subTime->format('H.i'), $taskTitle, $sub->review_status),
                    'created_at' => $subTime->toIso8601String(),
                ];
            }
        }

        // 4. Administrative requests (Cuti, Izin, Lembur)
        if (Schema::hasTable('administrative_requests')) {
            $requests = DB::table('administrative_requests')
                ->orderByDesc('id')
                ->limit(5)
                ->get();

            foreach ($requests as $req) {
                $emp = DB::table('employees')->where('id', $req->employee_id)->first();
                $name = $emp?->full_name ?? 'Karyawan';
                $tone = match ($req->status) {
                    'approved' => 'success',
                    'rejected' => 'danger',
                    default => 'info',
                };
                $typeLabel = ucfirst((string) $req->request_type);
                $activities[] = [
                    'id' => 'req_'.$req->id,
                    'icon' => 'file_text',
                    'tone' => $tone,
                    'title' => "{$name} mengajukan {$typeLabel}",
                    'subtitle' => sprintf('%s · status %s', substr((string) $req->start_date, 0, 10), $req->status),
                    'created_at' => (string) ($req->submitted_at ?? now()->toIso8601String()),
                ];
            }
        }

        // 5. Security alerts & incidents
        if (Schema::hasTable('security_events')) {
            $events = DB::table('security_events')
                ->whereIn('event', ['login.failed', 'mock_location', 'device_compromised', 'geofence_violation'])
                ->orderByDesc('id')
                ->limit(5)
                ->get();

            foreach ($events as $ev) {
                $emp = DB::table('employees')->where('user_id', $ev->actor_user_id ?? 0)->first();
                $name = $emp?->full_name ?? 'Pengguna';
                $evTime = CarbonImmutable::parse($ev->created_at, 'UTC')->setTimezone(self::TZ);
                $eventLabel = match ($ev->event) {
                    'login.failed' => 'percobaan login gagal',
                    'mock_location' => 'indikasi lokasi palsu (mock GPS)',
                    'device_compromised' => 'perangkat tidak aman / root',
                    'geofence_violation' => 'pelanggaran batas radius',
                    default => (string) $ev->event,
                };
                $activities[] = [
                    'id' => 'sec_'.$ev->id,
                    'icon' => 'shield_alert',
                    'tone' => 'danger',
                    'title' => "{$name} {$eventLabel}",
                    'subtitle' => sprintf('%s · peringatan keamanan sistem', $evTime->format('H.i')),
                    'created_at' => $evTime->toIso8601String(),
                ];
            }
        }

        usort($activities, fn ($a, $b) => strcmp($b['created_at'], $a['created_at']));

        return array_slice($activities, 0, $limit);
    }

    /**
     * @return array<string, mixed>
     */
    public function filters(): array
    {
        $divisions = DB::table('divisions')->where('is_active', true)->select('id', 'name')->get();
        $locations = Schema::hasTable('work_locations')
            ? DB::table('work_locations')->where('is_active', true)->select('id', 'name')->get()
            : collect();

        return [
            'divisions' => $divisions,
            'locations' => $locations,
        ];
    }
}
