<?php

namespace App\Modules\Identity\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Notifications\Contracts\Notifier;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

final class ForgotPasswordController extends Controller
{
    public function __invoke(Request $request, Notifier $notifier): ApiResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'email', 'max:190'],
        ]);

        $email = strtolower(trim((string) $validated['email']));
        $user = DB::table('users')->whereRaw('LOWER(email) = ?', [$email])->first();

        if ($user !== null) {
            try {
                DB::table('security_events')->insert([
                    'event' => 'auth.password_reset_requested',
                    'actor_user_id' => $user->id,
                    'context' => json_encode([
                        'email' => $email,
                        'ip' => $request->ip(),
                        'user_agent' => $request->userAgent(),
                    ]),
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            } catch (\Throwable) {
            }

            try {
                $notifier->notifyHr(
                    Notifier::SISTEM,
                    'Permintaan reset kata sandi',
                    "{$user->name} ({$email}) mengajukan pemulihan kata sandi dari halaman login.",
                    ['user_id' => $user->id, 'email' => $email],
                );
            } catch (\Throwable) {
            }
        }

        // Generic response per PRD FR-K-05 (do not leak whether email exists)
        return ApiResponse::success(
            ['requested' => true],
            'Jika email terdaftar, instruksi pemulihan akun telah dicatat dan diteruskan ke HR.',
        );
    }
}
