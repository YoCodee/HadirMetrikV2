<?php

namespace App\Modules\Payroll\Application\Support;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;

final class PayrollAccess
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
        return in_array(strtolower($role), ['hr', 'admin', 'superuser', 'payroll'], true);
    }

    public function canViewStatement(int $userId, string $role, SalaryStatement $statement): bool
    {
        if ($this->isHr($role)) {
            return true;
        }

        $employeeId = $this->employeeIdFor($userId);
        if ($employeeId === null) {
            return false;
        }

        return (int) $statement->employee_id === $employeeId;
    }
}
