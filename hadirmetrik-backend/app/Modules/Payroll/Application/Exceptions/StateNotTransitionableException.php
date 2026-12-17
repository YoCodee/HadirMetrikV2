<?php

namespace App\Modules\Payroll\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class StateNotTransitionableException extends ApiException
{
    public function __construct(string $message = 'Status saat ini tidak mengizinkan operasi ini.')
    {
        parent::__construct($message, 409, ['code' => ['STATE_NOT_TRANSITIONABLE']]);
    }
}
