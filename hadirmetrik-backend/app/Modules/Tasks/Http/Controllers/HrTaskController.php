<?php

namespace App\Modules\Tasks\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Audit\Contracts\AuditLogger;
use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Tasks\Application\Exceptions\TaskForbidden;
use App\Modules\Tasks\Application\Exceptions\TaskNotFound;
use App\Modules\Tasks\Application\Exceptions\TaskStateConflict;
use App\Modules\Tasks\Application\Support\TaskAccess;
use App\Modules\Tasks\Http\Presenters\TaskPresenter;
use App\Modules\Tasks\Http\Requests\StoreTaskRequest;
use App\Modules\Tasks\Infrastructure\Models\Task;
use App\Modules\Tasks\Infrastructure\Models\TaskAssignment;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

final class HrTaskController extends Controller
{
    public function __construct(
        private readonly EmployeeDirectory $employees,
        private readonly TaskPresenter $presenter,
        private readonly TaskAccess $access,
        private readonly AuditLogger $auditLogger,
    ) {}

    public function index(Request $request): ApiResponse
    {
        $query = Task::query()->with('assignments')->latest();

        if ($request->filled('status')) {
            $query->where('status', $request->string('status'));
        }

        $paginator = $query->paginate(25);

        $allAssignments = $paginator->getCollection()->flatMap->assignments->all();
        $employeeIds = array_values(array_unique(array_map(
            fn (TaskAssignment $a): int => (int) $a->employee_id,
            $allAssignments
        )));
        $employeeNames = [];
        if (! empty($employeeIds)) {
            foreach ($this->employees->findActiveByIds($employeeIds) as $summary) {
                $employeeNames[$summary->id] = $summary->name;
            }
        }

        return ApiResponse::success([
            'tasks' => $paginator->getCollection()
                ->map(fn (Task $task): array => $this->presenter->summary($task) + [
                    'assignments' => $task->assignments
                        ->map(fn (TaskAssignment $assignment): array => $this->presenter->assignment($assignment, $employeeNames))
                        ->values()
                        ->all(),
                ])
                ->values()
                ->all(),
            'meta' => [
                'current_page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'last_page' => $paginator->lastPage(),
                'total' => $paginator->total(),
            ],
        ]);
    }

    public function show(Request $request, int $id): ApiResponse
    {
        $task = Task::query()->find($id);

        if ($task === null) {
            throw new TaskNotFound;
        }

        return ApiResponse::success([
            'task' => $this->presenter->detail($task),
        ]);
    }

    public function options(): ApiResponse
    {
        $employees = DB::table('employees')
            ->where('employment_status', '!=', 'terminated')
            ->select('id', 'user_id', 'full_name', 'division_id', 'job_title')
            ->orderBy('full_name')
            ->get();
        $divisions = DB::table('divisions')->where('is_active', true)->select('id', 'name')->orderBy('name')->get();

        return ApiResponse::success([
            'priorities' => [
                ['value' => 'high', 'label' => 'Tinggi'],
                ['value' => 'medium', 'label' => 'Sedang'],
                ['value' => 'low', 'label' => 'Rendah'],
            ],
            'employees' => $employees,
            'divisions' => $divisions,
        ]);
    }

    public function store(StoreTaskRequest $request): ApiResponse
    {
        $validated = $request->validated();
        $assigneeIds = array_map('intval', $validated['assignee_ids']);

        $active = $this->employees->findActiveByIds($assigneeIds);
        if (count($active) !== count($assigneeIds)) {
            throw ValidationException::withMessages([
                'assignee_ids' => ['Penugasan hanya boleh untuk karyawan aktif yang terdaftar.'],
            ]);
        }

        $user = $request->user();
        $actorId = (int) $user->getAuthIdentifier();

        $task = DB::transaction(function () use ($validated, $assigneeIds, $actorId, $request): Task {
            $task = Task::create([
                'created_by' => $actorId,
                'division_id' => $validated['division_id'] ?? null,
                'title' => $validated['title'],
                'description' => $validated['description'] ?? null,
                'priority' => $validated['priority'],
                'status' => Task::STATUS_ASSIGNED,
                'requires_photo_proof' => (bool) ($validated['requires_photo_proof'] ?? false),
                'checklist_template' => $validated['checklist_template'] ?? [],
                'due_at' => $validated['due_at'] ?? null,
            ]);

            foreach ($assigneeIds as $employeeId) {
                $task->assignments()->create([
                    'employee_id' => $employeeId,
                    'status' => TaskAssignment::STATUS_ASSIGNED,
                    'progress_percent' => 0,
                    'assigned_at' => now(),
                ]);

                try {
                    $emp = DB::table('employees')->where('id', $employeeId)->first();
                    if ($emp && $emp->user_id) {
                        $dueStr = $task->due_at ? \Carbon\Carbon::parse($task->due_at)->setTimezone('Asia/Jakarta')->format('d M Y, H:i') : 'Tidak ditentukan';
                        app(\App\Modules\Notifications\Contracts\Notifier::class)->notify(
                            (int) $emp->user_id,
                            \App\Modules\Notifications\Contracts\Notifier::TUGAS,
                            "Tugas baru: {$task->title}",
                            "Tenggat: {$dueStr}",
                            ['task_id' => $task->id]
                        );
                    }
                } catch (\Throwable $e) {}
            }

            $this->auditLogger->log(
                'task',
                (string) $task->id,
                'task.created',
                null,
                [
                    'title' => $task->title,
                    'status' => $task->status,
                    'assignee_ids' => $assigneeIds,
                    'requires_photo_proof' => $task->requires_photo_proof,
                    'due_at' => $task->due_at?->toIso8601String(),
                ],
                null,
                $actorId,
                $request->ip(),
                $request->userAgent(),
            );

            return $task;
        });

        return ApiResponse::success(
            ['task' => $this->presenter->detail($task->fresh())],
            'Tugas berhasil dibuat.',
            201,
        );
    }

    public function cancel(Request $request, int $id): ApiResponse
    {
        $user = $request->user();
        $actorId = (int) $user->getAuthIdentifier();

        $task = DB::transaction(function () use ($request, $id, $user, $actorId): Task {
            $task = Task::query()->lockForUpdate()->find($id);

            if ($task === null) {
                throw new TaskNotFound;
            }

            if (! $this->access->canCancel($actorId, (string) $user->role, $task)) {
                throw new TaskForbidden('Anda tidak berwenang membatalkan tugas ini.');
            }

            if (! in_array($task->status, [Task::STATUS_DRAFT, Task::STATUS_ASSIGNED], true)) {
                throw new TaskStateConflict('Tugas yang sudah selesai atau dibatalkan tidak dapat dibatalkan.');
            }

            $before = ['status' => $task->status];

            $task->update([
                'status' => Task::STATUS_CANCELLED,
                'cancelled_at' => now(),
            ]);

            TaskAssignment::query()
                ->where('task_id', $task->id)
                ->whereNotIn('status', [
                    TaskAssignment::STATUS_COMPLETED,
                    TaskAssignment::STATUS_CANCELLED,
                ])
                ->update(['status' => TaskAssignment::STATUS_CANCELLED]);

            $this->auditLogger->log(
                'task',
                (string) $task->id,
                'task.cancelled',
                $before,
                ['status' => $task->status, 'cancelled_at' => $task->cancelled_at?->toIso8601String()],
                null,
                $actorId,
                $request->ip(),
                $request->userAgent(),
            );

            return $task;
        });

        return ApiResponse::success(
            ['task' => $this->presenter->detail($task->fresh())],
            'Tugas dibatalkan.',
        );
    }

    public function remind(Request $request, int $id): ApiResponse
    {
        $task = Task::query()->with('assignments')->find($id);
        if ($task === null) {
            throw new TaskNotFound;
        }

        $notifier = app(\App\Modules\Notifications\Contracts\Notifier::class);
        $notified = 0;

        foreach ($task->assignments as $assignment) {
            if (in_array($assignment->status, [TaskAssignment::STATUS_COMPLETED, TaskAssignment::STATUS_CANCELLED], true)) {
                continue;
            }
            $emp = DB::table('employees')->where('id', $assignment->employee_id)->first();
            if ($emp && $emp->user_id) {
                $notifier->notify(
                    (int) $emp->user_id,
                    \App\Modules\Notifications\Contracts\Notifier::TUGAS,
                    "Pengingat tugas: {$task->title}",
                    'HR mengingatkan Anda untuk segera menyelesaikan dan mengirimkan laporan tugas ini.',
                    ['task_id' => $task->id],
                );
                $notified++;
            }
        }

        return ApiResponse::success([
            'task_id' => $task->id,
            'notified_count' => $notified,
        ], $notified > 0
            ? "Pengingat tugas dikirim ke {$notified} pelaksana."
            : 'Tidak ada pelaksana aktif untuk diingatkan.');
    }
}
