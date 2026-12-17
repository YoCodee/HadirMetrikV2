<?php

namespace App\Modules\Payroll\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class PeriodNotReadyException extends ApiException
{
    public function __construct(string $message = 'Masih ada slip gaji yang belum ditinjau.')
    {
        parent::__construct($message, 409, ['code' => ['PERIOD_NOT_READY']]);
    }
}
