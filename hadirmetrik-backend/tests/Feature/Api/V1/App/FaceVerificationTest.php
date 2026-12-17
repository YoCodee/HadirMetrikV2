<?php

namespace Tests\Feature\Api\V1\App;

use App\Modules\Attendance\Application\PurgeExpiredBiometrics;
use App\Modules\Attendance\Infrastructure\Models\FaceTemplate;
use App\Modules\Attendance\Services\FaceVerificationService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class FaceVerificationTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    public function test_verification_can_be_toggled_off_via_config(): void
    {
        Config::set('services.face_verification.enabled', false);

        $service = app(FaceVerificationService::class);

        $this->assertFalse($service->isEnabled());

        $result = $service->verify(999, '/non-existent-file.jpg');

        $this->assertTrue($result['matched']);
        $this->assertTrue($result['bypassed'] ?? false);
        $this->assertSame('off', $result['driver']);
    }

    public function test_verification_can_be_toggled_off_via_hr_organization_settings(): void
    {
        Config::set('services.face_verification.enabled', true);
        Config::set('services.face_verification.driver', 'onnx_arcface');

        DB::table('organization_settings')->updateOrInsert(
            ['key' => 'require_face_clock_in'],
            ['group' => 'attendance', 'value' => 'false', 'created_at' => now(), 'updated_at' => now()]
        );

        $service = app(FaceVerificationService::class);

        $this->assertFalse($service->isEnabled());

        $result = $service->verify(999, '/non-existent-file.jpg');
        $this->assertTrue($result['matched']);
        $this->assertTrue($result['bypassed'] ?? false);
    }

    public function test_threshold_normalizes_legacy_percentage_scale(): void
    {
        $service = app(FaceVerificationService::class);

        $this->assertEqualsWithDelta(0.45, $service->activeThreshold(0.45), 0.0001);
        $this->assertEqualsWithDelta(0.60, $service->activeThreshold(60.0), 0.0001);
    }

    public function test_external_api_driver_matches_and_rejects_using_standard_contract(): void
    {
        $user = $this->makeEmployeeUser();

        $probeFile = tempnam(sys_get_temp_dir(), 'hm_probe_');
        file_put_contents($probeFile, 'fake-jpeg-bytes');

        try {
            FaceTemplate::create([
                'user_id' => $user->id,
                'version' => 1,
                'status' => FaceTemplate::STATUS_ACTIVE,
                'provider' => 'external_api',
                'template_ref' => 'tmpl_test_1',
                'metadata' => [
                    'embeddings' => [
                        ['angle' => 'front', 'vector' => array_fill(0, 128, 0.05)],
                    ],
                ],
                'enrolled_at' => now(),
            ]);

            Config::set('services.face_verification.enabled', true);
            Config::set('services.face_verification.driver', 'external_api');
            Config::set('services.face_verification.external_api_url', 'http://127.0.0.1:8099');
            Config::set('services.face_verification.threshold', 0.45);

            Http::fake([
                'http://127.0.0.1:8099/verify' => Http::sequence()
                    ->push([
                        'matched' => true,
                        'score' => 84.5,
                        'similarity' => 0.845,
                        'model_version' => 'teammate_cnn_v1',
                        'message' => 'Wajah cocok.',
                    ], 200)
                    ->push([
                        'matched' => false,
                        'score' => 18.0,
                        'similarity' => 0.18,
                        'model_version' => 'teammate_cnn_v1',
                        'message' => 'Wajah tidak cocok.',
                    ], 200),
            ]);

            $service = app(FaceVerificationService::class);

            $ok = $service->verify($user->id, $probeFile);
            $this->assertTrue($ok['matched']);
            $this->assertSame('external_api', $ok['driver']);
            $this->assertSame('teammate_cnn_v1', $ok['model_version']);
            $this->assertEqualsWithDelta(84.5, $ok['score'], 0.01);

            $fail = $service->verify($user->id, $probeFile);
            $this->assertFalse($fail['matched']);
            $this->assertEqualsWithDelta(18.0, $fail['score'], 0.01);
        } finally {
            if ($probeFile && file_exists($probeFile)) {
                @unlink($probeFile);
            }
        }
    }

    public function test_returns_unmatched_when_user_has_no_active_face_template(): void
    {
        $user = $this->makeEmployeeUser();
        $probeFile = tempnam(sys_get_temp_dir(), 'hm_probe_');
        file_put_contents($probeFile, 'fake-jpeg-bytes');

        try {
            Config::set('services.face_verification.enabled', true);
            Config::set('services.face_verification.driver', 'onnx_arcface');

            $service = app(FaceVerificationService::class);
            $res = $service->verify($user->id, $probeFile);

            $this->assertFalse($res['matched']);
            $this->assertStringContainsString('belum terdaftar', $res['message']);
        } finally {
            if ($probeFile && file_exists($probeFile)) {
                @unlink($probeFile);
            }
        }
    }

    public function test_liveness_toggle_reads_from_organization_settings(): void
    {
        DB::table('organization_settings')->updateOrInsert(
            ['key' => 'require_liveness'],
            ['group' => 'security', 'value' => 'true', 'created_at' => now(), 'updated_at' => now()]
        );

        $service = app(FaceVerificationService::class);
        $this->assertTrue($service->isLivenessRequired());

        DB::table('organization_settings')->updateOrInsert(
            ['key' => 'require_liveness'],
            ['group' => 'security', 'value' => 'false', 'created_at' => now(), 'updated_at' => now()]
        );
        $this->assertFalse($service->isLivenessRequired());
    }

    public function test_purge_expired_biometrics_clears_old_revoked_templates(): void
    {
        $user = $this->makeEmployeeUser();

        $oldRevoked = FaceTemplate::create([
            'user_id' => $user->id,
            'version' => 1,
            'status' => FaceTemplate::STATUS_REVOKED,
            'provider' => 'insightface_arcface',
            'template_ref' => 'tmpl_old_revoked',
            'metadata' => [
                'embeddings' => [['angle' => 'front', 'vector' => array_fill(0, 64, 0.1)]],
                'photos' => [],
            ],
            'revoked_at' => now()->subDays(45),
        ]);

        $summary = app(PurgeExpiredBiometrics::class)->execute(biometricRetentionDays: 30, attendancePhotoRetentionDays: 90);

        $this->assertSame(1, $summary['templates_purged']);

        $oldRevoked->refresh();
        $this->assertSame(FaceTemplate::STATUS_DELETED, $oldRevoked->status);
        $this->assertArrayNotHasKey('embeddings', $oldRevoked->metadata ?? []);
        $this->assertArrayHasKey('purged_at', $oldRevoked->metadata ?? []);
    }
}
