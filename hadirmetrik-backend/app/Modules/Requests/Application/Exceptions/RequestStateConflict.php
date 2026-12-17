<?php

namespace App\Modules\Requests\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class RequestStateConflict extends ApiException
{
    public function __construct(string $message = 'Status pengajuan saat ini tidak mengizinkan operasi ini.')
    {
        parent::__construct($message, 409, ['code' => ['REQUEST_STATE_CONFLICT']]);
    }
}
