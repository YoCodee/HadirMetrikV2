<?php

namespace App\Modules\Requests\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class RequestForbidden extends ApiException
{
    public function __construct(string $message = 'Anda tidak memiliki akses ke pengajuan ini.')
    {
        parent::__construct($message, 403);
    }
}
