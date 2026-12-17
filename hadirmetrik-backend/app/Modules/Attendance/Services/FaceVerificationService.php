<?php

namespace App\Modules\Attendance\Services;

use App\Modules\Attendance\Infrastructure\Models\FaceTemplate;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;
use Symfony\Component\Process\Process;

class FaceVerificationService
{
    /**
     * Check whether face verification is currently enabled.
     * Can be toggled OFF via .env (FACE_VERIFICATION_ENABLED=false),
     * driver = 'off', or HR Settings (`require_face_clock_in` = 'false').
     */
    public function isEnabled(): bool
    {
        if (! (bool) config('services.face_verification.enabled', true)) {
            return false;
        }

        $driver = $this->activeDriver();
        if ($driver === 'off' || $driver === 'bypass') {
            return false;
        }

        $orgToggle = $this->getOrgSetting('require_face_clock_in');
        if ($orgToggle !== null && in_array(strtolower($orgToggle), ['false', '0', 'off', 'no'], true)) {
            return false;
        }

        return true;
    }

    /**
     * Active pluggable driver: 'onnx_arcface' | 'external_api' | 'off'
     */
    public function activeDriver(): string
    {
        $fromOrg = $this->getOrgSetting('face_verification_driver');
        if ($fromOrg !== null && $fromOrg !== '') {
            return strtolower(trim($fromOrg));
        }

        return strtolower(trim((string) config('services.face_verification.driver', 'onnx_arcface')));
    }

    /**
     * Effective Cosine Similarity threshold (0.0 - 1.0).
     */
    public function activeThreshold(?float $override = null): float
    {
        $val = $override;
        if ($val === null) {
            $fromOrg = $this->getOrgSetting('face_verify_threshold');
            if ($fromOrg !== null && is_numeric($fromOrg)) {
                $val = (float) $fromOrg;
            } else {
                $val = (float) config('services.face_verification.threshold', 0.45);
            }
        }

        // Guard against legacy 0..100 percentage scale
        if ($val > 1.0) {
            $val = $val / 100.0;
        }

        return max(0.05, min(0.99, $val));
    }

    /**
     * Check whether anti-spoofing liveness check is enabled via HR Settings or config.
     */
    public function isLivenessRequired(): bool
    {
        $fromOrg = $this->getOrgSetting('require_liveness');
        if ($fromOrg !== null && $fromOrg !== '') {
            return ! in_array(strtolower($fromOrg), ['false', '0', 'off', 'no'], true);
        }

        return (bool) config('services.face_verification.require_liveness', true);
    }

    /**
     * Extract a 512-D ArcFace embedding from a single photo (used during enrollment).
     *
     * @return array{detected: bool, embedding: ?array, det_score: float, model_version: ?string, message: string}
     */
    public function extractEmbedding(string $imageFullPath): array
    {
        if (! file_exists($imageFullPath)) {
            return [
                'detected' => false,
                'embedding' => null,
                'det_score' => 0.0,
                'model_version' => null,
                'message' => 'File foto tidak ditemukan.',
            ];
        }

        if (! $this->isEnabled()) {
            return [
                'detected' => true,
                'embedding' => null,
                'det_score' => 1.0,
                'model_version' => 'off',
                'message' => 'Verifikasi wajah dinonaktifkan (mode OFF).',
            ];
        }

        $driver = $this->activeDriver();
        if ($driver === 'external_api') {
            $extUrl = $this->externalApiUrl();
            if ($extUrl !== '') {
                $httpRes = $this->callHttpJson(rtrim($extUrl, '/').'/extract', [
                    'image_path' => $imageFullPath,
                ]);
                if ($httpRes !== null) {
                    return [
                        'detected' => (bool) ($httpRes['detected'] ?? false),
                        'embedding' => is_array($httpRes['embedding'] ?? null) ? $httpRes['embedding'] : null,
                        'det_score' => (float) ($httpRes['det_score'] ?? 0.0),
                        'model_version' => $httpRes['model_version'] ?? 'external_api',
                        'message' => (string) ($httpRes['message'] ?? ''),
                    ];
                }
            }
        }

        // Try local FastAPI first
        $serviceUrl = trim((string) config('services.face_verification.service_url', ''));
        if ($serviceUrl !== '') {
            $httpRes = $this->callHttpJson(rtrim($serviceUrl, '/').'/extract', [
                'image_path' => $imageFullPath,
            ], 3);
            if ($httpRes !== null && array_key_exists('detected', $httpRes)) {
                return [
                    'detected' => (bool) $httpRes['detected'],
                    'embedding' => is_array($httpRes['embedding'] ?? null) ? $httpRes['embedding'] : null,
                    'det_score' => (float) ($httpRes['det_score'] ?? 0.0),
                    'model_version' => $httpRes['model_version'] ?? null,
                    'message' => (string) ($httpRes['message'] ?? ''),
                ];
            }
        }

        // Fallback to CLI
        $cliRes = $this->runPythonCli([
            '--mode', 'extract',
            '--probe', $imageFullPath,
            '--variant', (string) config('services.face_verification.model_variant', 'buffalo_s'),
        ]);

        if ($cliRes === null) {
            return [
                'detected' => false,
                'embedding' => null,
                'det_score' => 0.0,
                'model_version' => null,
                'message' => 'Gagal mengekstrak fitur wajah.',
            ];
        }

        return [
            'detected' => (bool) ($cliRes['detected'] ?? false),
            'embedding' => is_array($cliRes['embedding'] ?? null) ? $cliRes['embedding'] : null,
            'det_score' => (float) ($cliRes['det_score'] ?? 0.0),
            'model_version' => $cliRes['model_version'] ?? null,
            'message' => (string) ($cliRes['message'] ?? ''),
        ];
    }

    /**
     * Verify probe photo against enrolled face template embeddings / photos.
     *
     * @return array{matched: bool, score: float, similarity?: float, bypassed?: bool, driver?: string, model_version?: ?string, message: string}
     */
    public function verify(int $userId, string $probeFullPath, ?float $threshold = null): array
    {
        if (! $this->isEnabled()) {
            return [
                'matched' => true,
                'score' => 100.0,
                'similarity' => 1.0,
                'bypassed' => true,
                'driver' => 'off',
                'model_version' => null,
                'message' => 'Verifikasi wajah sedang dinonaktifkan (mode OFF).',
            ];
        }

        if (! file_exists($probeFullPath)) {
            return [
                'matched' => false,
                'score' => 0.0,
                'similarity' => 0.0,
                'driver' => $this->activeDriver(),
                'message' => 'Foto presensi tidak ditemukan pada server.',
            ];
        }

        $template = FaceTemplate::query()
            ->where('user_id', $userId)
            ->where('status', FaceTemplate::STATUS_ACTIVE)
            ->orderByDesc('version')
            ->first();

        if (! $template) {
            return [
                'matched' => false,
                'score' => 0.0,
                'similarity' => 0.0,
                'driver' => $this->activeDriver(),
                'message' => 'Wajah belum terdaftar di sistem. Silakan lakukan registrasi wajah terlebih dahulu.',
            ];
        }

        $metadata = is_array($template->metadata)
            ? $template->metadata
            : (json_decode((string) ($template->metadata ?? '{}'), true) ?: []);

        $galleryEmbeddings = $this->extractStoredEmbeddings($metadata);
        $galleryPaths = $this->resolveGalleryPaths($metadata);

        if (empty($galleryEmbeddings) && empty($galleryPaths)) {
            return [
                'matched' => false,
                'score' => 0.0,
                'similarity' => 0.0,
                'driver' => $this->activeDriver(),
                'message' => 'Sampel foto/embedding biometrik terdaftar tidak ditemukan.',
            ];
        }

        $effectiveThreshold = $this->activeThreshold($threshold);
        $driver = $this->activeDriver();

        // Driver 1: External HTTP ML API (teammate's plug-in service)
        if ($driver === 'external_api') {
            return $this->verifyViaExternalApi($probeFullPath, $galleryEmbeddings, $galleryPaths, $effectiveThreshold);
        }

        // Driver 2 (default): ONNX SCRFD + ArcFace (FastAPI with CLI fallback)
        return $this->verifyViaOnnxArcFace($probeFullPath, $galleryEmbeddings, $galleryPaths, $effectiveThreshold);
    }

    private function verifyViaExternalApi(
        string $probeFullPath,
        array $galleryEmbeddings,
        array $galleryPaths,
        float $threshold
    ): array {
        $extUrl = $this->externalApiUrl();
        if ($extUrl === '') {
            return [
                'matched' => false,
                'score' => 0.0,
                'similarity' => 0.0,
                'driver' => 'external_api',
                'message' => 'URL layanan ML eksternal (FACE_EXTERNAL_API_URL) belum dikonfigurasi.',
            ];
        }

        $res = $this->callHttpJson(rtrim($extUrl, '/').'/verify', [
            'probe_path' => $probeFullPath,
            'gallery_embeddings' => $galleryEmbeddings ?: null,
            'gallery_paths' => $galleryPaths ?: null,
            'threshold' => $threshold,
            'require_liveness' => $this->isLivenessRequired(),
        ], (int) config('services.face_verification.timeout', 15));

        if ($res === null || ! isset($res['matched'])) {
            return [
                'matched' => false,
                'score' => 0.0,
                'similarity' => 0.0,
                'driver' => 'external_api',
                'message' => 'Gagal menghubungi layanan verifikasi wajah eksternal.',
            ];
        }

        return [
            'matched' => (bool) $res['matched'],
            'score' => (float) ($res['score'] ?? 0.0),
            'similarity' => (float) ($res['similarity'] ?? ($res['confidence'] ?? 0.0)),
            'driver' => 'external_api',
            'model_version' => $res['model_version'] ?? 'external_api',
            'message' => (string) ($res['message'] ?? ''),
        ];
    }

    private function verifyViaOnnxArcFace(
        string $probeFullPath,
        array $galleryEmbeddings,
        array $galleryPaths,
        float $threshold
    ): array {
        $requireLiveness = $this->isLivenessRequired();

        // 1. Try warm local FastAPI microservice first
        $serviceUrl = trim((string) config('services.face_verification.service_url', ''));
        if ($serviceUrl !== '') {
            $httpRes = $this->callHttpJson(rtrim($serviceUrl, '/').'/verify', [
                'probe_path' => $probeFullPath,
                'gallery_embeddings' => $galleryEmbeddings ?: null,
                'gallery_paths' => $galleryPaths ?: null,
                'threshold' => $threshold,
                'require_liveness' => $requireLiveness,
            ], 5);

            if ($httpRes !== null && isset($httpRes['matched'])) {
                return [
                    'matched' => (bool) $httpRes['matched'],
                    'liveness_passed' => (bool) ($httpRes['liveness_passed'] ?? true),
                    'score' => (float) ($httpRes['score'] ?? 0.0),
                    'similarity' => (float) ($httpRes['similarity'] ?? 0.0),
                    'driver' => 'onnx_arcface',
                    'model_version' => $httpRes['model_version'] ?? null,
                    'message' => (string) ($httpRes['message'] ?? ''),
                ];
            }
        }

        // 2. Fallback to Python CLI (loads ONNX models directly)
        $tempEmbFile = null;
        try {
            $args = [
                '--mode', 'verify',
                '--probe', $probeFullPath,
                '--threshold', (string) $threshold,
                '--variant', (string) config('services.face_verification.model_variant', 'buffalo_s'),
            ];

            if ($requireLiveness) {
                $args[] = '--require-liveness';
            }

            if (! empty($galleryEmbeddings)) {
                $tempEmbFile = tempnam(sys_get_temp_dir(), 'hm_emb_');
                if ($tempEmbFile !== false) {
                    file_put_contents($tempEmbFile, json_encode($galleryEmbeddings));
                    $args[] = '--embeddings-json';
                    $args[] = $tempEmbFile;
                }
            }

            if (! empty($galleryPaths)) {
                $args[] = '--gallery';
                foreach ($galleryPaths as $gp) {
                    $args[] = $gp;
                }
            }

            $result = $this->runPythonCli($args);
            if ($result === null || ! isset($result['matched'])) {
                return [
                    'matched' => false,
                    'score' => 0.0,
                    'similarity' => 0.0,
                    'driver' => 'onnx_arcface',
                    'message' => 'Gagal menjalankan engine biometrik wajah.',
                ];
            }

            return [
                'matched' => (bool) $result['matched'],
                'score' => (float) ($result['score'] ?? 0.0),
                'similarity' => (float) ($result['similarity'] ?? 0.0),
                'driver' => 'onnx_arcface',
                'model_version' => $result['model_version'] ?? null,
                'message' => (string) ($result['message'] ?? ''),
            ];
        } finally {
            if ($tempEmbFile && is_string($tempEmbFile) && file_exists($tempEmbFile)) {
                @unlink($tempEmbFile);
            }
        }
    }

    private function runPythonCli(array $args): ?array
    {
        $scriptPath = base_path('scripts/face_verifier.py');
        $pythonBinary = (string) config('services.face_verification.python_binary', 'python');
        $timeout = (int) config('services.face_verification.timeout', 20);

        try {
            $process = new Process(array_merge([$pythonBinary, $scriptPath], $args));
            $process->setTimeout($timeout);
            $process->run();

            if (! $process->isSuccessful()) {
                Log::error('Face verifier script failed: '.$process->getErrorOutput());
                return null;
            }

            $output = trim($process->getOutput());
            $decoded = json_decode($output, true);
            if (! is_array($decoded)) {
                Log::error('Invalid face verifier JSON output: '.$output);
                return null;
            }

            return $decoded;
        } catch (\Throwable $e) {
            Log::error('FaceVerificationService CLI exception: '.$e->getMessage());
            return null;
        }
    }

    private function callHttpJson(string $url, array $payload, int $timeoutSeconds = 5): ?array
    {
        try {
            $response = Http::timeout($timeoutSeconds)
                ->acceptJson()
                ->post($url, $payload);

            if (! $response->successful()) {
                return null;
            }

            $json = $response->json();

            return is_array($json) ? $json : null;
        } catch (\Throwable) {
            return null;
        }
    }

    private function extractStoredEmbeddings(array $metadata): array
    {
        $raw = $metadata['embeddings'] ?? [];
        if (! is_array($raw)) {
            return [];
        }

        $valid = [];
        foreach ($raw as $item) {
            if (is_array($item) && isset($item['vector']) && is_array($item['vector']) && count($item['vector']) >= 64) {
                $valid[] = $item['vector'];
            } elseif (is_array($item) && count($item) >= 64 && is_numeric($item[0] ?? null)) {
                $valid[] = $item;
            }
        }

        return $valid;
    }

    private function resolveGalleryPaths(array $metadata): array
    {
        $photos = $metadata['photos'] ?? [];
        $galleryPaths = [];

        foreach ($photos as $p) {
            $rel = is_array($p) ? ($p['path'] ?? null) : null;
            if (! $rel) {
                continue;
            }

            $candidates = [
                storage_path('app/private/'.$rel),
                storage_path('app/public/'.$rel),
                storage_path('app/'.$rel),
            ];
            foreach ($candidates as $cand) {
                if (file_exists($cand)) {
                    $galleryPaths[] = $cand;
                    break;
                }
            }
        }

        return $galleryPaths;
    }

    private function externalApiUrl(): string
    {
        $fromOrg = $this->getOrgSetting('face_external_api_url');
        if ($fromOrg !== null && trim($fromOrg) !== '') {
            return trim($fromOrg);
        }

        return trim((string) config('services.face_verification.external_api_url', ''));
    }

    private function getOrgSetting(string $key): ?string
    {
        try {
            if (! Schema::hasTable('organization_settings')) {
                return null;
            }
            $val = DB::table('organization_settings')->where('key', $key)->value('value');

            return $val !== null ? (string) $val : null;
        } catch (\Throwable) {
            return null;
        }
    }
}
