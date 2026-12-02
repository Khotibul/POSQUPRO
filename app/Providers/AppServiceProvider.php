<?php

namespace App\Providers;

use App\Models\User;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // Super Admin mengelola platform, bukan satu tenant. Beri akses ke
        // seluruh permission (pengaturan, pengeluaran, dll.) tanpa perlu
        // menambahkan permission tenant ke role-nya. Halaman SaaS tetap
        // dijaga middleware role:Super Admin.
        Gate::before(function (User $user, string $ability): ?bool {
            return $user->hasRole('Super Admin') ? true : null;
        });
    }
}
