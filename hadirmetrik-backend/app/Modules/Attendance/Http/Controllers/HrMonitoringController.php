<?php

namespace App\Modules\Attendance\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use App\Shared\Http\ApiResponse;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

class HrMonitoringController extends Controller
{
    public function liveAttendance(Request $request): ApiResponse
    {
        $dateStr = $request->query('date', Carbon::today()->toDateString());
        $statusFilter = $request->query('status', 'all');
        $divisionId = $request->query('division_id') ? (int) $request->query('division_id') : null;
        $search = $request->query('search');

        $empQuery = DB::table('employees')
            ->where('employees.employment_status', '!=', 'terminated')
            ->leftJoin('divisions', 'divisions.id', '=', 'employees.division_id');

        if ($divisionId) {
            $empQuery->where('employees.division_id', $divisionId);
        }

        if ($search) {
            $empQuery->where(function ($q) use ($search) {
                $q->where('employees.full_name', 'like', "%{$search}%")
                    ->orWhere('employees.employee_number', 'like', "%{$search}%");
            });
        }

        $employees = $empQuery->select(
            'employees.id as employee_id',
            'employees.user_id',
            'employees.full_name',
            'employees.employee_number',
            'employees.job_title',
            'divisions.name as division_name'
        )->get();

        $userIds = $employees->pluck('user_id')->filter()->all();

        // Clock records for the given date
        $clockRecords = ClockRecord::whereDate('date', $dateStr)
            ->when(! empty($userIds), fn ($q) => $q->whereIn('user_id', $userIds))
            ->get()
            ->keyBy('user_id');

        // Check active leaves today
        $activeLeaves = collect();
        if (Schema::hasTable('administrative_requests')) {
            $activeLeaves = DB::table('administrative_requests')
                ->where('status', 'approved')
                ->whereDate('start_date', '<=', $dateStr)
                ->whereDate('end_date', '>=', $dateStr)
                ->when(! empty($userIds), fn ($q) => $q->whereIn('user_id', $userIds))
                ->get()
                ->keyBy('user_id');
        }

        // Get location assignments
        $locationAssignments = collect();
        if (Schema::hasTable('employee_work_location_assignments') && Schema::hasTable('work_locations')) {
            $locationAssignments = DB::table('employee_work_location_assignments')
                ->join('work_locations', 'work_locations.id', '=', 'employee_work_location_assignments.work_location_id')
                ->where('employee_work_location_assignments.effective_from', '<=', $dateStr)
                ->where(fn ($w) => $w->whereNull('employee_work_location_assignments.effective_to')->orWhere('employee_work_location_assignments.effective_to', '>=', $dateStr))
                ->select(
                    'employee_work_location_assignments.employee_id',
                    'work_locations.name as location_name',
                    'work_locations.latitude as office_lat',
                    'work_locations.longitude as office_lng',
                    'work_locations.geofence_radius_m as office_radius_m',
                )
                ->get()
                ->keyBy('employee_id');
        }

        $items = [];

        foreach ($employees as $emp) {
            /** @var ClockRecord|null $clock */
            $clock = $clockRecords->get($emp->user_id);
            $leave = $activeLeaves->get($emp->user_id);
            $locRow = $locationAssignments->get($emp->employee_id);
            $assignedLoc = $locRow?->location_name ?? 'Kantor Pusat';

            $clockInTime = null;
            $clockOutTime = null;
            $state = 'dalam';
            $statusLabel = 'Belum Absen';
            $distanceDesc = null;

            if ($clock && $clock->clock_in) {
                $clockInTime = Carbon::parse($clock->clock_in, 'UTC')->setTimezone('Asia/Jakarta')->format('H.i');
                if ($clock->clock_out) {
                    $clockOutTime = Carbon::parse($clock->clock_out, 'UTC')->setTimezone('Asia/Jakarta')->format('H.i');
                }

                if ($clock->inside_area === false || $clock->status === 'outside_area' || str_contains((string) $clock->status, 'outside')) {
                    $state = 'luar';
                    $statusLabel = 'Di Luar Area';
                    $distanceDesc = $clock->distance_m !== null
                        ? "{$clock->distance_m} m dari {$assignedLoc}"
                        : "Di luar area {$assignedLoc}";
                } elseif (($clock->late_minutes ?? 0) > 15 || $clock->status === 'late') {
                    $statusLabel = 'Terlambat';
                } elseif ($clock->clock_out) {
                    $statusLabel = 'Sudah Pulang';
                } else {
                    $statusLabel = 'Hadir';
                }
            } elseif ($leave) {
                $statusLabel = ucfirst($leave->type ?? 'Cuti');
                $state = 'cuti';
            }

            // Filtering by status
            if ($statusFilter !== 'all') {
                if ($statusFilter === 'present' && ! ($clock && $clock->clock_in)) {
                    continue;
                }
                if ($statusFilter === 'late' && $statusLabel !== 'Terlambat') {
                    continue;
                }
                if ($statusFilter === 'outside' && $state !== 'luar') {
                    continue;
                }
                if ($statusFilter === 'not_checked_out' && ! ($clock && $clock->clock_in && ! $clock->clock_out)) {
                    continue;
                }
                if ($statusFilter === 'on_leave' && ! $leave) {
                    continue;
                }
                if ($statusFilter === 'absent' && ($clock || $leave)) {
                    continue;
                }
            }

            $nameParts = explode(' ', trim($emp->full_name));
            $initials = '';
            foreach ($nameParts as $part) {
                if (! empty($part)) {
                    $initials .= strtoupper($part[0]);
                }
                if (strlen($initials) >= 2) {
                    break;
                }
            }

            $items[] = [
                'employee_id' => $emp->employee_id,
                'user_id' => $emp->user_id,
                'name' => $emp->full_name,
                'initials' => $initials ?: 'HM',
                'employee_number' => $emp->employee_number,
                'job_title' => $emp->job_title ?? 'Karyawan',
                'division' => $emp->division_name ?? 'Umum',
                'clock_in' => $clock?->clock_in?->toIso8601String(),
                'clock_out' => $clock?->clock_out?->toIso8601String(),
                'time' => $clockInTime ?? '--:--',
                'place' => $assignedLoc,
                'state' => $state,
                'status_label' => $statusLabel,
                'distance' => $distanceDesc,
                'latitude' => $clock?->latitude !== null ? (float) $clock->latitude : null,
                'longitude' => $clock?->longitude !== null ? (float) $clock->longitude : null,
                'office_lat' => $locRow?->office_lat !== null ? (float) $locRow->office_lat : null,
                'office_lng' => $locRow?->office_lng !== null ? (float) $locRow->office_lng : null,
                'office_radius_m' => $locRow?->office_radius_m !== null ? (int) $locRow->office_radius_m : 100,
            ];
        }

        return ApiResponse::success($items, 'Data presensi langsung berhasil dimuat.');
    }

    public function incidents(Request $request): ApiResponse
    {
        $status = $request->query('status', 'all');

        if (! Schema::hasTable('security_events')) {
            return ApiResponse::success([], 'Belum ada catatan insiden keamanan.');
        }

        $eventsQuery = DB::table('security_events')
            ->leftJoin('users', 'users.id', '=', 'security_events.actor_user_id')
            ->leftJoin('employees', 'employees.user_id', '=', 'users.id')
            ->leftJoin('divisions', 'divisions.id', '=', 'employees.division_id')
            ->whereIn('security_events.event', [
                'fake_gps_detected',
                'mock_location_detected',
                'location_spoofing',
                'geofence_breach',
                'device_mismatch',
                'security_incident',
            ])
            ->select(
                'security_events.id',
                'security_events.event',
                'security_events.context',
                'security_events.created_at',
                'employees.id as employee_id',
                'employees.full_name',
                'employees.employee_number',
                'employees.job_title',
                'divisions.name as division_name'
            )
            ->orderByDesc('security_events.id')
            ->limit(50);

        $events = $eventsQuery->get();

        $incidents = [];
        foreach ($events as $event) {
            $context = is_string($event->context) ? json_decode($event->context, true) : (array) ($event->context ?? []);
            $eventStatus = $context['status'] ?? 'pending_review';

            if ($status !== 'all' && $status !== $eventStatus) {
                continue;
            }

            $name = $event->full_name ?? ($context['employee_name'] ?? 'Karyawan');
            $nameParts = explode(' ', trim($name));
            $initials = '';
            foreach ($nameParts as $part) {
                if (! empty($part)) {
                    $initials .= strtoupper($part[0]);
                }
                if (strlen($initials) >= 2) {
                    break;
                }
            }

            $incidents[] = [
                'id' => $event->id,
                'event_type' => $event->event,
                'who' => [
                    'id' => $event->employee_id,
                    'name' => $name,
                    'initials' => $initials ?: 'HM',
                    'role' => $event->job_title ?? 'Karyawan',
                    'division' => $event->division_name ?? 'Umum',
                    'employee_number' => $event->employee_number ?? '-',
                ],
                'time' => Carbon::parse($event->created_at)->format('H.i'),
                'date' => Carbon::parse($event->created_at)->toDateString(),
                'place' => $context['place'] ?? 'Kantor Pusat',
                'reason' => $context['reason'] ?? 'Percobaan pemalsuan lokasi atau anomali perangkat',
                'risk' => (float) ($context['risk'] ?? 0.85),
                'high' => ((float) ($context['risk'] ?? 0.85)) >= 0.8,
                'device' => $context['device'] ?? 'Android Device',
                'os' => $context['os'] ?? 'Android 14',
                'signals' => $context['signals'] ?? [
                    ['icon' => 'mapPinOff', 'title' => 'Anomali Lokasi', 'desc' => 'Terdeteksi anomali pada kordinat atau provider'],
                ],
                'status' => $eventStatus,
                'latitude' => isset($context['latitude']) ? (float) $context['latitude'] : null,
                'longitude' => isset($context['longitude']) ? (float) $context['longitude'] : null,
            ];
        }

        return ApiResponse::success($incidents, 'Daftar insiden presensi berhasil dimuat.');
    }

    public function resolveIncident(Request $request, int $id): ApiResponse
    {
        $validated = $request->validate([
            'action' => 'required|in:valid,reject',
            'note' => 'nullable|string|max:500',
        ]);

        if (! Schema::hasTable('security_events')) {
            return ApiResponse::error('Tabel insiden tidak tersedia.', 404);
        }

        $event = DB::table('security_events')->where('id', $id)->first();
        if (! $event) {
            return ApiResponse::error('Insiden keamanan tidak ditemukan.', 404);
        }

        $context = is_string($event->context) ? json_decode($event->context, true) : (array) ($event->context ?? []);
        $newStatus = $validated['action'] === 'valid' ? 'resolved_valid' : 'resolved_rejected';
        $context['status'] = $newStatus;
        $context['resolved_at'] = Carbon::now()->toIso8601String();
        $context['resolved_by'] = $request->user()?->id;
        $context['resolution_note'] = $validated['note'] ?? null;

        DB::table('security_events')->where('id', $id)->update([
            'context' => json_encode($context),
            'updated_at' => Carbon::now(),
        ]);

        return ApiResponse::success([
            'id' => $id,
            'status' => $newStatus,
            'action' => $validated['action'],
        ], 'Insiden berhasil diperbarui.');
    }
}
