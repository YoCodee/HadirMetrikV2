<?php

namespace App\Modules\Payroll;

use App\Modules\Payroll\Application\Support\PayrollAccess;
use App\Modules\Payroll\Http\Presenters\SalaryPresenter;
use Illuminate\Support\ServiceProvider;

class PayrollServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->bind(PayrollAccess::class, PayrollAccess::class);
        $this->app->bind(SalaryPresenter::class, SalaryPresenter::class);
    }
}
