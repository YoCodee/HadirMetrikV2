<?php

namespace App\Modules\Requests\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class InsufficientLeaveQuota extends ApiException
{
    public function __construct(string $message = 'Sisa kuota cuti tahunan tidak mencukupi.')
    {
        parent::__construct($message, 422, ['code' => ['INSUFFICIENT_LEAVE_QUOTA']]);
    }
}
