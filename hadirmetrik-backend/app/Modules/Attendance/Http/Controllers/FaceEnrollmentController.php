<?php

namespace App\Modules\Attendance\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Attendance\Http\Requests\StoreFaceEnrollmentRequest;
use App\Modules\Attendance\Infrastructure\Models\FaceEnrollmentRequest;
use App\Modules\Attendance\Infrastructure\Models\FaceTemplate;
use App\Modules\Attendance\Services\FaceVerificationService;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

class FaceEnrollmentController extends Controller
{
    public function __construct(
        private readonly FaceVerificationService $faceVerifier,
    ) {}

    /**
     * Submit a face enrollment attempt.
     *
     * Extracts 512-D ArcFace embeddings when photos are uploaded and verification is enabled.
     * The template is versioned per user.
     */
    public function store(StoreFaceEnrollmentRequest $request): ApiResponse
    {
        $user = $request->user();
        $validated = $request->validated();

        $version = (int) FaceTemplate::where('user_id', $user->id)->max('version') + 1;

        $photoPaths = [];
        $embeddings = [];
        $detectedModelVersion = null;
        $angleNames = ['front', 'left', 'right', 'up', 'down'];
        if ($request->hasFile('photos')) {
            $files = (array) $request->file('photos');
            foreach ($files as $idx => $file) {
                if ($file && $file->isValid()) {
                    $angle = $angleNames[$idx] ?? "angle_{$idx}";
                    $ext = $file->getClientOriginalExtension() ?: 'jpg';
                    $filename = "sample_{$idx}_{$angle}.{$ext}";
                    $path = $file->storeAs("face_samples/{$user->id}/v{$version}", $filename, 'local');
                    $photoPaths[] = [
                        'angle' => $angle,
                        'path' => $path,
                        'download_url' => url("/api/v1/face/templates/{$version}/photos/{$angle}"),
                    ];

                    $fullPath = storage_path('app/private/'.$path);
                    if (! file_exists($fullPath)) {
                        $fullPath = storage_path('app/'.$path);
                    }
                    if (file_exists($fullPath) && $this->faceVerifier->isEnabled()) {
                        $extRes = $this->faceVerifier->extractEmbedding($fullPath);
                        if (! empty($extRes['detected']) && is_array($extRes['embedding'])) {
                            $embeddings[] = [
                                'angle' => $angle,
                                'det_score' => $extRes['det_score'],
                                'vector' => $extRes['embedding'],
                            ];
                            $detectedModelVersion = $extRes['model_version'] ?? $detectedModelVersion;
                        }
                    }
                }
            }
        }

        $metadata = $validated['metadata'] ?? [];
        if (! empty($photoPaths)) {
            $metadata['photos'] = $photoPaths;
            $metadata['photo_count'] = count($photoPaths);
        }
        if (! empty($embeddings)) {
            $metadata['embeddings'] = $embeddings;
            $metadata['embedding_count'] = count($embeddings);
            $metadata['model_version'] = $detectedModelVersion;
        }

        $sampleCount = ! empty($photoPaths) ? count($photoPaths) : ($validated['sample_count'] ?? 0);
        $isCompleted = $sampleCount >= 5;
        $templateStatus = $isCompleted ? FaceTemplate::STATUS_ACTIVE : FaceTemplate::STATUS_PENDING;
        $enrollmentStatus = $isCompleted ? FaceEnrollmentRequest::STATUS_COMPLETED : FaceEnrollmentRequest::STATUS_PENDING;
        $defaultProvider = $detectedModelVersion ? 'insightface_arcface' : $this->faceVerifier->activeDriver();

        $template = FaceTemplate::create([
            'user_id' => $user->id,
            'version' => $version,
            'status' => $templateStatus,
            'provider' => $validated['provider'] ?? $defaultProvider,
            'template_ref' => $validated['template_ref'] ?? 'tmpl_'.\Illuminate\Support\Str::random(16),
            'metadata' => ! empty($metadata) ? $metadata : null,
            'enrolled_at' => $isCompleted ? now() : null,
        ]);

        $enrollment = FaceEnrollmentRequest::create([
            'user_id' => $user->id,
            'face_template_id' => $template->id,
            'status' => $enrollmentStatus,
            'provider' => $validated['provider'] ?? $defaultProvider,
            'sample_count' => $sampleCount,
            'metadata' => ! empty($metadata) ? $metadata : null,
            'submitted_at' => now(),
            'processed_at' => $isCompleted ? now() : null,
        ]);

        if ($isCompleted) {
            \App\Modules\Employees\Infrastructure\Models\Employee::where('user_id', $user->id)
                ->update(['face_registered_at' => now()]);

            try {
                app(\App\Modules\Notifications\Contracts\Notifier::class)->notifyHr(
                    \App\Modules\Notifications\Contracts\Notifier::SISTEM,
                    "Pendaftaran Wajah: {$user->name}",
                    'Karyawan berhasil memverifikasi biometrik wajah 5 sudut.',
                    ['user_id' => $user->id, 'template_id' => $template->id]
                );
            } catch (\Throwable) {}
        }

        return ApiResponse::success([
            'enrollment' => $this->enrollmentPayload($enrollment),
            'template' => $this->templatePayload($template),
        ], 'Pendaftaran wajah berhasil diproses dan terverifikasi.', 201);
    }

    public function status(Request $request, int $id): ApiResponse
    {
        $enrollment = FaceEnrollmentRequest::where('user_id', $request->user()->id)->find($id);

        if (! $enrollment) {
            return ApiResponse::error('Permintaan enrollment tidak ditemukan.', 404);
        }

        return ApiResponse::success($this->enrollmentPayload($enrollment));
    }

    public function index(Request $request): ApiResponse
    {
        $templates = FaceTemplate::where('user_id', $request->user()->id)
            ->orderByDesc('version')
            ->get();

        return ApiResponse::success(
            $templates->map(fn (FaceTemplate $template) => $this->templatePayload($template)),
        );
    }

    public function revoke(Request $request, int $id): ApiResponse
    {
        $template = FaceTemplate::where('user_id', $request->user()->id)->find($id);

        if (! $template) {
            return ApiResponse::error('Template wajah tidak ditemukan.', 404);
        }

        if ($template->status === FaceTemplate::STATUS_DELETED) {
            return ApiResponse::error('Template wajah sudah dihapus.', 422);
        }

        $template->update([
            'status' => FaceTemplate::STATUS_REVOKED,
            'revoked_at' => now(),
        ]);

        return ApiResponse::success($this->templatePayload($template->fresh()), 'Template wajah dicabut.');
    }

    public function destroy(Request $request, int $id): ApiResponse
    {
        $template = FaceTemplate::where('user_id', $request->user()->id)->find($id);

        if (! $template) {
            return ApiResponse::error('Template wajah tidak ditemukan.', 404);
        }

        $template->update([
            'status' => FaceTemplate::STATUS_DELETED,
            'deleted_at' => now(),
        ]);

        return ApiResponse::success($this->templatePayload($template->fresh()), 'Template wajah dihapus.');
    }

    public function photo(Request $request, int $id, string $angle): \Symfony\Component\HttpFoundation\BinaryFileResponse|ApiResponse
    {
        $template = FaceTemplate::find($id);
        if (! $template) {
            return ApiResponse::error('Template wajah tidak ditemukan.', 404);
        }

        $user = $request->user();
        $isOwner = (int) $user->getAuthIdentifier() === (int) $template->user_id;
        $role = $user->role ?? '';
        $isHrOrAdmin = in_array($role, ['hr', 'admin'], true);

        if (! $isOwner && ! $isHrOrAdmin) {
            return ApiResponse::error('Tidak memiliki izin mengakses foto ini.', 403);
        }

        $metadata = (array) ($template->metadata ?? []);
        $photos = $metadata['photos'] ?? [];
        $target = null;
        foreach ($photos as $p) {
            if (($p['angle'] ?? '') === $angle) {
                $target = $p['path'] ?? null;
                break;
            }
        }

        if (! $target) {
            $fallback = "face_samples/{$template->user_id}/v{$template->version}/sample_0_{$angle}.jpg";
            if (\Illuminate\Support\Facades\Storage::disk('local')->exists($fallback)) {
                $target = $fallback;
            }
        }

        if (! $target || ! \Illuminate\Support\Facades\Storage::disk('local')->exists($target)) {
            return ApiResponse::error('Foto sampel wajah tidak ditemukan.', 404);
        }

        $fullPath = \Illuminate\Support\Facades\Storage::disk('local')->path($target);

        return response()->file($fullPath, [
            'Content-Type' => 'image/jpeg',
            'Cache-Control' => 'private, no-cache',
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function enrollmentPayload(FaceEnrollmentRequest $enrollment): array
    {
        return [
            'id' => $enrollment->id,
            'status' => $enrollment->status,
            'provider' => $enrollment->provider,
            'sample_count' => $enrollment->sample_count,
            'rejection_reason' => $enrollment->rejection_reason,
            'face_template_id' => $enrollment->face_template_id,
            'submitted_at' => $enrollment->submitted_at?->toIso8601String(),
            'processed_at' => $enrollment->processed_at?->toIso8601String(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function templatePayload(FaceTemplate $template): array
    {
        return [
            'id' => $template->id,
            'version' => $template->version,
            'status' => $template->status,
            'provider' => $template->provider,
            'enrolled_at' => $template->enrolled_at?->toIso8601String(),
            'revoked_at' => $template->revoked_at?->toIso8601String(),
            'deleted_at' => $template->deleted_at?->toIso8601String(),
        ];
    }
}
