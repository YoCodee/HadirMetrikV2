<?php

namespace App\Modules\Requests\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Requests\Application\Exceptions\RequestForbidden;
use App\Modules\Requests\Application\Exceptions\RequestNotFound;
use App\Modules\Requests\Application\Support\RequestAccess;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestAttachment;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

final class RequestAttachmentController extends Controller
{
    public function __construct(
        private readonly RequestAccess $access,
    ) {}

    public function store(Request $request, int $id): ApiResponse
    {
        $validated = $request->validate([
            'file' => ['required', 'file', 'mimes:jpg,jpeg,png,pdf,docx', 'max:10240'],
            'kind' => ['required', 'string', 'in:doctor_note,assignment_letter,other'],
        ]);

        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        /** @var AdministrativeRequest|null $adminRequest */
        $adminRequest = AdministrativeRequest::query()->find($id);
        if ($adminRequest === null || ! $this->access->canView($userId, $role, $adminRequest)) {
            throw new RequestNotFound('Pengajuan tidak ditemukan.');
        }

        $employeeId = $this->access->employeeIdFor($userId);
        if (! $this->access->isHr($role) && $adminRequest->employee_id !== $employeeId) {
            throw new RequestForbidden('Hanya pemilik pengajuan yang dapat mengunggah berkas.');
        }

        $file = $request->file('file');
        $ext = $file->getClientOriginalExtension() ?: 'bin';
        $name = Str::uuid()->toString().'.'.$ext;
        $objectKey = $file->storeAs('requests/'.$adminRequest->id, $name, 'local');

        $attachment = RequestAttachment::query()->create([
            'administrative_request_id' => $adminRequest->id,
            'kind' => $validated['kind'],
            'storage_disk' => 'local',
            'object_key' => $objectKey,
            'original_name' => $file->getClientOriginalName(),
            'mime_type' => $file->getMimeType() ?? 'application/octet-stream',
            'size_bytes' => $file->getSize(),
            'sha256' => hash_file('sha256', $file->getRealPath()) ?: str_repeat('0', 64),
            'uploaded_by' => $userId,
        ]);

        return ApiResponse::success([
            'attachment' => [
                'id' => $attachment->id,
                'kind' => $attachment->kind,
                'original_name' => $attachment->original_name,
                'mime_type' => $attachment->mime_type,
                'size_bytes' => $attachment->size_bytes,
                'download_url' => route('api.v1.requests.attachments.download', ['attachment' => $attachment->id], false),
            ],
        ], 'Lampiran berhasil diunggah.', 201);
    }

    public function download(Request $request, int $attachmentId): mixed
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        /** @var RequestAttachment|null $attachment */
        $attachment = RequestAttachment::query()->with('request')->find($attachmentId);
        if ($attachment === null) {
            return ApiResponse::error('Lampiran tidak ditemukan.', 404);
        }

        if (! $this->access->canView($userId, $role, $attachment->request)) {
            return ApiResponse::error('Lampiran tidak ditemukan.', 404);
        }

        if (! Storage::disk($attachment->storage_disk)->exists($attachment->object_key)) {
            return ApiResponse::error('Berkas tidak ditemukan pada disk.', 404);
        }

        return Storage::disk($attachment->storage_disk)->download(
            $attachment->object_key,
            $attachment->original_name,
            ['Content-Type' => $attachment->mime_type],
        );
    }
}
