<?php

namespace App\Modules\Requests\Application\Exceptions;

use App\Shared\Exceptions\ApiException;

final class EvidenceRequired extends ApiException
{
    public function __construct(string $message = 'Pengajuan ini memerlukan lampiran bukti pendukung.')
    {
        parent::__construct($message, 422, ['code' => ['EVIDENCE_REQUIRED']]);
    }
}
