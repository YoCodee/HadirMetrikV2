<?php

namespace App\Modules\Requests\Application\Support;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;

final class RequestAccess
{
    public function __construct(
        private readonly EmployeeDirectory $employees,
    ) {}

    public function employeeIdFor(int $userId): ?int
    {
        return $this->employees->findByUserId($userId)?->id;
    }

    public function isHr(string $role): bool
    {
        return in_array(strtolower($role), ['hr', 'admin', 'superuser'], true);
    }

    public function canView(int $userId, string $role, AdministrativeRequest $request): bool
    {
        if ($this->isHr($role)) {
            return true;
        }

        $employeeId = $this->employeeIdFor($userId);
        if ($employeeId === null) {
            return false;
        }

        if ($request->employee_id === $employeeId) {
            return true;
        }

        // Supervisor can view requests of their direct reports
        $requester = $this->employees->findById($request->employee_id);
        if ($requester?->managerId === $employeeId) {
            return true;
        }

        return false;
    }
}
