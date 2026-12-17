<?php

namespace App\Modules\Employees\Http\Controllers;

use App\Http\Controllers\Controller;
use Illuminate\Http\Response;

/**
 * Public bridge between the invitation email (HTTP, clickable everywhere) and
 * the app's custom scheme. Dev-only replacement for a universal link; see
 * docs/architecture.md §12.6.
 */
final class InvitationBridgeController extends Controller
{
    public function __invoke(string $token): Response
    {
        $frontendUrl = env('FRONTEND_URL', 'http://localhost:3000');
        $webUrl = rtrim((string) $frontendUrl, '/').'/?token='.$token;

        return response()
            ->view('invitations.bridge', [
                'token' => $token,
                'webUrl' => $webUrl,
            ])
            ->header('Referrer-Policy', 'no-referrer')
            ->header('X-Robots-Tag', 'noindex, nofollow');
    }
}
