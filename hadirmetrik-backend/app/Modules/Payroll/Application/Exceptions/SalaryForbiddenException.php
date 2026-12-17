<?php

namespace App\Modules\Payroll\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class SalaryForbiddenException extends ApiException
{
    public function __construct(string $message = 'Anda tidak memiliki hak akses ke informasi gaji ini.')
    {
        parent::__construct($message, 403);
    }
}
