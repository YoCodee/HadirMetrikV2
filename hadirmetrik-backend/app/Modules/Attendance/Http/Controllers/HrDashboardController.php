<?php

namespace App\Modules\Attendance\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Attendance\Application\Report\HrWorkforceReport;
use App\Modules\Attendance\Infrastructure\Models\ClockRecord;
use App\Shared\Http\ApiResponse;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Symfony\Component\HttpFoundation\StreamedResponse;

class HrDashboardController extends Controller
{
    public function __construct(
        private readonly HrWorkforceReport $report
    ) {}

    public function summary(Request $request): ApiResponse
    {
        $dateStr = $request->query('date');
        $divisionId = $request->query('division_id') ? (int) $request->query('division_id') : null;
        $locationId = $request->query('work_location_id') ? (int) $request->query('work_location_id') : null;

        $summary = $this->report->summary($dateStr, $divisionId, $locationId, $request->user()?->id);

        return ApiResponse::success($summary, 'Ringkasan dashboard HR berhasil dimuat.');
    }

    public function trends(Request $request): ApiResponse
    {
        $days = (int) $request->query('days', 10);
        $divisionId = $request->query('division_id') ? (int) $request->query('division_id') : null;

        $trends = $this->report->trends($days, $divisionId);

        return ApiResponse::success($trends, 'Tren kehadiran berhasil dimuat.');
    }

    public function divisionHeatmap(Request $request): ApiResponse
    {
        $days = (int) $request->query('days', 5);
        $heatmap = $this->report->divisionHeatmap($days);

        return ApiResponse::success($heatmap, 'Heatmap kehadiran per divisi berhasil dimuat.');
    }

    public function workHours(Request $request): ApiResponse
    {
        $days = (int) $request->query('days', 30);
        $divisionId = $request->query('division_id') ? (int) $request->query('division_id') : null;

        $data = $this->report->workHours($days, $divisionId);

        return ApiResponse::success($data, 'Distribusi jam kerja berhasil dimuat.');
    }

    public function activity(Request $request): ApiResponse
    {
        $limit = (int) $request->query('limit', 10);
        $data = $this->report->activity($limit);

        return ApiResponse::success($data, 'Aktivitas terbaru berhasil dimuat.');
    }

    public function filters(Request $request): ApiResponse
    {
        $data = $this->report->filters();

        return ApiResponse::success($data, 'Opsi filter HR berhasil dimuat.');
    }

    public function divisionBreakdown(Request $request): ApiResponse
    {
        $dateStr = $request->query('date', Carbon::today()->toDateString());

        if (! Schema::hasTable('divisions')) {
            return ApiResponse::success([], 'Data divisi belum tersedia.');
        }

        $divisions = DB::table('divisions')->where('is_active', true)->get();
        $breakdown = [];

        foreach ($divisions as $division) {
            $employees = DB::table('employees')
                ->where('division_id', $division->id)
                ->where('employment_status', '!=', 'terminated')
                ->get();

            $total = $employees->count();
            $userIds = $employees->pluck('user_id')->filter()->all();

            $present = 0;
            if (! empty($userIds)) {
                $present = ClockRecord::whereDate('date', $dateStr)
                    ->whereIn('user_id', $userIds)
                    ->whereNotNull('clock_in')
                    ->count();
            }

            $rate = $total > 0 ? round(($present / $total) * 100, 1) : 0.0;

            $breakdown[] = [
                'division_id' => $division->id,
                'name' => $division->name,
                'total_employees' => $total,
                'present_count' => $present,
                'attendance_rate' => $rate,
            ];
        }

        return ApiResponse::success($breakdown, 'Statistik kehadiran per divisi berhasil dimuat.');
    }

    public function exportAttendanceReport(Request $request): StreamedResponse
    {
        $startDate = $request->query('start_date', Carbon::today()->startOfMonth()->toDateString());
        $endDate = $request->query('end_date', Carbon::today()->toDateString());

        $records = DB::table('clock_records')
            ->join('users', 'users.id', '=', 'clock_records.user_id')
            ->leftJoin('employees', 'employees.user_id', '=', 'users.id')
            ->leftJoin('divisions', 'divisions.id', '=', 'employees.division_id')
            ->whereBetween('clock_records.date', [$startDate, $endDate])
            ->select(
                'clock_records.date',
                'employees.employee_number',
                'employees.full_name',
                'divisions.name as division_name',
                'clock_records.clock_in',
                'clock_records.clock_out',
                'clock_records.status'
            )
            ->orderBy('clock_records.date')
            ->orderBy('employees.full_name')
            ->get();

        $headers = [
            'Content-Type' => 'text/csv; charset=UTF-8',
            'Content-Disposition' => "attachment; filename=\"laporan_presensi_{$startDate}_{$endDate}.csv\"",
        ];

        return response()->stream(function () use ($records) {
            $handle = fopen('php://output', 'w');
            fputcsv($handle, ['Tanggal', 'Nomor Karyawan', 'Nama Karyawan', 'Divisi', 'Jam Masuk', 'Jam Keluar', 'Status']);

            foreach ($records as $row) {
                fputcsv($handle, [
                    $row->date,
                    $row->employee_number ?? '-',
                    $row->full_name ?? '-',
                    $row->division_name ?? '-',
                    $row->clock_in ? Carbon::parse($row->clock_in)->format('H:i:s') : '-',
                    $row->clock_out ? Carbon::parse($row->clock_out)->format('H:i:s') : '-',
                    $row->status,
                ]);
            }

            fclose($handle);
        }, 200, $headers);
    }
}
