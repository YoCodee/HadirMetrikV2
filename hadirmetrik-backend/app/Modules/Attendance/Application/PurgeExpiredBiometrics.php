<?php

namespace App\Modules\Attendance\Application;

use App\Modules\Attendance\Infrastructure\Models\FaceTemplate;
use App\Modules\Audit\Contracts\AuditLogger;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Storage;

/**
 * UU PDP (UU No. 27 Tahun 2022) biometric & attendance photo retention housekeeping.
 *
 * Purges stored biometric sample photos and embeddings from revoked/deleted
 * face templates past the configured retention window, and removes aged
 * clock-in/clock-out photos from local private storage.
 */
class PurgeExpiredBiometrics
{
    public function __construct(
        private readonly AuditLogger $audit,
    ) {}

    /**
     * @return array{templates_purged: int, template_files_deleted: int, attendance_photos_deleted: int}
     */
    public function execute(?int $biometricRetentionDays = null, ?int $attendancePhotoRetentionDays = null, bool $dryRun = false): array
    {
        $bioDays = $biometricRetentionDays ?? (int) env('DATA_RETENTION_BIOMETRIC_DAYS', 30);
        $photoDays = $attendancePhotoRetentionDays ?? (int) env('DATA_RETENTION_ATTENDANCE_PHOTO_DAYS', 90);

        $bioCutoff = now()->subDays(max(0, $bioDays));
        $photoCutoffTs = now()->subDays(max(0, $photoDays))->getTimestamp();

        $templatesPurged = 0;
        $templateFilesDeleted = 0;

        $expiredTemplates = FaceTemplate::query()
            ->whereIn('status', [FaceTemplate::STATUS_REVOKED, FaceTemplate::STATUS_DELETED])
            ->where(function ($q) use ($bioCutoff): void {
                $q->where('revoked_at', '<=', $bioCutoff)
                    ->orWhere('deleted_at', '<=', $bioCutoff)
                    ->orWhere(function ($sub) use ($bioCutoff): void {
                        $sub->whereNull('revoked_at')
                            ->whereNull('deleted_at')
                            ->where('updated_at', '<=', $bioCutoff);
                    });
            })
            ->get();

        foreach ($expiredTemplates as $template) {
            $meta = is_array($template->metadata) ? $template->metadata : [];
            if (! empty($meta['purged_at'])) {
                continue;
            }

            $photos = is_array($meta['photos'] ?? null) ? $meta['photos'] : [];
            foreach ($photos as $p) {
                $rel = is_array($p) ? ($p['path'] ?? null) : null;
                if (! $rel) {
                    continue;
                }
                if (! $dryRun) {
                    if (Storage::disk('local')->exists($rel)) {
                        Storage::disk('local')->delete($rel);
                        $templateFilesDeleted++;
                    } else {
                        foreach ([storage_path('app/private/'.$rel), storage_path('app/'.$rel)] as $abs) {
                            if (file_exists($abs)) {
                                @unlink($abs);
                                $templateFilesDeleted++;
                                break;
                            }
                        }
                    }
                } else {
                    $templateFilesDeleted++;
                }
            }

            if (! $dryRun) {
                unset($meta['photos'], $meta['embeddings']);
                $meta['purged_at'] = now()->toIso8601String();
                $template->metadata = $meta;
                $template->status = FaceTemplate::STATUS_DELETED;
                $template->deleted_at ??= now();
                $template->save();
            }
            $templatesPurged++;
        }

        $attendancePhotosDeleted = 0;
        foreach ([storage_path('app/private/attendance_photos'), storage_path('app/attendance_photos')] as $dir) {
            if (! is_dir($dir)) {
                continue;
            }
            foreach (File::allFiles($dir) as $file) {
                if ($file->getMTime() <= $photoCutoffTs) {
                    if (! $dryRun) {
                        @unlink($file->getPathname());
                    }
                    $attendancePhotosDeleted++;
                }
            }
        }

        $summary = [
            'templates_purged' => $templatesPurged,
            'template_files_deleted' => $templateFilesDeleted,
            'attendance_photos_deleted' => $attendancePhotosDeleted,
            'dry_run' => $dryRun,
        ];

        if (! $dryRun && ($templatesPurged > 0 || $attendancePhotosDeleted > 0)) {
            try {
                $this->audit->log(
                    entityType: 'biometric_retention',
                    entityId: '0',
                    action: 'biometrics.purged',
                    beforeSnapshot: null,
                    afterSnapshot: $summary,
                    reason: "Scheduled UU PDP retention purge (bio={$bioDays}d, photos={$photoDays}d)",
                    actorUserId: null,
                    ipAddress: null,
                    userAgent: 'artisan:hadirmetrik:purge-biometrics',
                );
            } catch (\Throwable) {
            }
        }

        return $summary;
    }
}
