<?php

namespace Database\Seeders;

use App\Modules\Employees\Infrastructure\Models\Division;
use App\Modules\Employees\Infrastructure\Models\Employee;
use App\Modules\Employees\Infrastructure\Models\Shift;
use App\Modules\Employees\Infrastructure\Models\WorkLocation;
use App\Modules\Identity\Infrastructure\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use RuntimeException;

class DatabaseSeeder extends Seeder
{
    /**
     * Seed the application with development data.
     * Run: php artisan db:seed
     *
     * Passwords are never hardcoded: they must come from the environment
     * (SEED_ADMIN_PASSWORD, SEED_EMPLOYEE_PASSWORD) so no credential lands in
     * version control.
     */
    public function run(): void
    {
        $adminPassword = $this->requiredEnv('SEED_ADMIN_PASSWORD');

        $admin = User::updateOrCreate(
            ['email' => 'hr@hadirmetrik.local'],
            [
                'name' => 'HR Admin',
                'password' => Hash::make($adminPassword),
                'role' => 'hr',
                'status' => 'active',
                'must_change_password' => false,
            ]
        );

        // Seed Master Divisions
        $divisions = [
            ['code' => 'OPS', 'name' => 'Operasional'],
            ['code' => 'SLS', 'name' => 'Penjualan'],
            ['code' => 'FIN', 'name' => 'Keuangan'],
            ['code' => 'HRG', 'name' => 'HR & GA'],
            ['code' => 'TEC', 'name' => 'IT'],
        ];
        foreach ($divisions as $d) {
            Division::firstOrCreate(['code' => $d['code']], ['name' => $d['name'], 'is_active' => true]);
        }

        // Seed Master Shifts
        $shifts = [
            ['name' => 'Pagi 08:00-17:00', 'start' => '08:00:00', 'end' => '17:00:00'],
            ['name' => 'Siang 13:00-22:00', 'start' => '13:00:00', 'end' => '22:00:00'],
            ['name' => 'Malam 21:00-06:00', 'start' => '21:00:00', 'end' => '06:00:00', 'overnight' => true],
        ];
        foreach ($shifts as $s) {
            Shift::firstOrCreate(['name' => $s['name']], [
                'start_time' => $s['start'],
                'end_time' => $s['end'],
                'timezone' => 'Asia/Jakarta',
                'is_overnight' => $s['overnight'] ?? false,
                'is_active' => true,
            ]);
        }

        // Seed Master Work Locations
        $locations = [
            [
                'name' => 'Kantor Pusat Yogyakarta',
                'address' => 'Jl. Jend. Sudirman No. 45, Yogyakarta',
                'latitude' => -7.782871,
                'longitude' => 110.367083,
                'geofence_radius_m' => 100,
            ],
            [
                'name' => 'Gudang Kalasan',
                'address' => 'Jl. Raya Solo - Yogyakarta KM 14, Kalasan, Sleman',
                'latitude' => -7.771234,
                'longitude' => 110.456789,
                'geofence_radius_m' => 150,
            ],
        ];
        foreach ($locations as $l) {
            WorkLocation::firstOrCreate(['name' => $l['name']], [
                'address' => $l['address'],
                'latitude' => $l['latitude'],
                'longitude' => $l['longitude'],
                'geofence_radius_m' => $l['geofence_radius_m'],
                'timezone' => 'Asia/Jakarta',
                'is_active' => true,
            ]);
        }

        // Ensure clean state: delete related child records first, then employees
        \Illuminate\Support\Facades\DB::table('employee_invitations')->delete();
        \Illuminate\Support\Facades\DB::table('employee_shift_assignments')->delete();
        \Illuminate\Support\Facades\DB::table('employee_work_location_assignments')->delete();
        \Illuminate\Support\Facades\DB::table('employee_compensations')->delete();
        Employee::query()->delete();
        User::where('role', '!=', 'hr')->delete();

        $this->command?->info(sprintf(
            'Seeded HR Admin (%s). Master divisions, shifts, and locations are ready. Employee list is clean for exploration.',
            $admin->email
        ));
    }

    private function requiredEnv(string $key): string
    {
        $value = env($key);

        if (! is_string($value) || $value === '') {
            throw new RuntimeException(
                "Seeder requires the {$key} environment variable to create development accounts."
            );
        }

        return $value;
    }
}
