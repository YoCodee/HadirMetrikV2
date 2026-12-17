<?php

namespace App\Modules\Payroll\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class PeriodNotFoundException extends ApiException
{
    public function __construct(string $message = 'Periode penggajian tidak ditemukan.')
    {
        parent::__construct($message, 404);
    }
}
