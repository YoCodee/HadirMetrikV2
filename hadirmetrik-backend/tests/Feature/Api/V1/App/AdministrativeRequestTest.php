<?php

namespace Tests\Feature\Api\V1\App;

use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class AdministrativeRequestTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    public function test_employee_can_fetch_leave_summary(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $response = $this->actingAs($user, 'sanctum')->getJson('/api/v1/requests/summary');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.annual_quota', 12)
            ->assertJsonPath('data.annual_used', 0)
            ->assertJsonPath('data.annual_pending', 0)
            ->assertJsonPath('data.annual_remaining', 12)
            ->assertJsonPath('data.sick_days_used', 0)
            ->assertJsonPath('data.overtime_hours_this_month', 0);
    }

    public function test_employee_can_create_cuti_request_with_supervisor_approval(): void
    {
        $managerUser = $this->makeEmployeeUser();
        $manager = $this->makeEmployeeRecord(['user_id' => $managerUser->id]);

        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $user->id,
            'manager_id' => $manager->id,
        ]);

        $payload = [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-01',
            'end_date' => '2026-12-02',
            'day_portion' => 'full',
            'day_count' => 2,
            'reason' => 'Keperluan keluarga penting dan mendesak',
        ];

        $response = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', $payload);

        $response->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.request.status', 'submitted')
            ->assertJsonPath('data.request.day_count', 2)
            ->assertJsonCount(2, 'data.request.approvals');

        $this->assertDatabaseHas('administrative_requests', [
            'employee_id' => $employee->id,
            'request_type' => 'cuti',
            'status' => 'submitted',
        ]);

        $this->assertDatabaseHas('request_approvals', [
            'step_order' => 1,
            'approver_role' => 'supervisor',
            'approver_user_id' => $managerUser->id,
            'status' => 'pending',
        ]);
    }

    public function test_employee_without_supervisor_has_step_1_skipped(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $user->id,
            'manager_id' => null,
        ]);

        $payload = [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-01',
            'end_date' => '2026-12-01',
            'day_count' => 1,
            'reason' => 'Acara keluarga mendesak dan penting',
        ];

        $response = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', $payload);

        $response->assertCreated()
            ->assertJsonPath('data.request.status', 'under_review')
            ->assertJsonPath('data.request.approvals.0.status', 'skipped')
            ->assertJsonPath('data.request.approvals.1.status', 'pending');
    }

    public function test_employee_cannot_exceed_leave_quota(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $payload = [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-01',
            'end_date' => '2026-12-15',
            'day_count' => 13,
            'reason' => 'Liburan akhir tahun bersama keluarga besar',
        ];

        $response = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', $payload);

        $response->assertStatus(422)
            ->assertJsonPath('errors.code.0', 'INSUFFICIENT_LEAVE_QUOTA');
    }

    public function test_sick_leave_over_1_day_requires_doctor_note(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $payload = [
            'request_type' => 'izin',
            'category' => 'sakit',
            'start_date' => '2026-12-01',
            'end_date' => '2026-12-03',
            'day_count' => 3,
            'reason' => 'Demam tinggi dan disarankan istirahat dokter',
        ];

        $response = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', $payload);

        $response->assertStatus(422)
            ->assertJsonPath('errors.code.0', 'EVIDENCE_REQUIRED');

        // With doctor note flag set
        $payload['has_doctor_note'] = true;
        $okResponse = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', $payload);
        $okResponse->assertCreated();
    }

    public function test_two_step_approval_workflow_flow(): void
    {
        $supervisorUser = $this->makeEmployeeUser();
        $supervisor = $this->makeEmployeeRecord(['user_id' => $supervisorUser->id]);

        $hrUser = $this->makeHrUser();

        $employeeUser = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $employeeUser->id,
            'manager_id' => $supervisor->id,
        ]);

        $createResponse = $this->actingAs($employeeUser, 'sanctum')->postJson('/api/v1/requests', [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-05',
            'end_date' => '2026-12-05',
            'day_count' => 1,
            'reason' => 'Izin keperluan keluarga mendesak sekali',
        ]);

        $requestId = $createResponse->json('data.request.id');

        // Supervisor sees pending approval
        $approvalsList = $this->actingAs($supervisorUser, 'sanctum')->getJson('/api/v1/approvals');
        $approvalsList->assertOk()
            ->assertJsonPath('data.approvals.0.request.id', $requestId);

        // Step 2 cannot be decided before step 1
        $earlyHrDecision = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/requests/{$requestId}/approvals/2", [
            'decision' => 'approved',
        ]);
        $earlyHrDecision->assertStatus(409);

        // Supervisor approves Step 1
        $supervisorDecision = $this->actingAs($supervisorUser, 'sanctum')->postJson("/api/v1/requests/{$requestId}/approvals/1", [
            'decision' => 'approved',
        ]);
        $supervisorDecision->assertOk()
            ->assertJsonPath('data.request.status', 'under_review')
            ->assertJsonPath('data.request.approvals.0.status', 'approved');

        // HR approves Step 2
        $hrDecision = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/requests/{$requestId}/approvals/2", [
            'decision' => 'approved',
        ]);
        $hrDecision->assertOk()
            ->assertJsonPath('data.request.status', 'approved')
            ->assertJsonPath('data.request.approvals.1.status', 'approved');
    }

    public function test_rejection_requires_minimum_20_character_note(): void
    {
        $supervisorUser = $this->makeEmployeeUser();
        $supervisor = $this->makeEmployeeRecord(['user_id' => $supervisorUser->id]);

        $employeeUser = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $employeeUser->id,
            'manager_id' => $supervisor->id,
        ]);

        $createResponse = $this->actingAs($employeeUser, 'sanctum')->postJson('/api/v1/requests', [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-05',
            'end_date' => '2026-12-05',
            'day_count' => 1,
            'reason' => 'Izin keperluan keluarga mendesak sekali',
        ]);
        $requestId = $createResponse->json('data.request.id');

        // Short rejection note fails
        $shortResponse = $this->actingAs($supervisorUser, 'sanctum')->postJson("/api/v1/requests/{$requestId}/approvals/1", [
            'decision' => 'rejected',
            'note' => 'Terlalu singkat',
        ]);
        $shortResponse->assertStatus(422)
            ->assertJsonPath('errors.code.0', 'REJECTION_NOTE_REQUIRED');

        // Valid rejection note
        $validResponse = $this->actingAs($supervisorUser, 'sanctum')->postJson("/api/v1/requests/{$requestId}/approvals/1", [
            'decision' => 'rejected',
            'note' => 'Mohon maaf tanggal tersebut ada audit penting departemen.',
        ]);
        $validResponse->assertOk()
            ->assertJsonPath('data.request.status', 'rejected');
    }

    public function test_employee_can_cancel_request(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $createResponse = $this->actingAs($user, 'sanctum')->postJson('/api/v1/requests', [
            'request_type' => 'cuti',
            'category' => 'tahunan',
            'start_date' => '2026-12-10',
            'end_date' => '2026-12-10',
            'day_count' => 1,
            'reason' => 'Keperluan mendesak keluarga di kampung',
        ]);
        $requestId = $createResponse->json('data.request.id');

        $cancelResponse = $this->actingAs($user, 'sanctum')->postJson("/api/v1/requests/{$requestId}/cancel");

        $cancelResponse->assertOk()
            ->assertJsonPath('data.request.status', 'cancelled');
    }
}
