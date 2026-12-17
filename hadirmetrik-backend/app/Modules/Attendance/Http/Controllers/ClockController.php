<?php

namespace App\Modules\Attendance\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Attendance\Application\Report\AttendanceReport;
use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use App\Modules\Attendance\Services\FaceVerificationService;
use App\Modules\Notifications\Contracts\Notifier;
use App\Shared\Http\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class ClockController extends Controller
{
    public function __construct(
        private readonly AttendanceReport $report,
        private readonly Notifier $notifier,
        private readonly FaceVerificationService $faceVerifier,
    ) {}

    public function today(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $ctx = $this->report->context($userId);
        $today = $this->report->today()->toDateString();

        $record = ClockRecord::query()
            ->where('user_id', $userId)
            ->whereDate('date', $today)
            ->first();

        $clockIn = null;
        $clockOut = null;
        $workedMinutes = 0;
        $lateMinutes = 0;
        $status = 'belum';

        if ($record !== null && $record->clock_in !== null) {
            $in = CarbonImmutable::parse($record->clock_in, 'UTC')->setTimezone(AttendanceReport::TZ);
            $clockIn = $in->toIso8601String();
            $lateMinutes = (int) ($record->late_minutes ?? 0) ?: $this->report->lateMinutes($in, $ctx['shift']);

            if ($record->clock_out !== null) {
                $out = CarbonImmutable::parse($record->clock_out, 'UTC')->setTimezone(AttendanceReport::TZ);
                $clockOut = $out->toIso8601String();
                $workedMinutes = max(0, (int) floor(($out->getTimestamp() - $in->getTimestamp()) / 60));
                $status = 'selesai';
            } else {
                $now = CarbonImmutable::now(AttendanceReport::TZ);
                $workedMinutes = max(0, (int) floor(($now->getTimestamp() - $in->getTimestamp()) / 60));
                $status = $lateMinutes > AttendanceReport::GRACE_MINUTES ? 'terlambat' : 'hadir';
            }
        }

        return ApiResponse::success([
            'date' => $today,
            'server_time' => CarbonImmutable::now(AttendanceReport::TZ)->toIso8601String(),
            'clock_in' => $clockIn,
            'clock_out' => $clockOut,
            'worked_minutes' => $workedMinutes,
            'late_minutes' => $lateMinutes,
            'status' => $status,
            'inside_area' => $record?->inside_area,
            'distance_m' => $record?->distance_m,
            'shift' => $ctx['shift'],
            'work_location' => $ctx['location'],
        ]);
    }

    public function in(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $ctx = $this->report->context($userId);
        $today = $this->report->today()->toDateString();

        $existing = ClockRecord::query()
            ->where('user_id', $userId)
            ->whereDate('date', $today)
            ->whereNotNull('clock_in')
            ->first();

        if ($existing !== null) {
            return ApiResponse::error('Absen masuk sudah tercatat hari ini.', 422);
        }

        $validated = $request->validate([
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'accuracy_m' => ['nullable', 'numeric', 'min:0'],
            'device_id' => ['nullable', 'string', 'max:100'],
            'photo' => ['nullable', 'image', 'max:10240'],
        ]);

        $faceScore = null;
        $facePhotoPath = null;

        if ($request->hasFile('photo')) {
            $file = $request->file('photo');
            $ext = $file->getClientOriginalExtension() ?: 'jpg';
            $filename = "clock_in_{$userId}_{$today}_" . time() . ".{$ext}";
            $facePhotoPath = $file->storeAs("attendance_photos/{$userId}", $filename, 'local');
            $fullProbe = storage_path("app/private/{$facePhotoPath}");
            if (! file_exists($fullProbe)) {
                $fullProbe = storage_path("app/{$facePhotoPath}");
            }

            $verif = $this->faceVerifier->verify($userId, $fullProbe);
            $faceScore = $verif['score'];

            if (! $verif['matched']) {
                try {
                    DB::table('security_events')->insert([
                        'actor_user_id' => $userId,
                        'event' => 'face.verification.failed',
                        'context' => json_encode([
                            'action' => 'clock_in',
                            'score' => $faceScore,
                            'message' => $verif['message'],
                            'date' => $today,
                            'ip_address' => $request->ip(),
                        ]),
                        'created_at' => now(),
                        'updated_at' => now(),
                    ]);
                } catch (\Throwable) {}

                return ApiResponse::error(
                    $verif['message'] ?? 'Verifikasi biometrik ditolak. Wajah tidak cocok dengan template terdaftar.',
                    422,
                    ['face_score' => $faceScore, 'matched' => false]
                );
            }
        }

        $nowLocal = CarbonImmutable::now(AttendanceReport::TZ);
        $lateMinutes = $this->report->lateMinutes($nowLocal, $ctx['shift']);

        $distanceM = null;
        $insideArea = null;
        $locId = null;

        if (isset($validated['latitude'], $validated['longitude']) && $ctx['location'] !== null) {
            $loc = $ctx['location'];
            $locId = $loc['id'];
            $distanceM = AttendanceReport::distance(
                (float) $validated['latitude'],
                (float) $validated['longitude'],
                (float) $loc['latitude'],
                (float) $loc['longitude']
            );
            $insideArea = $distanceM <= $loc['radius_m'];
        }

        $record = ClockRecord::create([
            'user_id' => $userId,
            'date' => $today,
            'clock_in' => now(),
            'clock_out' => null,
            'latitude' => $validated['latitude'] ?? null,
            'longitude' => $validated['longitude'] ?? null,
            'accuracy_m' => $validated['accuracy_m'] ?? null,
            'distance_m' => $distanceM,
            'inside_area' => $insideArea,
            'work_location_id' => $locId,
            'late_minutes' => $lateMinutes,
            'face_score' => $faceScore,
            'face_photo_path' => $facePhotoPath,
            'device_id' => $validated['device_id'] ?? null,
            'status' => 'pending_sync',
            'source' => 'online',
        ]);

        $timeStr = $nowLocal->format('H.i');
        $this->notifier->notify(
            $userId,
            Notifier::ABSENSI,
            "Clock-in tercatat {$timeStr}",
            $insideArea === false ? 'Tercatat di luar area kantor.' : 'Wajah dan lokasi terverifikasi.',
            ['clock_record_id' => $record->id, 'type' => 'clock_in']
        );

        if ($insideArea === false || $lateMinutes > AttendanceReport::GRACE_MINUTES) {
            $statusAlert = $insideArea === false ? "di luar area ({$distanceM} m)" : "terlambat {$lateMinutes} menit";
            $this->notifier->notifyHr(
                Notifier::ABSENSI,
                "Presensi {$user->name} {$statusAlert}",
                "Tercatat pukul {$timeStr} WIB.",
                ['clock_record_id' => $record->id, 'type' => 'clock_in_alert']
            );
        } else {
            $this->notifier->notifyHr(
                Notifier::ABSENSI,
                "{$user->name} clock-in tepat waktu",
                "Tercatat pukul {$timeStr} WIB · lokasi kantor terverifikasi.",
                ['clock_record_id' => $record->id, 'type' => 'clock_in']
            );
        }

        return ApiResponse::success([
            'id' => $record->id,
            'date' => $today,
            'clock_in' => $record->clock_in->toIso8601String(),
            'late_minutes' => $lateMinutes,
            'inside_area' => $insideArea,
            'distance_m' => $distanceM,
            'status' => $record->status,
            'attendance_status' => $lateMinutes > AttendanceReport::GRACE_MINUTES ? 'terlambat' : 'hadir',
        ]);
    }

    public function out(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $today = $this->report->today()->toDateString();

        $record = ClockRecord::query()
            ->where('user_id', $userId)
            ->whereDate('date', $today)
            ->whereNotNull('clock_in')
            ->whereNull('clock_out')
            ->first();

        if ($record === null) {
            return ApiResponse::error('Belum ada absen masuk hari ini.', 422);
        }

        $validated = $request->validate([
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'photo' => ['nullable', 'image', 'max:10240'],
        ]);

        if ($request->hasFile('photo')) {
            $file = $request->file('photo');
            $ext = $file->getClientOriginalExtension() ?: 'jpg';
            $filename = "clock_out_{$userId}_{$today}_" . time() . ".{$ext}";
            $facePhotoPath = $file->storeAs("attendance_photos/{$userId}", $filename, 'local');
            $fullProbe = storage_path("app/private/{$facePhotoPath}");
            if (! file_exists($fullProbe)) {
                $fullProbe = storage_path("app/{$facePhotoPath}");
            }

            $verif = $this->faceVerifier->verify($userId, $fullProbe);
            if (! $verif['matched']) {
                return ApiResponse::error(
                    $verif['message'] ?? 'Verifikasi biometrik ditolak. Wajah tidak cocok dengan template terdaftar.',
                    422,
                    ['face_score' => $verif['score'], 'matched' => false]
                );
            }
        }

        $record->update([
            'clock_out' => now(),
            'out_latitude' => $validated['latitude'] ?? null,
            'out_longitude' => $validated['longitude'] ?? null,
            'status' => 'synced',
        ]);

        $in = CarbonImmutable::parse($record->clock_in, 'UTC')->setTimezone(AttendanceReport::TZ);
        $out = CarbonImmutable::now(AttendanceReport::TZ);
        $durationMinutes = max(0, (int) floor(($out->getTimestamp() - $in->getTimestamp()) / 60));
        $hours = intdiv($durationMinutes, 60);
        $mins = $durationMinutes % 60;

        $this->notifier->notify(
            $userId,
            Notifier::ABSENSI,
            "Clock-out tercatat {$out->format('H.i')}",
            "Total kerja hari ini {$hours} jam {$mins} menit.",
            ['clock_record_id' => $record->id, 'type' => 'clock_out']
        );

        $this->notifier->notifyHr(
            Notifier::ABSENSI,
            "{$user->name} clock-out selesai kerja",
            "Pukul {$out->format('H.i')} WIB · total kerja {$hours} jam {$mins} menit.",
            ['clock_record_id' => $record->id, 'type' => 'clock_out']
        );

        return ApiResponse::success([
            'id' => $record->id,
            'clock_out' => $record->clock_out->toIso8601String(),
            'duration_minutes' => $durationMinutes,
            'status' => $record->status,
            'attendance_status' => 'selesai',
        ]);
    }

    public function index(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $ctx = $this->report->context($userId);

        $monthParam = $request->query('month');
        $yearParam = $request->query('year');

        if ($monthParam !== null) {
            // YYYY-MM or number 1..12
            if (str_contains($monthParam, '-')) {
                [$y, $m] = array_map('intval', explode('-', $monthParam));
            } else {
                $m = (int) $monthParam;
                $y = $yearParam !== null ? (int) $yearParam : (int) $this->report->today()->year;
            }
            $from = CarbonImmutable::create($y, $m, 1, 0, 0, 0, AttendanceReport::TZ);
            $to = $from->endOfMonth();
        } else {
            // Default: current month
            $today = $this->report->today();
            $from = $today->startOfMonth();
            $to = $today;
        }

        $days = $this->report->days($userId, $from, $to, $ctx);
        $summary = $this->report->summarize($days);

        return ApiResponse::success([
            'month' => $from->format('Y-m'),
            'summary' => $summary,
            'days' => $days,
        ]);
    }

    public function summary(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $ctx = $this->report->context($userId);

        $monthParam = $request->query('month');
        if ($monthParam !== null) {
            if (str_contains($monthParam, '-')) {
                [$y, $m] = array_map('intval', explode('-', $monthParam));
            } else {
                $m = (int) $monthParam;
                $y = (int) $this->report->today()->year;
            }
            $from = CarbonImmutable::create($y, $m, 1, 0, 0, 0, AttendanceReport::TZ);
            $to = $from->endOfMonth();
        } else {
            $today = $this->report->today();
            $from = $today->startOfMonth();
            $to = $today;
        }

        $days = $this->report->days($userId, $from, $to, $ctx);
        $summary = $this->report->summarize($days);

        return ApiResponse::success([
            'month' => $from->format('Y-m'),
            'month_name' => $from->locale('id')->isoFormat('MMMM Y'),
            ...$summary,
        ]);
    }

    public function stats(Request $request): ApiResponse
    {
        $user = $request->user();
        if (! $user) {
            return ApiResponse::error('Tidak terautentikasi.', 401);
        }

        $userId = (int) $user->getAuthIdentifier();
        $ctx = $this->report->context($userId);
        $today = $this->report->today();

        $range = $request->query('range', 'month'); // week, month, 3month
        $from = match ($range) {
            'week' => $today->startOfWeek(),
            '3month', 'quarter' => $today->subMonths(2)->startOfMonth(),
            default => $today->startOfMonth(),
        };

        $days = $this->report->days($userId, $from, $today, $ctx);
        $summary = $this->report->summarize($days);
        $streak = $this->report->streak($days);
        $badges = $this->report->badges($summary, $streak);
        $insights = $this->report->insights($summary, $days, $ctx['shift'], $streak);

        // Compute dynamic avg_clock_out and daily_hours (Mon-Fri)
        $outMinutes = [];
        $weekdayTotals = [1 => 0.0, 2 => 0.0, 3 => 0.0, 4 => 0.0, 5 => 0.0];
        $weekdayCounts = [1 => 0, 2 => 0, 3 => 0, 4 => 0, 5 => 0];
        foreach ($days as $d) {
            if (! empty($d['clock_out']) && preg_match('/^(\d{2})\.(\d{2})$/', (string) $d['clock_out'], $m)) {
                $outMinutes[] = ((int) $m[1]) * 60 + (int) $m[2];
            }
            $dow = CarbonImmutable::parse($d['date'])->dayOfWeekIso;
            if ($dow >= 1 && $dow <= 5 && ($d['worked_minutes'] ?? 0) > 0) {
                $weekdayTotals[$dow] += ((float) $d['worked_minutes']) / 60.0;
                $weekdayCounts[$dow]++;
            }
        }
        $avgClockOut = null;
        if (! empty($outMinutes)) {
            $avgM = (int) round(array_sum($outMinutes) / count($outMinutes));
            $avgClockOut = sprintf('%02d.%02d', intdiv($avgM, 60), $avgM % 60);
        }
        $dailyHours = [];
        for ($w = 1; $w <= 5; $w++) {
            $dailyHours[] = $weekdayCounts[$w] > 0 ? round($weekdayTotals[$w] / $weekdayCounts[$w], 1) : 0.0;
        }

        // Compute last 8 weeks late minutes trend from clock_records
        $weeklyLabels = [];
        $weeklyLate = [];
        for ($i = 7; $i >= 0; $i--) {
            $wStart = $today->subWeeks($i)->startOfWeek();
            $wEnd = $today->subWeeks($i)->endOfWeek();
            $weeklyLabels[] = 'M' . $wStart->isoWeek();
            $lateSum = (int) ClockRecord::query()
                ->where('user_id', $userId)
                ->whereBetween('date', [$wStart->toDateString(), $wEnd->toDateString()])
                ->sum('late_minutes');
            $weeklyLate[] = max(0, $lateSum);
        }

        return ApiResponse::success([
            'range' => $range,
            'from' => $from->toDateString(),
            'to' => $today->toDateString(),
            'score' => $summary['score'] ?? 0,
            'components' => $summary['components'] ?? [],
            'streak' => $streak,
            'badges' => $badges,
            'insights' => $insights,
            'summary' => $summary,
            'avg_clock_in' => $summary['avg_clock_in'] ?? null,
            'avg_clock_out' => $avgClockOut,
            'daily_hours' => $dailyHours,
            'weekly_late_labels' => $weeklyLabels,
            'weekly_late_minutes' => $weeklyLate,
        ]);
    }
}
