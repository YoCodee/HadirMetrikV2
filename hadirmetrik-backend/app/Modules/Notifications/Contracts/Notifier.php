<?php

namespace App\Modules\Notifications\Contracts;

/**
 * Cross-module entry point for in-app notifications. Other modules depend on
 * this contract only; storage stays private to the Notifications module.
 */
interface Notifier
{
    public const ABSENSI = 'absensi';
    public const TUGAS = 'tugas';
    public const SURAT = 'surat';
    public const GAJI = 'gaji';
    public const SISTEM = 'sistem';

    /**
     * @param  array<string, mixed>  $data
     */
    public function notify(int $userId, string $category, string $title, ?string $body = null, array $data = []): void;

    /**
     * Notify all HR and Admin users.
     *
     * @param  array<string, mixed>  $data
     */
    public function notifyHr(string $category, string $title, ?string $body = null, array $data = []): void;
}
