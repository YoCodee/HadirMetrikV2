<?php

namespace App\Modules\Notifications\Infrastructure;

use App\Modules\Notifications\Contracts\Notifier;
use App\Modules\Notifications\Infrastructure\Models\AppNotification;
use Illuminate\Support\Facades\Log;
use Throwable;

final class DatabaseNotifier implements Notifier
{
    public function notify(int $userId, string $category, string $title, ?string $body = null, array $data = []): void
    {
        try {
            AppNotification::query()->create([
                'user_id' => $userId,
                'category' => $category,
                'title' => mb_substr($title, 0, 255),
                'body' => $body,
                'data' => $data === [] ? null : $data,
            ]);
        } catch (Throwable $e) {
            // A notification must never break the action that triggered it.
            Log::warning('Failed to store notification', ['error' => $e->getMessage()]);
        }
    }

    public function notifyHr(string $category, string $title, ?string $body = null, array $data = []): void
    {
        try {
            $hrUserIds = \Illuminate\Support\Facades\DB::table('users')
                ->whereIn('role', ['hr', 'admin'])
                ->pluck('id');

            foreach ($hrUserIds as $hrId) {
                $this->notify((int) $hrId, $category, $title, $body, $data);
            }
        } catch (Throwable $e) {
            Log::warning('Failed to store HR notification', ['error' => $e->getMessage()]);
        }
    }
}
