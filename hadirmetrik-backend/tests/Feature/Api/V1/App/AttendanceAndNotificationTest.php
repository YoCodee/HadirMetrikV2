<?php

namespace Tests\Feature\Api\V1\App;

use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use App\Modules\Notifications\Contracts\Notifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class AttendanceAndNotificationTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    public function test_today_endpoint_returns_context_and_clock_status(): void
    {
        $user = $this->makeEmployeeUser();

        $res = $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/clock/today')
            ->assertOk()
            ->assertJsonPath('success', true);

        $res->assertJsonStructure([
            'data' => [
                'date',
                'server_time',
                'clock_in',
                'clock_out',
                'status',
                'shift',
                'work_location',
            ],
        ]);
    }

    public function test_attendance_summary_and_stats_endpoints(): void
    {
        $user = $this->makeEmployeeUser();

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/attendance/summary')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'data' => ['month', 'hadir', 'terlambat', 'absen', 'cuti', 'score'],
            ]);

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/attendance/stats?range=month')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonStructure([
                'data' => ['range', 'score', 'components', 'streak', 'badges', 'insights'],
            ]);
    }

    public function test_clock_in_with_location_records_distance_and_sends_notification(): void
    {
        $user = $this->makeEmployeeUser();

        $res = $this->actingAs($user, 'sanctum')
            ->postJson('/api/v1/clock-in', [
                'latitude' => -7.782871,
                'longitude' => 110.367083,
                'accuracy_m' => 12.5,
            ])
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertDatabaseHas('clock_records', [
            'user_id' => $user->id,
            'status' => 'pending_sync',
        ]);

        $this->assertDatabaseHas('app_notifications', [
            'user_id' => $user->id,
            'category' => Notifier::ABSENSI,
        ]);
    }

    public function test_notifications_list_and_mark_all_read(): void
    {
        $user = $this->makeEmployeeUser();
        $notifier = app(Notifier::class);
        $notifier->notify($user->id, Notifier::SISTEM, 'Selamat datang', 'Akun Anda telah aktif.');

        $list = $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/notifications')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.unread', 1);

        $this->assertSame(1, count($list->json('data.notifications')));

        $this->actingAs($user, 'sanctum')
            ->postJson('/api/v1/notifications/read-all')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/notifications')
            ->assertOk()
            ->assertJsonPath('data.unread', 0);
    }

    public function test_colleagues_endpoint_returns_active_employees(): void
    {
        $user = $this->makeEmployeeUser();

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/me/colleagues')
            ->assertOk()
            ->assertJsonPath('success', true);
    }
}
