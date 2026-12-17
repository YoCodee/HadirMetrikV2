<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Resend, Postmark, AWS, and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'key' => env('POSTMARK_API_KEY'),
    ],

    'resend' => [
        'key' => env('RESEND_API_KEY'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

    'face_verification' => [
        // Master ON/OFF switch (can also be toggled via HR Settings `require_face_clock_in`)
        'enabled' => filter_var(env('FACE_VERIFICATION_ENABLED', true), FILTER_VALIDATE_BOOLEAN),
        // Pluggable driver: 'onnx_arcface' | 'external_api' | 'off'
        'driver' => env('FACE_VERIFICATION_DRIVER', 'onnx_arcface'),
        // Cosine similarity threshold (0.0 - 1.0). Default 0.45 calibrated for InsightFace ArcFace.
        'threshold' => (float) env('FACE_VERIFY_THRESHOLD', 0.45),
        // Anti-spoofing liveness check (matches HR Settings default `require_liveness = true`)
        'require_liveness' => filter_var(env('FACE_REQUIRE_LIVENESS', true), FILTER_VALIDATE_BOOLEAN),
        // Local FastAPI face_service.py URL (optional; falls back to CLI if unreachable)
        'service_url' => env('FACE_SERVICE_URL', 'http://127.0.0.1:8001'),
        // Teammate's custom ML HTTP API URL when driver = 'external_api'
        'external_api_url' => env('FACE_EXTERNAL_API_URL', ''),
        // Model variant: 'buffalo_s' (MobileFaceNet ArcFace) or 'buffalo_l' (ResNet50 ArcFace)
        'model_variant' => env('FACE_MODEL_VARIANT', 'buffalo_s'),
        'python_binary' => env('FACE_PYTHON_BINARY', 'python'),
        'timeout' => (int) env('FACE_VERIFY_TIMEOUT', 20),
    ],

];
