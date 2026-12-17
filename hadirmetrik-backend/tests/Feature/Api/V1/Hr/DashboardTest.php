<?php

namespace Tests\Feature\Api\V1\Hr;

use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class DashboardTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    public function test_non_hr_user_cannot_access_dashboard_summary(): void
    {
        $employeeUser = $this->makeEmployeeUser();

        $response = $this->actingAs($employeeUser, 'sanctum')->getJson('/api/v1/hr/dashboard/summary');

        $response->assertForbidden();
    }

    public function test_hr_can_get_dashboard_summary(): void
    {
        $hrUser = $this->makeHrUser();
        $empUser = $this->makeEmployeeUser();
        $division = $this->makeDivision(['name' => 'Operasional']);
        $employee = $this->makeEmployeeRecord([
            'user_id' => $empUser->id,
            'division_id' => $division->id,
        ]);

        $today = Carbon::today()->toDateString();

        // Create a clock record for today
        ClockRecord::create([
            'user_id' => $empUser->id,
            'date' => $today,
            'clock_in' => Carbon::now()->subHours(2),
            'clock_out' => null,
            'status' => 'present',
        ]);

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/summary');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.date', $today)
            ->assertJsonPath('data.attendance.present', 1)
            ->assertJsonPath('data.attendance.not_checked_out', 1)
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    'date',
                    'total_employees',
                    'attendance' => [
                        'present',
                        'present_percentage',
                        'late',
                        'late_percentage',
                        'absent',
                        'absent_percentage',
                        'on_leave',
                        'on_leave_percentage',
                        'not_checked_out',
                    ],
                    'tasks' => [
                        'active',
                        'due_today',
                        'pending_review',
                    ],
                    'approvals' => [
                        'pending_total',
                        'pending_leave',
                        'pending_overtime',
                        'pending_permit',
                    ],
                    'security' => [
                        'incidents_today',
                        'mock_location_count',
                        'fake_gps_count',
                    ],
                ],
            ]);
    }

    public function test_hr_can_get_dashboard_trends(): void
    {
        $hrUser = $this->makeHrUser();
        $empUser = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $empUser->id]);

        ClockRecord::create([
            'user_id' => $empUser->id,
            'date' => Carbon::today()->toDateString(),
            'clock_in' => Carbon::now(),
            'status' => 'present',
        ]);

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/trends?days=7');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonCount(7, 'data')
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    '*' => [
                        'date',
                        'day_label',
                        'day_name',
                        'present_count',
                        'late_count',
                        'attendance_rate',
                    ],
                ],
            ]);
    }

    public function test_hr_can_get_division_breakdown(): void
    {
        $hrUser = $this->makeHrUser();
        $div1 = $this->makeDivision(['name' => 'Divisi Penjualan']);
        $div2 = $this->makeDivision(['name' => 'Divisi IT']);

        $emp1 = $this->makeEmployeeRecord(['division_id' => $div1->id]);
        $emp2 = $this->makeEmployeeRecord(['division_id' => $div2->id]);

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/division-breakdown');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    '*' => [
                        'division_id',
                        'name',
                        'total_employees',
                        'present_count',
                        'attendance_rate',
                    ],
                ],
            ]);
    }

    public function test_hr_can_get_live_attendance_list(): void
    {
        $hrUser = $this->makeHrUser();
        $empUser = $this->makeEmployeeUser();
        $division = $this->makeDivision(['name' => 'Logistik']);
        $employee = $this->makeEmployeeRecord([
            'user_id' => $empUser->id,
            'full_name' => 'Budi Santoso',
            'division_id' => $division->id,
        ]);

        ClockRecord::create([
            'user_id' => $empUser->id,
            'date' => Carbon::today()->toDateString(),
            'clock_in' => Carbon::now()->setTime(8, 5),
            'status' => 'present',
        ]);

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/monitoring/live-attendance');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    '*' => [
                        'employee_id',
                        'user_id',
                        'name',
                        'initials',
                        'employee_number',
                        'division',
                        'time',
                        'place',
                        'state',
                        'status_label',
                    ],
                ],
            ]);
    }

    public function test_hr_can_list_and_resolve_security_incidents(): void
    {
        $hrUser = $this->makeHrUser();
        $empUser = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $empUser->id,
            'full_name' => 'Fajar Nugroho',
        ]);

        $incidentId = DB::table('security_events')->insertGetId([
            'event' => 'fake_gps_detected',
            'actor_user_id' => $empUser->id,
            'context' => json_encode([
                'place' => 'Gudang Kalasan',
                'reason' => 'Aplikasi Fake GPS terdeteksi saat clock-in',
                'risk' => 0.93,
                'device' => 'Xiaomi Redmi Note 12',
                'os' => 'Android 13',
                'status' => 'pending_review',
            ]),
            'created_at' => Carbon::now(),
            'updated_at' => Carbon::now(),
        ]);

        // 1. List incidents
        $listResponse = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/monitoring/incidents');

        $listResponse->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.who.name', 'Fajar Nugroho')
            ->assertJsonPath('data.0.status', 'pending_review');

        // 2. Resolve incident
        $resolveResponse = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/hr/monitoring/incidents/{$incidentId}/resolve", [
            'action' => 'reject',
            'note' => 'Presensi dibatalkan karena terbukti menggunakan mock location.',
        ]);

        $resolveResponse->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.status', 'resolved_rejected');
    }

    public function test_hr_can_export_attendance_report(): void
    {
        $hrUser = $this->makeHrUser();
        $empUser = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord([
            'user_id' => $empUser->id,
            'full_name' => 'Maya Anggraini',
        ]);

        ClockRecord::create([
            'user_id' => $empUser->id,
            'date' => Carbon::today()->toDateString(),
            'clock_in' => Carbon::now(),
            'status' => 'present',
        ]);

        $response = $this->actingAs($hrUser, 'sanctum')->get('/api/v1/hr/dashboard/export-attendance');

        $response->assertOk();
        $this->assertStringContainsString('text/csv', (string) $response->headers->get('content-type'));
    }

    public function test_hr_can_get_division_heatmap(): void
    {
        $hrUser = $this->makeHrUser();
        $div = $this->makeDivision(['name' => 'Operasional']);
        $emp = $this->makeEmployeeUser();
        $this->makeEmployeeRecord([
            'user_id' => $emp->id,
            'division_id' => $div->id,
        ]);

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/division-heatmap');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'data' => [
                    'days',
                    'divisions' => [
                        '*' => [
                            'division_id',
                            'name',
                            'rates',
                            'avg_rate',
                        ],
                    ],
                ],
            ]);
    }

    public function test_hr_can_get_work_hours_distribution(): void
    {
        $hrUser = $this->makeHrUser();

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/work-hours');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'data' => [
                    'summary' => [
                        'avg_hours',
                        'distribution_bars',
                        'light_count',
                        'normal_count',
                        'heavy_count',
                        'stack_percentages',
                    ],
                    'per_division',
                    'peaks',
                    'late_night_count',
                    'excessive_overtime',
                    'undertime',
                    'burnout_risks',
                ],
            ]);
    }

    public function test_hr_can_get_recent_activity(): void
    {
        $hrUser = $this->makeHrUser();

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/activity');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'data',
            ]);
    }

    public function test_hr_can_get_dashboard_filters(): void
    {
        $hrUser = $this->makeHrUser();

        $response = $this->actingAs($hrUser, 'sanctum')->getJson('/api/v1/hr/dashboard/filters');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'success',
                'data' => [
                    'divisions',
                    'locations',
                ],
            ]);
    }
}
