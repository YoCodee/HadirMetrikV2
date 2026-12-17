<?php

namespace App\Modules\Requests\Application\CancelRequest;

use App\Modules\Requests\Application\Exceptions\RequestForbidden;
use App\Modules\Requests\Application\Exceptions\RequestNotFound;
use App\Modules\Requests\Application\Exceptions\RequestStateConflict;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use Carbon\CarbonImmutable;

final class CancelRequestUseCase
{
    public function execute(int $requestId, int $employeeId, bool $isHr = false): AdministrativeRequest
    {
        /** @var AdministrativeRequest|null $request */
        $request = AdministrativeRequest::query()->find($requestId);

        if ($request === null) {
            throw new RequestNotFound();
        }

        if (! $isHr && $request->employee_id !== $employeeId) {
            throw new RequestForbidden();
        }

        if (! in_array($request->status, [AdministrativeRequest::STATUS_SUBMITTED, AdministrativeRequest::STATUS_UNDER_REVIEW], true)) {
            throw new RequestStateConflict('Pengajuan dalam status '.$request->status.' tidak dapat dibatalkan.');
        }

        $request->update([
            'status' => AdministrativeRequest::STATUS_CANCELLED,
            'cancelled_at' => CarbonImmutable::now(),
        ]);

        return $request->fresh(['approvals', 'attachments']);
    }
}
