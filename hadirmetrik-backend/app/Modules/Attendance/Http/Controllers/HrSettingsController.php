<?php

namespace App\Modules\Attendance\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Audit\Contracts\AuditLogger;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

class HrSettingsController extends Controller
{
    private const DEFAULTS = [
        'company_name' => 'HadirMetrik',
        'late_tolerance_minutes' => '5',
        'early_clock_in_minutes' => '60',
        'auto_clock_out_hours' => '4',
        'gps_min_accuracy_m' => '30',
        'require_face_clock_in' => 'true',
        'face_verification_driver' => 'onnx_arcface',
        'face_verify_threshold' => '0.45',
        'face_external_api_url' => '',
        'require_liveness' => 'true',
        'block_mock_location' => 'true',
        'block_rooted_device' => 'true',
        'one_account_one_device' => 'true',
        'annual_leave_quota' => '12',
        'two_level_approval' => 'true',
        'overtime_needs_supervisor' => 'true',
        'prevent_leave_conflict' => 'true',
        'max_leave_per_division' => '2',
        'late_penalty_rp' => '25000',
        'absent_penalty_rp' => '150000',
        'early_out_penalty_rp' => '15000',
        'overtime_rate_rp' => '40000',
        'transport_allowance_rp' => '25000',
        'meal_allowance_rp' => '20000',
        'payday_of_month' => '25',
        'auto_deduct_late' => 'true',
    ];

    public function __construct(
        private readonly AuditLogger $audit,
    ) {}

    public function index(): ApiResponse
    {
        $stored = Schema::hasTable('organization_settings')
            ? DB::table('organization_settings')->pluck('value', 'key')->all()
            : [];

        $settings = array_merge(self::DEFAULTS, $stored);

        $shifts = Schema::hasTable('shifts')
            ? DB::table('shifts')->orderBy('id')->get()
            : collect();

        $locations = Schema::hasTable('work_locations')
            ? DB::table('work_locations')->orderBy('id')->get()
            : collect();

        $holidays = Schema::hasTable('holidays')
            ? DB::table('holidays')->orderBy('date')->get()
            : collect();

        return ApiResponse::success([
            'settings' => $settings,
            'shifts' => $shifts,
            'work_locations' => $locations,
            'holidays' => $holidays,
        ]);
    }

    public function update(Request $request): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();

        $validated = $request->validate([
            'group' => ['nullable', 'string', 'max:40'],
            'settings' => ['required', 'array'],
        ]);

        $group = $validated['group'] ?? 'general';
        $before = DB::table('organization_settings')->pluck('value', 'key')->all();

        foreach ($validated['settings'] as $key => $val) {
            if (! is_string($key) || strlen($key) > 80) {
                continue;
            }
            $strVal = is_bool($val) ? ($val ? 'true' : 'false') : (string) $val;
            DB::table('organization_settings')->updateOrInsert(
                ['key' => $key],
                [
                    'group' => $group,
                    'value' => $strVal,
                    'updated_by' => $userId,
                    'updated_at' => now(),
                    'created_at' => DB::raw('COALESCE(created_at, CURRENT_TIMESTAMP)'),
                ]
            );
        }

        $after = DB::table('organization_settings')->pluck('value', 'key')->all();

        try {
            $this->audit->log(
                entityType: 'organization_settings',
                entityId: '0',
                action: 'organization_settings.updated',
                beforeSnapshot: $before,
                afterSnapshot: $after,
                reason: "Updated group: {$group}",
                actorUserId: $userId,
                ipAddress: $request->ip(),
                userAgent: $request->userAgent(),
            );
        } catch (\Throwable) {}

        return ApiResponse::success([
            'settings' => array_merge(self::DEFAULTS, $after),
        ], 'Pengaturan perusahaan disimpan dan berlaku mulai besok.');
    }

    public function storeHoliday(Request $request): ApiResponse
    {
        $validated = $request->validate([
            'date' => ['required', 'date'],
            'name' => ['required', 'string', 'min:2', 'max:120'],
            'type' => ['nullable', 'in:national,company'],
        ]);

        DB::table('holidays')->updateOrInsert(
            ['date' => $validated['date']],
            [
                'name' => $validated['name'],
                'type' => $validated['type'] ?? 'national',
                'updated_at' => now(),
                'created_at' => DB::raw('COALESCE(created_at, CURRENT_TIMESTAMP)'),
            ]
        );

        return ApiResponse::success([
            'holidays' => DB::table('holidays')->orderBy('date')->get(),
        ], 'Hari libur disimpan.', 201);
    }

    public function destroyHoliday(int $id): ApiResponse
    {
        DB::table('holidays')->where('id', $id)->delete();

        return ApiResponse::success([
            'holidays' => DB::table('holidays')->orderBy('date')->get(),
        ], 'Hari libur dihapus.');
    }
}
