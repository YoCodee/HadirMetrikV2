<?php

namespace App\Modules\Payroll\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Notifications\Contracts\Notifier;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SalaryQuestionController extends Controller
{
    public function __construct(
        private readonly Notifier $notifier,
    ) {}

    public function indexMine(Request $request): ApiResponse
    {
        $userId = (int) $request->user()->getAuthIdentifier();
        $rows = DB::table('salary_questions')
            ->where('user_id', $userId)
            ->orderByDesc('created_at')
            ->get();

        return ApiResponse::success(['questions' => $rows]);
    }

    public function store(Request $request): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();

        $validated = $request->validate([
            'salary_statement_id' => ['nullable', 'integer'],
            'period_label' => ['nullable', 'string', 'max:60'],
            'topic' => ['required', 'string', 'max:60'],
            'question' => ['required', 'string', 'min:5', 'max:2000'],
        ]);

        $id = DB::table('salary_questions')->insertGetId([
            'user_id' => $userId,
            'salary_statement_id' => $validated['salary_statement_id'] ?? null,
            'period_label' => $validated['period_label'] ?? null,
            'topic' => $validated['topic'],
            'question' => $validated['question'],
            'status' => 'pending',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        try {
            $this->notifier->notifyHr(
                Notifier::GAJI,
                "Pertanyaan gaji dari {$user->name}",
                "Topik {$validated['topic']}: " . mb_substr($validated['question'], 0, 120),
                ['salary_question_id' => $id]
            );
        } catch (\Throwable) {}

        $row = DB::table('salary_questions')->find($id);

        return ApiResponse::success(['question' => $row], 'Pertanyaan gaji terkirim ke HR.', 201);
    }

    public function indexHr(): ApiResponse
    {
        $rows = DB::table('salary_questions as q')
            ->leftJoin('users as u', 'u.id', '=', 'q.user_id')
            ->leftJoin('employees as e', 'e.user_id', '=', 'q.user_id')
            ->orderByRaw("CASE WHEN q.status = 'pending' THEN 0 ELSE 1 END")
            ->orderByDesc('q.created_at')
            ->get([
                'q.id',
                'q.user_id',
                'q.salary_statement_id',
                'q.period_label',
                'q.topic',
                'q.question',
                'q.answer',
                'q.status',
                'q.answered_at',
                'q.created_at',
                DB::raw('COALESCE(e.full_name, u.name) as employee_name'),
                'e.employee_number',
            ]);

        return ApiResponse::success(['questions' => $rows]);
    }

    public function reply(Request $request, int $id): ApiResponse
    {
        $hrUser = $request->user();
        $validated = $request->validate([
            'answer' => ['required', 'string', 'min:3', 'max:2000'],
        ]);

        $row = DB::table('salary_questions')->find($id);
        if (! $row) {
            return ApiResponse::error('Pertanyaan tidak ditemukan.', 404);
        }

        DB::table('salary_questions')->where('id', $id)->update([
            'answer' => $validated['answer'],
            'status' => 'answered',
            'answered_by' => (int) $hrUser->getAuthIdentifier(),
            'answered_at' => now(),
            'updated_at' => now(),
        ]);

        try {
            $this->notifier->notify(
                (int) $row->user_id,
                Notifier::GAJI,
                "Jawaban HR atas pertanyaan gaji ({$row->topic})",
                mb_substr($validated['answer'], 0, 140),
                ['salary_question_id' => $id]
            );
        } catch (\Throwable) {}

        return ApiResponse::success([
            'question' => DB::table('salary_questions')->find($id),
        ], 'Balasan terkirim ke karyawan.');
    }
}
