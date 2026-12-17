<?php

namespace App\Modules\Notifications;

use App\Modules\Notifications\Contracts\Notifier;
use App\Modules\Notifications\Infrastructure\DatabaseNotifier;
use Illuminate\Support\ServiceProvider;

class NotificationsServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(Notifier::class, DatabaseNotifier::class);
    }
}
