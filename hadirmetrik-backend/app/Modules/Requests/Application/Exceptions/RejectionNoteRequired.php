<?php

namespace App\Modules\Requests\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class RejectionNoteRequired extends ApiException
{
    public function __construct(string $message = 'Alasan penolakan wajib diisi minimal 20 karakter.')
    {
        parent::__construct($message, 422, ['code' => ['REJECTION_NOTE_REQUIRED']]);
    }
}
