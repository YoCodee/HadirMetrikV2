<?php

namespace App\Modules\Employees\Application\GetEmployeeDetail;

use App\Modules\Employees\Infrastructure\Models\Employee;
use App\Modules\Employees\Infrastructure\Models\EmployeeCompensation;
use App\Modules\Employees\Infrastructure\Models\EmployeeInvitation;
use App\Modules\Employees\Infrastructure\Models\EmployeeShiftAssignment;
use App\Modules\Employees\Infrastructure\Models\EmployeeWorkLocationAssignment;

final class GetEmployeeDetailUseCase
{
    /**
     * @return array<string, mixed>
     */
    public function execute(int $employeeId): array
    {
        $employee = Employee::query()
            ->with(['division', 'manager'])
            ->findOrFail($employeeId);

        return [
            'employee' => $this->employeeData($employee),
            'compensation' => $this->activeCompensation($employee->id),
            'shift_assignment' => $this->activeShiftAssignment($employee->id),
            'work_location_assignment' => $this->activeWorkLocationAssignment($employee->id),
            'invitation' => $this->latestInvitation($employee->id),
            'attendance' => $this->attendanceData($employee),
            'security' => $this->securityData($employee),
            'tasks' => $this->tasksData($employee->id),
            'requests' => $this->requestsData($employee->id),
            'hr_notes' => $this->hrNotesData($employee->id),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function employeeData(Employee $employee): array
    {
        return [
            'id' => $employee->id,
            'employee_number' => $employee->employee_number,
            'full_name' => $employee->full_name,
            'work_email' => $employee->work_email,
            'phone_e164' => $employee->phone_e164,
            'division' => $employee->division === null ? null : [
                'id' => $employee->division->id,
                'name' => $employee->division->name,
            ],
            'job_title' => $employee->job_title,
            'manager' => $employee->manager === null ? null : [
                'id' => $employee->manager->id,
                'full_name' => $employee->manager->full_name,
                'employee_number' => $employee->manager->employee_number,
            ],
            'employment_start' => $employee->employment_start?->format('Y-m-d'),
            'employment_status' => $employee->employment_status,
            'face_registered_at' => $employee->face_registered_at?->toIso8601String(),
        ];
    }

    /**
     * @return array<string, string>|null
     */
    private function activeCompensation(int $employeeId): ?array
    {
        $compensation = EmployeeCompensation::query()
            ->where('employee_id', $employeeId)
            ->where('effective_from', '<=', now()->toDateString())
            ->where(function ($query): void {
                $query->whereNull('effective_to')
                    ->orWhere('effective_to', '>=', now()->toDateString());
            })
            ->orderByDesc('effective_from')
            ->orderByDesc('id')
            ->first();

        if ($compensation === null) {
            return null;
        }

        $totalMonthly = (float) $compensation->base_salary
            + (float) $compensation->transport_allowance
            + (float) $compensation->meal_allowance;

        return [
            'base_salary' => number_format((float) $compensation->base_salary, 2, '.', ''),
            'transport_allowance' => number_format((float) $compensation->transport_allowance, 2, '.', ''),
            'meal_allowance' => number_format((float) $compensation->meal_allowance, 2, '.', ''),
            'total_monthly' => number_format($totalMonthly, 2, '.', ''),
            'currency' => $compensation->currency,
        ];
    }

    /**
     * @return array<string, mixed>|null
     */
    private function activeShiftAssignment(int $employeeId): ?array
    {
        $assignment = EmployeeShiftAssignment::query()
            ->with('shift')
            ->where('employee_id', $employeeId)
            ->where('effective_from', '<=', now()->toDateString())
            ->where(function ($query): void {
                $query->whereNull('effective_to')
                    ->orWhere('effective_to', '>=', now()->toDateString());
            })
            ->orderByDesc('effective_from')
            ->orderByDesc('id')
            ->first();

        if ($assignment === null) {
            return null;
        }

        return [
            'shift_id' => $assignment->shift_id,
            'name' => $assignment->shift->name,
            'is_overnight' => $assignment->shift->is_overnight,
            'effective_from' => $assignment->effective_from->format('Y-m-d'),
        ];
    }

    /**
     * @return array<string, mixed>|null
     */
    private function activeWorkLocationAssignment(int $employeeId): ?array
    {
        $assignment = EmployeeWorkLocationAssignment::query()
            ->with('workLocation')
            ->where('employee_id', $employeeId)
            ->where('effective_from', '<=', now()->toDateString())
            ->where(function ($query): void {
                $query->whereNull('effective_to')
                    ->orWhere('effective_to', '>=', now()->toDateString());
            })
            ->orderByDesc('effective_from')
            ->orderByDesc('id')
            ->first();

        if ($assignment === null) {
            return null;
        }

        return [
            'work_location_id' => $assignment->work_location_id,
            'name' => $assignment->workLocation->name,
            'effective_from' => $assignment->effective_from->format('Y-m-d'),
        ];
    }

    /**
     * @return array<string, mixed>|null
     */
    private function latestInvitation(int $employeeId): ?array
    {
        $invitation = EmployeeInvitation::query()
            ->with(['deliveries' => fn ($query) => $query->orderBy('id')])
            ->where('employee_id', $employeeId)
            ->latest('id')
            ->first();

        if ($invitation === null) {
            return null;
        }

        return [
            'id' => $invitation->id,
            'status' => $invitation->status,
            'requested_channels' => $invitation->requested_channels,
            'expires_at' => $invitation->expires_at->toIso8601String(),
            'deliveries' => $invitation->deliveries
                ->map(fn ($delivery): array => [
                    'channel' => $delivery->channel,
                    'recipient' => $delivery->recipient,
                    'status' => $delivery->status,
                ])
                ->all(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function attendanceData(Employee $employee): array
    {
        $userId = $employee->user_id;
        $today = \Carbon\CarbonImmutable::now('Asia/Jakarta');
        $todayStr = $today->toDateString();
        $thirtyDaysAgo = $today->subDays(30)->toDateString();

        $clockToday = null;
        if ($userId) {
            $clockToday = \Illuminate\Support\Facades\DB::table('clock_records')
                ->where('user_id', $userId)
                ->whereDate('date', $todayStr)
                ->first();
        }

        $leaveToday = \Illuminate\Support\Facades\DB::table('administrative_requests')
            ->where('employee_id', $employee->id)
            ->where('status', 'approved')
            ->whereDate('start_date', '<=', $todayStr)
            ->whereDate('end_date', '>=', $todayStr)
            ->first();

        $faceRegistered = $employee->face_registered_at !== null;
        $isPending = ! $faceRegistered && $userId === null;

        if ($clockToday && $clockToday->clock_in !== null) {
            $statusToday = ((int) ($clockToday->late_minutes ?? 0)) > 15 ? 'terlambat' : 'hadir';
        } elseif ($leaveToday) {
            $statusToday = 'cuti';
        } elseif ($isPending) {
            $statusToday = 'menunggu';
        } else {
            $statusToday = 'absen';
        }

        // 30 Days stats
        $userRecords = $userId
            ? \Illuminate\Support\Facades\DB::table('clock_records')
                ->where('user_id', $userId)
                ->whereDate('date', '>=', $thirtyDaysAgo)
                ->whereDate('date', '<=', $todayStr)
                ->orderByDesc('date')
                ->get()
            : collect();

        $attended = $userRecords->whereNotNull('clock_in')->count();
        $hadir = $userRecords->whereNotNull('clock_in')->where('late_minutes', '<=', 15)->count();
        $terlambat = $userRecords->whereNotNull('clock_in')->where('late_minutes', '>', 15)->count();
        $completed = $userRecords->whereNotNull('clock_in')->whereNotNull('clock_out')->count();
        $absen = $userRecords->whereNull('clock_in')->count();
        $expected = max(1, $attended + $absen);

        if ($userId === null || ! $faceRegistered) {
            $score = 0;
        } elseif ($userRecords->isEmpty()) {
            $score = 100;
        } else {
            $punctual = $attended > 0 ? (40.0 * $hadir / $attended) : 0.0;
            $presence = 40.0 * $attended / $expected;
            $complete = $attended > 0 ? (20.0 * $completed / $attended) : 0.0;
            $score = (int) round($punctual + $presence + $complete);
            $score = max(0, min(100, $score));
        }

        $cutiCount = \Illuminate\Support\Facades\DB::table('administrative_requests')
            ->where('employee_id', $employee->id)
            ->where('status', 'approved')
            ->whereDate('start_date', '>=', $thirtyDaysAgo)
            ->count();

        // Recent 7 days list for history view
        $recentDays = [];
        $dayNamesId = [1 => 'Sen', 2 => 'Sel', 3 => 'Rab', 4 => 'Kam', 5 => 'Jum', 6 => 'Sab', 7 => 'Min'];
        $monthNamesId = [1 => 'Jan', 2 => 'Feb', 3 => 'Mar', 4 => 'Apr', 5 => 'Mei', 6 => 'Jun', 7 => 'Jul', 8 => 'Agu', 9 => 'Sep', 10 => 'Okt', 11 => 'Nov', 12 => 'Des'];

        for ($i = 0; $i < 7; $i++) {
            $cur = $today->subDays($i);
            $cDateStr = $cur->toDateString();
            $rec = $userRecords->firstWhere('date', $cDateStr);
            $dName = $dayNamesId[$cur->dayOfWeekIso] ?? $cur->format('D');
            $mName = $monthNamesId[$cur->month] ?? $cur->format('M');
            $fmtLabel = sprintf('%s, %d %s', $dName, $cur->day, $mName);

            $inStr = $rec && $rec->clock_in ? \Carbon\Carbon::parse($rec->clock_in)->format('H.i') : '-';
            $outStr = $rec && $rec->clock_out ? \Carbon\Carbon::parse($rec->clock_out)->format('H.i') : '-';
            $st = 'absen';
            if ($rec && $rec->clock_in) {
                $st = ((int) ($rec->late_minutes ?? 0)) > 15 ? 'terlambat' : 'hadir';
            }

            $recentDays[] = [
                'date' => $cDateStr,
                'day' => $cur->day,
                'label' => $fmtLabel,
                'clock_in' => $inStr,
                'clock_out' => $outStr,
                'status' => $st,
            ];
        }

        return [
            'status_today' => $statusToday,
            'clock_in_today' => $clockToday && $clockToday->clock_in ? \Carbon\Carbon::parse($clockToday->clock_in)->format('H.i') : null,
            'clock_out_today' => $clockToday && $clockToday->clock_out ? \Carbon\Carbon::parse($clockToday->clock_out)->format('H.i') : null,
            'score' => $score,
            'hadir_count' => $hadir,
            'terlambat_count' => $terlambat,
            'absen_count' => $absen,
            'cuti_count' => $cutiCount,
            'recent_days' => $recentDays,
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function securityData(Employee $employee): array
    {
        $userId = $employee->user_id;
        if (! $userId) {
            return [
                'risk_level' => 'Rendah',
                'events' => [],
            ];
        }

        $events = \Illuminate\Support\Facades\DB::table('security_events')
            ->where('actor_user_id', $userId)
            ->orderByDesc('created_at')
            ->limit(5)
            ->get()
            ->map(fn ($ev) => [
                'event_type' => $ev->event ?? 'security.event',
                'payload' => json_decode($ev->context ?? '{}', true),
                'created_at' => $ev->created_at,
            ])
            ->all();

        $suspiciousCount = count($events);
        $riskLevel = $suspiciousCount >= 3 ? 'Tinggi' : ($suspiciousCount >= 1 ? 'Sedang' : 'Rendah');

        return [
            'risk_level' => $riskLevel,
            'events' => $events,
        ];
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function tasksData(int $employeeId): array
    {
        if (! \Illuminate\Support\Facades\Schema::hasTable('task_assignments')) {
            return [];
        }

        return \Illuminate\Support\Facades\DB::table('task_assignments')
            ->join('tasks', 'tasks.id', '=', 'task_assignments.task_id')
            ->where('task_assignments.employee_id', $employeeId)
            ->orderByDesc('tasks.created_at')
            ->limit(25)
            ->select([
                'tasks.id',
                'tasks.title',
                'tasks.description',
                'tasks.priority',
                'task_assignments.status',
                'task_assignments.progress_percent',
                'tasks.due_at',
                'tasks.created_at',
            ])
            ->get()
            ->map(fn ($t) => [
                'id' => (int) $t->id,
                'title' => (string) $t->title,
                'description' => (string) ($t->description ?? ''),
                'priority' => (string) ($t->priority ?? 'medium'),
                'status' => (string) ($t->status ?? 'assigned'),
                'progress_percent' => (int) ($t->progress_percent ?? 0),
                'due_at' => $t->due_at,
                'created_at' => $t->created_at,
            ])
            ->all();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function requestsData(int $employeeId): array
    {
        if (! \Illuminate\Support\Facades\Schema::hasTable('administrative_requests')) {
            return [];
        }

        return \Illuminate\Support\Facades\DB::table('administrative_requests')
            ->where('employee_id', $employeeId)
            ->orderByDesc('created_at')
            ->limit(25)
            ->get()
            ->map(fn ($r) => [
                'id' => (int) $r->id,
                'type' => (string) ($r->type ?? 'izin'),
                'status' => (string) ($r->status ?? 'pending'),
                'start_date' => $r->start_date,
                'end_date' => $r->end_date,
                'reason' => (string) ($r->reason ?? ''),
                'created_at' => $r->created_at,
            ])
            ->all();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function hrNotesData(int $employeeId): array
    {
        if (! \Illuminate\Support\Facades\Schema::hasTable('employee_hr_notes')) {
            return [];
        }

        return \Illuminate\Support\Facades\DB::table('employee_hr_notes')
            ->where('employee_id', $employeeId)
            ->orderByDesc('created_at')
            ->limit(30)
            ->get()
            ->map(fn ($n) => [
                'id' => (int) $n->id,
                'author_name' => (string) $n->author_name,
                'body' => (string) $n->body,
                'created_at' => $n->created_at,
            ])
            ->all();
    }
}
