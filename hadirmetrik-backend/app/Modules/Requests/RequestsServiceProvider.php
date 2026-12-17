<?php

namespace App\Modules\Requests;

use App\Modules\Requests\Application\Support\RequestAccess;
use App\Modules\Requests\Http\Presenters\RequestPresenter;
use Illuminate\Support\ServiceProvider;

class RequestsServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->bind(RequestAccess::class, RequestAccess::class);
        $this->app->bind(RequestPresenter::class, RequestPresenter::class);
    }
}
