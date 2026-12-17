<?php

use App\Modules\Employees\Http\Controllers\HrEmployeeController;
use App\Modules\Employees\Http\Controllers\HrInvitationController;
use App\Modules\Tasks\Http\Controllers\HrTaskController;
use App\Modules\Tasks\Http\Controllers\HrTaskSubmissionController;
use Illuminate\Support\Facades\Route;

Route::middleware(['auth:sanctum', 'password.changed', 'hr.role'])->prefix('hr')->group(function (): void {
    Route::get('employees', [HrEmployeeController::class, 'index']);
    Route::get('employees/create-options', [HrEmployeeController::class, 'options']);
    Route::get('employees/{id}', [HrEmployeeController::class, 'show'])->whereNumber('id');
    Route::post('employees/{id}/invitations', [HrEmployeeController::class, 'resendInvitation'])->whereNumber('id');
    Route::post('employees/{id}/reset-password', [HrEmployeeController::class, 'resetPassword'])->whereNumber('id');
    Route::post('employees/{id}/notes', [HrEmployeeController::class, 'storeNote'])->whereNumber('id');
    Route::post('employees/{id}/reset-device', [HrEmployeeController::class, 'resetDevice'])->whereNumber('id');
    Route::post('employees/{id}/remind', [HrEmployeeController::class, 'remind'])->whereNumber('id');
    Route::post('employees/remind-team', [HrEmployeeController::class, 'remindTeam']);
    Route::post('employees', [HrEmployeeController::class, 'store']);
    Route::delete('employees/{id}', [HrEmployeeController::class, 'destroy'])->whereNumber('id');
    Route::delete('invitations/{id}', [HrInvitationController::class, 'destroy'])->whereNumber('id');

    Route::get('tasks', [HrTaskController::class, 'index']);
    Route::get('tasks/options', [HrTaskController::class, 'options']);
    Route::get('tasks/{id}', [HrTaskController::class, 'show'])->whereNumber('id');
    Route::post('tasks', [HrTaskController::class, 'store']);
    Route::post('tasks/{id}/cancel', [HrTaskController::class, 'cancel'])->whereNumber('id');
    Route::post('tasks/{id}/remind', [HrTaskController::class, 'remind'])->whereNumber('id');
    Route::post('task-submissions/{id}/review', [HrTaskSubmissionController::class, 'review'])->whereNumber('id');

    // Phase 7 — Payroll & Salary (M7)
    Route::get('payroll-periods', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'index']);
    Route::post('payroll-periods', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'store']);
    Route::get('payroll-periods/{id}', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'show'])->whereNumber('id');
    Route::post('payroll-periods/{id}/generate', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'generate'])->whereNumber('id');
    Route::post('payroll-periods/{id}/approve', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'approve'])->whereNumber('id');
    Route::post('payroll-periods/{id}/publish', [\App\Modules\Payroll\Http\Controllers\HrPayrollPeriodController::class, 'publish'])->whereNumber('id');
    Route::get('payroll-periods/{periodId}/statements', [\App\Modules\Payroll\Http\Controllers\HrSalaryStatementController::class, 'index'])->whereNumber('periodId');
    Route::get('salary-statements/{id}', [\App\Modules\Payroll\Http\Controllers\HrSalaryStatementController::class, 'show'])->whereNumber('id');
    Route::post('salary-statements/{id}/review', [\App\Modules\Payroll\Http\Controllers\HrSalaryStatementController::class, 'review'])->whereNumber('id');
    Route::post('salary-statements/{id}/adjustments', [\App\Modules\Payroll\Http\Controllers\HrSalaryStatementController::class, 'addAdjustment'])->whereNumber('id');

    // Phase 8 — Dashboard & Monitoring HR (M8)
    Route::get('dashboard/summary', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'summary']);
    Route::get('dashboard/trends', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'trends']);
    Route::get('dashboard/division-breakdown', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'divisionBreakdown']);
    Route::get('dashboard/division-heatmap', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'divisionHeatmap']);
    Route::get('dashboard/work-hours', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'workHours']);
    Route::get('dashboard/activity', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'activity']);
    Route::get('dashboard/filters', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'filters']);
    Route::get('dashboard/export-attendance', [\App\Modules\Attendance\Http\Controllers\HrDashboardController::class, 'exportAttendanceReport']);
    Route::get('monitoring/live-attendance', [\App\Modules\Attendance\Http\Controllers\HrMonitoringController::class, 'liveAttendance']);
    Route::get('monitoring/incidents', [\App\Modules\Attendance\Http\Controllers\HrMonitoringController::class, 'incidents']);
    Route::post('monitoring/incidents/{id}/resolve', [\App\Modules\Attendance\Http\Controllers\HrMonitoringController::class, 'resolveIncident'])->whereNumber('id');

    // Pertanyaan Gaji & Pengaturan Perusahaan
    Route::get('salary-questions', [\App\Modules\Payroll\Http\Controllers\SalaryQuestionController::class, 'indexHr']);
    Route::post('salary-questions/{id}/reply', [\App\Modules\Payroll\Http\Controllers\SalaryQuestionController::class, 'reply'])->whereNumber('id');
    Route::get('settings', [\App\Modules\Attendance\Http\Controllers\HrSettingsController::class, 'index']);
    Route::put('settings', [\App\Modules\Attendance\Http\Controllers\HrSettingsController::class, 'update']);
    Route::post('settings/holidays', [\App\Modules\Attendance\Http\Controllers\HrSettingsController::class, 'storeHoliday']);
    Route::delete('settings/holidays/{id}', [\App\Modules\Attendance\Http\Controllers\HrSettingsController::class, 'destroyHoliday'])->whereNumber('id');
});
