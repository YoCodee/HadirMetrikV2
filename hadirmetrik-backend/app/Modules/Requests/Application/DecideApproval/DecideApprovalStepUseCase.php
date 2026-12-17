<?php

namespace App\Modules\Requests\Application\DecideApproval;

use App\Modules\Requests\Application\Exceptions\RejectionNoteRequired;
use App\Modules\Requests\Application\Exceptions\RequestForbidden;
use App\Modules\Requests\Application\Exceptions\RequestNotFound;
use App\Modules\Requests\Application\Exceptions\RequestStateConflict;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class DecideApprovalStepUseCase
{
    /**
     * @param array{
     *     request_id: int,
     *     step_order: int,
     *     decision: string,
     *     note?: ?string,
     *     user_id: int,
     *     user_role: string
     * } $data
     */
    public function execute(array $data): AdministrativeRequest
    {
        $requestId = $data['request_id'];
        $stepOrder = $data['step_order'];
        $decision = $data['decision'];
        $note = $data['note'] ?? null;
        $userId = $data['user_id'];
        $userRole = $data['user_role'];

        if (! in_array($decision, ['approved', 'rejected', 'needs_revision'], true)) {
            throw new \InvalidArgumentException('Invalid approval decision.');
        }

        if ($decision === 'rejected') {
            if ($note === null || mb_strlen(trim($note)) < 20) {
                throw new RejectionNoteRequired();
            }
        }

        /** @var AdministrativeRequest|null $request */
        $request = AdministrativeRequest::query()
            ->with(['approvals' => fn ($q) => $q->orderBy('round')->orderBy('step_order')])
            ->find($requestId);

        if ($request === null) {
            throw new RequestNotFound();
        }

        if (in_array($request->status, [AdministrativeRequest::STATUS_APPROVED, AdministrativeRequest::STATUS_REJECTED, AdministrativeRequest::STATUS_CANCELLED], true)) {
            throw new RequestStateConflict('Pengajuan sudah dalam status final: '.$request->status);
        }

        // Find current round
        $maxRound = (int) $request->approvals->max('round');
        $currentRoundApprovals = $request->approvals->where('round', $maxRound);

        /** @var RequestApproval|null $targetApproval */
        $targetApproval = $currentRoundApprovals->firstWhere('step_order', $stepOrder);
        if ($targetApproval === null) {
            throw new RequestNotFound('Tahap persetujuan tidak ditemukan.');
        }

        if ($targetApproval->status !== RequestApproval::STATUS_PENDING) {
            throw new RequestStateConflict('Tahap ini sudah diproses dengan status: '.$targetApproval->status);
        }

        // Check step ordering: step 2 cannot be decided before step 1 is approved or skipped
        if ($stepOrder === 2) {
            $step1 = $currentRoundApprovals->firstWhere('step_order', 1);
            if ($step1 !== null && ! in_array($step1->status, [RequestApproval::STATUS_APPROVED, RequestApproval::STATUS_SKIPPED], true)) {
                throw new RequestStateConflict('Tahap 1 belum disetujui.');
            }
        }

        // Authorization check:
        // Step 1: supervisor (approver_user_id === userId) OR userRole in ['hr', 'admin']
        // Step 2: HR / Admin
        $isHrOrAdmin = in_array(strtolower($userRole), ['hr', 'admin', 'superuser'], true);
        if ($stepOrder === 1) {
            if ($targetApproval->approver_user_id !== $userId && ! $isHrOrAdmin) {
                throw new RequestForbidden('Hanya atasan langsung atau HR yang dapat menyetujui tahap ini.');
            }
        } elseif ($stepOrder === 2) {
            if (! $isHrOrAdmin) {
                throw new RequestForbidden('Hanya HR atau Admin yang dapat menyetujui tahap ini.');
            }
        }

        return DB::transaction(function () use ($request, $targetApproval, $decision, $note, $userId, $stepOrder) {
            $now = CarbonImmutable::now();

            $targetApproval->update([
                'status' => $decision,
                'note' => $note,
                'approver_user_id' => $targetApproval->approver_user_id ?? $userId,
                'decided_at' => $now,
            ]);

            if ($decision === 'rejected') {
                $request->update([
                    'status' => AdministrativeRequest::STATUS_REJECTED,
                    'decided_at' => $now,
                ]);
            } elseif ($decision === 'needs_revision') {
                $request->update([
                    'status' => AdministrativeRequest::STATUS_NEEDS_REVISION,
                ]);
            } elseif ($decision === 'approved') {
                if ($stepOrder === 1) {
                    $request->update([
                        'status' => AdministrativeRequest::STATUS_UNDER_REVIEW,
                    ]);
                } elseif ($stepOrder === 2) {
                    $request->update([
                        'status' => AdministrativeRequest::STATUS_APPROVED,
                        'decided_at' => $now,
                    ]);
                }
            }

            return $request->fresh(['approvals', 'attachments']);
        });
    }
}
