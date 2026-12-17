<?php

namespace App\Modules\Employees\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Employees\Application\GetEmployeeDetail\GetEmployeeDetailUseCase;
use App\Modules\Employees\Application\GetEmployeeOptions\GetEmployeeOptionsUseCase;
use App\Modules\Employees\Application\Invitations\ResendInvitation;
use App\Modules\Employees\Application\ResetEmployeePassword\ResetEmployeePasswordUseCase;
use App\Modules\Employees\Contracts\Data\CreateEmployeeInput;
use App\Modules\Employees\Contracts\EmployeeCreator;
use App\Modules\Employees\Http\Requests\CreateEmployeeRequest;
use App\Modules\Employees\Http\Requests\ResendInvitationRequest;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class HrEmployeeController extends Controller
{
    public function __construct(
        private readonly EmployeeCreator $creator,
    ) {}

    public function index(Request $request): ApiResponse
    {
        $search = $request->query('search');
        $divisionId = $request->query('division_id');
        $status = $request->query('status');

        $query = \App\Modules\Employees\Infrastructure\Models\Employee::query()
            ->with(['division']);

        if ($search) {
            $query->where(function ($q) use ($search) {
                $q->where('full_name', 'like', "%{$search}%")
                    ->orWhere('employee_number', 'like', "%{$search}%")
                    ->orWhere('job_title', 'like', "%{$search}%");
            });
        }

        if ($divisionId) {
            $query->where('division_id', $divisionId);
        }

        if ($status && $status !== 'all') {
            $query->where('employment_status', $status);
        } else {
            $query->where('employment_status', '!=', 'terminated');
        }

        $employees = $query->orderBy('full_name')->get();
        $employeeIds = $employees->pluck('id')->all();
        $userIds = $employees->pluck('user_id')->filter()->all();

        $today = \Carbon\CarbonImmutable::now('Asia/Jakarta');
        $todayStr = $today->toDateString();
        $thirtyDaysAgo = $today->subDays(30)->toDateString();

        // 1. Fetch today's clock records
        $todayClockRecords = empty($userIds) ? collect() : \Illuminate\Support\Facades\DB::table('clock_records')
            ->whereIn('user_id', $userIds)
            ->whereDate('date', $todayStr)
            ->get()
            ->keyBy('user_id');

        // 2. Fetch today's approved leave/permit requests
        $todayLeaves = empty($employeeIds) ? collect() : \Illuminate\Support\Facades\DB::table('administrative_requests')
            ->whereIn('employee_id', $employeeIds)
            ->where('status', 'approved')
            ->whereDate('start_date', '<=', $todayStr)
            ->whereDate('end_date', '>=', $todayStr)
            ->pluck('employee_id')
            ->flip()
            ->all();

        // 3. Fetch past 30 days clock records for discipline score calculation
        $recentClockRecords = empty($userIds) ? collect() : \Illuminate\Support\Facades\DB::table('clock_records')
            ->whereIn('user_id', $userIds)
            ->whereDate('date', '>=', $thirtyDaysAgo)
            ->whereDate('date', '<=', $todayStr)
            ->get()
            ->groupBy('user_id');

        // 4. Pending invitations
        $pendingInvitations = \Illuminate\Support\Facades\DB::table('employee_invitations')
            ->whereIn('employee_id', $employeeIds)
            ->where('status', 'pending')
            ->pluck('employee_id')
            ->flip()
            ->all();

        return ApiResponse::success($employees->map(function ($e) use ($todayClockRecords, $todayLeaves, $recentClockRecords, $pendingInvitations) {
            $faceRegistered = $e->face_registered_at !== null;
            $hasPendingInvitation = isset($pendingInvitations[$e->id]);
            $isFullyRegistered = $e->user_id !== null && $faceRegistered;

            // Determine status
            $clockToday = $e->user_id ? ($todayClockRecords->get($e->user_id)) : null;
            $isOnLeave = isset($todayLeaves[$e->id]);

            if ($clockToday && $clockToday->clock_in !== null) {
                $attStatus = ((int) ($clockToday->late_minutes ?? 0)) > 15 ? 'terlambat' : 'hadir';
            } elseif ($isOnLeave) {
                $attStatus = 'cuti';
            } elseif (! $isFullyRegistered && $hasPendingInvitation) {
                $attStatus = 'menunggu';
            } else {
                $attStatus = 'absen';
            }

            // Calculate Score (0-100)
            $score = null;
            if ($isFullyRegistered) {
                $userRecords = $e->user_id ? ($recentClockRecords->get($e->user_id) ?? collect()) : collect();
                if ($userRecords->isEmpty()) {
                    // Active and fully registered with no infractions: clean 100
                    $score = 100;
                } else {
                    $attended = $userRecords->whereNotNull('clock_in')->count();
                    $hadir = $userRecords->whereNotNull('clock_in')->where('late_minutes', '<=', 15)->count();
                    $completed = $userRecords->whereNotNull('clock_in')->whereNotNull('clock_out')->count();
                    $absen = $userRecords->whereNull('clock_in')->count();
                    $expected = max(1, $attended + $absen);

                    $punctual = $attended > 0 ? (40.0 * $hadir / $attended) : 0.0;
                    $presence = 40.0 * $attended / $expected;
                    $complete = $attended > 0 ? (20.0 * $completed / $attended) : 0.0;

                    $score = (int) round($punctual + $presence + $complete);
                    $score = max(0, min(100, $score));
                }
            }

            return [
                'id' => $e->id,
                'user_id' => $e->user_id,
                'employee_number' => $e->employee_number,
                'name' => $e->full_name,
                'email' => $e->work_email,
                'phone' => $e->phone_e164,
                'role' => $e->job_title ?? 'Karyawan',
                'division' => $e->division?->name ?? 'Operasional',
                'status' => $attStatus,
                'employment_status' => $e->employment_status,
                'face_registered' => $faceRegistered,
                'employment_start' => $e->employment_start?->toDateString(),
                'score' => $score,
            ];
        }));
    }

    public function destroy(int $id): ApiResponse
    {
        $employee = \App\Modules\Employees\Infrastructure\Models\Employee::findOrFail($id);
        $empName = $employee->full_name;
        $userId = $employee->user_id;

        \Illuminate\Support\Facades\DB::transaction(function () use ($employee, $userId, $id) {
            // 1. Delete face templates and security/clock records
            if ($userId) {
                \Illuminate\Support\Facades\DB::table('face_templates')->where('user_id', $userId)->delete();
                \Illuminate\Support\Facades\DB::table('clock_records')->where('user_id', $userId)->delete();
                \Illuminate\Support\Facades\DB::table('security_events')->where('actor_user_id', $userId)->delete();
                \Illuminate\Support\Facades\DB::table('personal_access_tokens')->where('tokenable_id', $userId)->delete();
            }

            // 2. Delete tasks and submissions
            $taskIds = \Illuminate\Support\Facades\DB::table('tasks')->where('employee_id', $id)->pluck('id')->all();
            if (! empty($taskIds)) {
                \Illuminate\Support\Facades\DB::table('task_submissions')->whereIn('task_id', $taskIds)->delete();
                \Illuminate\Support\Facades\DB::table('tasks')->whereIn('id', $taskIds)->delete();
            }

            // 3. Delete administrative requests and attachments
            $reqIds = \Illuminate\Support\Facades\DB::table('administrative_requests')->where('employee_id', $id)->pluck('id')->all();
            if (! empty($reqIds)) {
                \Illuminate\Support\Facades\DB::table('administrative_request_attachments')->whereIn('request_id', $reqIds)->delete();
                \Illuminate\Support\Facades\DB::table('administrative_requests')->whereIn('id', $reqIds)->delete();
            }

            // 4. Delete salary statements
            \Illuminate\Support\Facades\DB::table('salary_statements')->where('employee_id', $id)->delete();

            // 5. Delete employee assignments & invitations
            $invitationIds = \Illuminate\Support\Facades\DB::table('employee_invitations')->where('employee_id', $id)->pluck('id')->all();
            if (! empty($invitationIds)) {
                \Illuminate\Support\Facades\DB::table('invitation_deliveries')->whereIn('invitation_id', $invitationIds)->delete();
                \Illuminate\Support\Facades\DB::table('employee_invitations')->whereIn('id', $invitationIds)->delete();
            }
            \Illuminate\Support\Facades\DB::table('employee_shift_assignments')->where('employee_id', $id)->delete();
            \Illuminate\Support\Facades\DB::table('employee_work_location_assignments')->where('employee_id', $id)->delete();
            \Illuminate\Support\Facades\DB::table('employee_compensations')->where('employee_id', $id)->delete();

            // 6. Delete employee record
            $employee->delete();

            // 7. Delete user account
            if ($userId) {
                \Illuminate\Support\Facades\DB::table('users')->where('id', $userId)->delete();
            }
        });

        return ApiResponse::success(null, "Karyawan {$empName} berhasil dihapus.");
    }

    public function options(GetEmployeeOptionsUseCase $useCase): ApiResponse
    {
        return ApiResponse::success($useCase->execute());
    }

    public function show(int $id, GetEmployeeDetailUseCase $useCase): ApiResponse
    {
        return ApiResponse::success($useCase->execute($id));
    }

    public function resetPassword(
        int $id,
        Request $request,
        ResetEmployeePasswordUseCase $useCase,
    ): ApiResponse {
        return ApiResponse::success(
            $useCase->execute($id, $request->user()?->id),
            'Kata sandi sementara berhasil dibuat.',
        );
    }

    public function resendInvitation(
        int $id,
        ResendInvitationRequest $request,
        ResendInvitation $useCase,
    ): ApiResponse {
        return ApiResponse::success(
            $useCase->execute(
                employeeId: $id,
                channels: $request->validated('channels'),
                expiresInDays: $request->validated('expires_in_days') === null
                    ? null
                    : (int) $request->validated('expires_in_days'),
                actorUserId: $request->user()?->id,
            ),
            'Undangan baru berhasil dibuat.',
            201,
        );
    }

    public function store(CreateEmployeeRequest $request): ApiResponse
    {
        $input = new CreateEmployeeInput(
            fullName: (string) $request->validated('full_name'),
            email: (string) $request->validated('email'),
            phone: $request->validated('phone'),
            divisionId: (int) $request->validated('division_id'),
            jobTitle: (string) $request->validated('job_title'),
            managerId: $request->validated('manager_id') ? (int) $request->validated('manager_id') : null,
            employmentStart: (string) $request->validated('employment_start'),
            employmentStatus: (string) ($request->validated('employment_status') ?? 'probation'),
            shiftId: (int) $request->validated('shift_id'),
            workLocationId: (int) $request->validated('work_location_id'),
            baseSalary: (float) $request->input('compensation.base_salary'),
            transportAllowance: (float) ($request->input('compensation.transport_allowance') ?? 0),
            mealAllowance: (float) ($request->input('compensation.meal_allowance') ?? 0),
            sendInvitation: (bool) ($request->validated('send_invitation') ?? true),
            invitationChannels: (array) ($request->validated('invitation_channels') ?? ['email', 'whatsapp']),
            invitationExpiresInDays: (int) ($request->validated('invitation_expires_in_days') ?? 3),
        );

        $result = $this->creator->create($input, $request->user()?->id);

        $payload = [
            'employee' => $result->employeeData,
            'compensation' => $result->compensationData,
            'shift_assignment' => $result->shiftAssignmentData,
            'work_location_assignment' => $result->workLocationAssignmentData,
            'must_change_password' => $result->mustChangePassword,
        ];

        if ($result->invitationData !== null) {
            $payload['invitation'] = $result->invitationData;
        } else {
            // Without an invitation the employee has no link to set a password
            // from, so HR is the only way to hand over the temporary one.
            $payload['initial_password'] = $result->initialPassword;
        }

        return ApiResponse::success($payload, null, 201);
    }

    public function storeNote(int $id, Request $request): ApiResponse
    {
        $employee = \App\Modules\Employees\Infrastructure\Models\Employee::findOrFail($id);
        $validated = $request->validate([
            'body' => ['required', 'string', 'min:2', 'max:2000'],
        ]);

        $actor = $request->user();
        $noteId = \Illuminate\Support\Facades\DB::table('employee_hr_notes')->insertGetId([
            'employee_id' => $employee->id,
            'author_user_id' => $actor?->id,
            'author_name' => (string) ($actor?->name ?? 'HR Admin'),
            'body' => trim((string) $validated['body']),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        try {
            app(\App\Modules\Audit\Contracts\AuditLogger::class)->log(
                entityType: 'employee',
                entityId: (string) $employee->id,
                action: 'employee.hr_note_added',
                afterSnapshot: ['note_id' => $noteId, 'body' => trim((string) $validated['body'])],
                actorUserId: $actor?->id,
                ipAddress: $request->ip(),
                userAgent: $request->userAgent(),
            );
        } catch (\Throwable) {
        }

        $note = \Illuminate\Support\Facades\DB::table('employee_hr_notes')->where('id', $noteId)->first();

        return ApiResponse::success([
            'note' => [
                'id' => (int) $note->id,
                'author_name' => (string) $note->author_name,
                'body' => (string) $note->body,
                'created_at' => $note->created_at,
            ],
        ], 'Catatan HR berhasil disimpan.', 201);
    }

    public function resetDevice(int $id, Request $request): ApiResponse
    {
        $employee = \App\Modules\Employees\Infrastructure\Models\Employee::findOrFail($id);
        $actor = $request->user();
        $revokedTokens = 0;

        if ($employee->user_id !== null) {
            $revokedTokens = \Illuminate\Support\Facades\DB::table('personal_access_tokens')
                ->where('tokenable_id', $employee->user_id)
                ->delete();

            try {
                \Illuminate\Support\Facades\DB::table('security_events')->insert([
                    'event' => 'device.reset_by_hr',
                    'actor_user_id' => $employee->user_id,
                    'context' => json_encode([
                        'revoked_tokens' => $revokedTokens,
                        'hr_user_id' => $actor?->id,
                    ]),
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            } catch (\Throwable) {
            }

            try {
                app(\App\Modules\Notifications\Contracts\Notifier::class)->notify(
                    (int) $employee->user_id,
                    \App\Modules\Notifications\Contracts\Notifier::SISTEM,
                    'Perangkat akun direset oleh HR',
                    'Sesi perangkat lama Anda telah dicabut. Silakan masuk kembali di perangkat Anda.',
                    ['employee_id' => $employee->id],
                );
            } catch (\Throwable) {
            }
        }

        try {
            app(\App\Modules\Audit\Contracts\AuditLogger::class)->log(
                entityType: 'employee',
                entityId: (string) $employee->id,
                action: 'employee.device_reset',
                afterSnapshot: ['revoked_tokens' => $revokedTokens],
                actorUserId: $actor?->id,
                ipAddress: $request->ip(),
                userAgent: $request->userAgent(),
            );
        } catch (\Throwable) {
        }

        return ApiResponse::success([
            'employee_id' => $employee->id,
            'revoked_tokens' => $revokedTokens,
        ], "Perangkat {$employee->full_name} berhasil direset ({$revokedTokens} sesi dicabut).");
    }

    public function remind(int $id, Request $request): ApiResponse
    {
        $employee = \App\Modules\Employees\Infrastructure\Models\Employee::findOrFail($id);
        $validated = $request->validate([
            'title' => ['nullable', 'string', 'max:120'],
            'message' => ['nullable', 'string', 'max:500'],
        ]);

        if ($employee->user_id === null) {
            return ApiResponse::success(
                ['sent' => false],
                "{$employee->full_name} belum mengaktifkan akun.",
            );
        }

        $title = trim((string) ($validated['title'] ?? 'Pengingat dari HR'));
        $body = trim((string) ($validated['message'] ?? 'Jangan lupa melakukan presensi atau menyelesaikan tugas Anda hari ini.'));

        app(\App\Modules\Notifications\Contracts\Notifier::class)->notify(
            (int) $employee->user_id,
            \App\Modules\Notifications\Contracts\Notifier::ABSENSI,
            $title,
            $body,
            ['employee_id' => $employee->id, 'from_hr' => true],
        );

        return ApiResponse::success([
            'sent' => true,
            'employee_id' => $employee->id,
        ], "Pengingat berhasil dikirim ke {$employee->full_name}.");
    }

    public function remindTeam(Request $request): ApiResponse
    {
        $validated = $request->validate([
            'message' => ['nullable', 'string', 'max:500'],
            'division_id' => ['nullable', 'integer'],
        ]);

        $todayStr = \Carbon\CarbonImmutable::now('Asia/Jakarta')->toDateString();
        $query = \App\Modules\Employees\Infrastructure\Models\Employee::query()
            ->where('employment_status', '!=', 'terminated')
            ->whereNotNull('user_id');

        if (! empty($validated['division_id'])) {
            $query->where('division_id', (int) $validated['division_id']);
        }

        $employees = $query->get();
        $clockedUserIds = \Illuminate\Support\Facades\DB::table('clock_records')
            ->whereDate('date', $todayStr)
            ->whereNotNull('clock_in')
            ->pluck('user_id')
            ->flip()
            ->all();

        $body = trim((string) ($validated['message'] ?? 'Pengingat presensi: mohon segera lakukan clock-in hari ini.'));
        $notifier = app(\App\Modules\Notifications\Contracts\Notifier::class);
        $count = 0;

        foreach ($employees as $emp) {
            if (! isset($clockedUserIds[$emp->user_id])) {
                $notifier->notify(
                    (int) $emp->user_id,
                    \App\Modules\Notifications\Contracts\Notifier::ABSENSI,
                    'Pengingat Presensi Tim',
                    $body,
                    ['employee_id' => $emp->id, 'from_hr' => true],
                );
                $count++;
            }
        }

        return ApiResponse::success([
            'notified_count' => $count,
        ], $count > 0
            ? "Pengingat berhasil dikirim ke {$count} karyawan yang belum presensi."
            : 'Semua karyawan aktif sudah melakukan presensi hari ini.');
    }
}
