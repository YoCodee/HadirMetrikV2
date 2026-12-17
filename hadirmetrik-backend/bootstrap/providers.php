<?php

use App\Modules\Attendance\AttendanceServiceProvider;
use App\Modules\Audit\AuditServiceProvider;
use App\Modules\Employees\EmployeesServiceProvider;
use App\Modules\Identity\IdentityServiceProvider;
use App\Modules\Notifications\NotificationsServiceProvider;
use App\Modules\Payroll\PayrollServiceProvider;
use App\Modules\Requests\RequestsServiceProvider;
use App\Modules\Tasks\TasksServiceProvider;
use App\Providers\AppServiceProvider;
use App\Shared\Providers\SharedServiceProvider;

return [
    AppServiceProvider::class,
    SharedServiceProvider::class,
    NotificationsServiceProvider::class,
    EmployeesServiceProvider::class,
    AuditServiceProvider::class,
    IdentityServiceProvider::class,
    AttendanceServiceProvider::class,
    TasksServiceProvider::class,
    RequestsServiceProvider::class,
    PayrollServiceProvider::class,
];
