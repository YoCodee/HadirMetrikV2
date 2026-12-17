<?php

// App routes — placeholder for Phase 3+
use Illuminate\Support\Facades\Route;

Route::middleware(['auth:sanctum', 'password.changed'])->group(function (): void {
    Route::get('/me/profile', [\App\Modules\Employees\Http\Controllers\EmployeeProfileController::class, 'show']);
    Route::patch('/me/profile', [\App\Modules\Employees\Http\Controllers\EmployeeProfileController::class, 'update']);
    Route::get('/me/colleagues', [\App\Modules\Employees\Http\Controllers\EmployeeProfileController::class, 'colleagues']);

    // Notifications
    Route::get('/notifications', [\App\Modules\Notifications\Http\Controllers\NotificationController::class, 'index']);
    Route::post('/notifications/read-all', [\App\Modules\Notifications\Http\Controllers\NotificationController::class, 'markAllRead']);
    Route::patch('/notifications/{id}/read', [\App\Modules\Notifications\Http\Controllers\NotificationController::class, 'markRead'])->whereNumber('id');

    // Phase 3 — Presensi Inti
    Route::get('/clock', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'index']);
    Route::get('/clock/today', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'today']);
    Route::post('/clock-in', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'in']);
    Route::post('/clock-out', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'out']);
    Route::get('/attendance/summary', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'summary']);
    Route::get('/attendance/stats', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'stats']);
    Route::get('/schedule', [\App\Modules\Attendance\Http\Controllers\ScheduleController::class, 'index']);
    Route::get('/history', [\App\Modules\Attendance\Http\Controllers\ClockController::class, 'index']);
    Route::patch('/history/{id}/correction', [\App\Modules\Attendance\Http\Controllers\HistoryController::class, 'correct']);

    // Phase 4 — Verifikasi Wajah & Offline Sync
    Route::post('/face/enroll', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'store']);
    Route::get('/face/enrollments/{id}', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'status']);
    Route::get('/face/templates', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'index']);
    Route::get('/face/templates/{id}/photos/{angle}', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'photo'])->whereNumber('id');
    Route::post('/face/templates/{id}/revoke', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'revoke']);
    Route::delete('/face/templates/{id}', [\App\Modules\Attendance\Http\Controllers\FaceEnrollmentController::class, 'destroy']);

    Route::post('/sync/attendance', [\App\Modules\Attendance\Http\Controllers\AttendanceSyncController::class, 'store']);
    Route::get('/sync/attendance/{id}', [\App\Modules\Attendance\Http\Controllers\AttendanceSyncController::class, 'show']);

    // Phase 5 — Manajemen Tugas
    Route::get('/tasks', [\App\Modules\Tasks\Http\Controllers\TaskController::class, 'index']);
    Route::get('/tasks/{id}', [\App\Modules\Tasks\Http\Controllers\TaskController::class, 'show'])->whereNumber('id');
    Route::post('/tasks/{id}/start', [\App\Modules\Tasks\Http\Controllers\TaskController::class, 'start'])->whereNumber('id');
    Route::patch('/tasks/{id}/progress', [\App\Modules\Tasks\Http\Controllers\TaskController::class, 'progress'])->whereNumber('id');
    Route::post('/tasks/{id}/submissions', [\App\Modules\Tasks\Http\Controllers\TaskController::class, 'submit'])->whereNumber('id');
    Route::post('/tasks/{id}/comments', [\App\Modules\Tasks\Http\Controllers\TaskCommentController::class, 'store'])->whereNumber('id');
    Route::post('/tasks/{id}/attachments', [\App\Modules\Tasks\Http\Controllers\TaskAttachmentController::class, 'store'])->whereNumber('id');
    Route::get('/tasks/{id}/attachments/{attachmentId}', [\App\Modules\Tasks\Http\Controllers\TaskAttachmentController::class, 'download'])
        ->whereNumber('id')
        ->whereNumber('attachmentId');

    // Phase 6 — Cuti, Izin, Sakit, Dinas Luar, Lembur (K8 & H4)
    Route::get('/requests/summary', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'summary']);
    Route::get('/requests', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'index']);
    Route::post('/requests', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'store']);
    Route::get('/requests/{id}', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'show'])->whereNumber('id');
    Route::post('/requests/{id}/cancel', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'cancel'])->whereNumber('id');
    Route::post('/requests/{id}/resubmit', [\App\Modules\Requests\Http\Controllers\AdministrativeRequestController::class, 'resubmit'])->whereNumber('id');
    Route::post('/requests/{id}/attachments', [\App\Modules\Requests\Http\Controllers\RequestAttachmentController::class, 'store'])->whereNumber('id');
    Route::get('/requests/attachments/{attachment}', [\App\Modules\Requests\Http\Controllers\RequestAttachmentController::class, 'download'])
        ->name('api.v1.requests.attachments.download')
        ->whereNumber('attachment');

    // Approvals (for supervisor & HR)
    Route::get('/approvals', [\App\Modules\Requests\Http\Controllers\ApprovalController::class, 'index']);
    Route::post('/requests/{id}/approvals/{step}', [\App\Modules\Requests\Http\Controllers\ApprovalController::class, 'decide'])
        ->whereNumber('id')
        ->whereNumber('step');

    // Phase 7 — Transparansi Gaji (M7 / ADR 0012)
    Route::get('/salary-statements', [\App\Modules\Payroll\Http\Controllers\SalaryStatementController::class, 'index']);
    Route::get('/salary-statements/{id}', [\App\Modules\Payroll\Http\Controllers\SalaryStatementController::class, 'show'])->whereNumber('id');
    Route::get('/salary-statements/{id}/export', [\App\Modules\Payroll\Http\Controllers\SalaryStatementController::class, 'export'])->whereNumber('id');
    Route::get('/salary-questions', [\App\Modules\Payroll\Http\Controllers\SalaryQuestionController::class, 'indexMine']);
    Route::post('/salary-questions', [\App\Modules\Payroll\Http\Controllers\SalaryQuestionController::class, 'store']);
});
