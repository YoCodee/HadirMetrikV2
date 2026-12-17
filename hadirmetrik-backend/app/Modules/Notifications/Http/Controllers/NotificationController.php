<?php

namespace App\Modules\Notifications\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Notifications\Infrastructure\Models\AppNotification;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class NotificationController extends Controller
{
    public function index(Request $request): ApiResponse
    {
        $userId = (int) $request->user()->getAuthIdentifier();

        $rows = AppNotification::query()
            ->where('user_id', $userId)
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->limit(100)
            ->get();

        return ApiResponse::success([
            'unread' => AppNotification::query()->where('user_id', $userId)->whereNull('read_at')->count(),
            'notifications' => $rows->map(fn (AppNotification $n): array => [
                'id' => $n->id,
                'category' => $n->category,
                'title' => $n->title,
                'body' => $n->body,
                'data' => $n->data,
                'read' => $n->read_at !== null,
                'created_at' => $n->created_at?->toIso8601String(),
            ])->all(),
        ]);
    }

    public function markRead(Request $request, int $id): ApiResponse
    {
        $userId = (int) $request->user()->getAuthIdentifier();
        $n = AppNotification::query()->where('user_id', $userId)->find($id);

        if ($n === null) {
            return ApiResponse::error('Notifikasi tidak ditemukan.', 404);
        }

        if ($n->read_at === null) {
            $n->update(['read_at' => now()]);
        }

        return ApiResponse::success(['id' => $n->id, 'read' => true]);
    }

    public function markAllRead(Request $request): ApiResponse
    {
        $userId = (int) $request->user()->getAuthIdentifier();
        $count = AppNotification::query()
            ->where('user_id', $userId)
            ->whereNull('read_at')
            ->update(['read_at' => now()]);

        return ApiResponse::success(['updated' => $count]);
    }
}
