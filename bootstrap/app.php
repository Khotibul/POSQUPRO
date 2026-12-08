<?php

use App\Http\Middleware\EnsurePlanFeature;
use App\Http\Middleware\EnsureTenantSubscription;
use App\Http\Middleware\HandleInertiaApiResponses;
use App\Http\Middleware\HandleInertiaRequests;
use App\Http\Middleware\TenantPlanMiddleware;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Spatie\Permission\Middleware\PermissionMiddleware;
use Spatie\Permission\Middleware\RoleMiddleware;
use Spatie\Permission\Middleware\RoleOrPermissionMiddleware;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        // Browser memakai sesi login yang sama untuk rute /api/v1 melalui Inertia,
        // sedangkan aplikasi mobile tetap memakai Bearer token (stateless).
        $middleware->statefulApi();
        $middleware->api(append: [
            HandleInertiaApiResponses::class,
        ]);
        $middleware->web(append: [
            HandleInertiaRequests::class,
            TenantPlanMiddleware::class,
            EnsureTenantSubscription::class,
        ]);
        $middleware->alias([
            'role' => RoleMiddleware::class,
            'permission' => PermissionMiddleware::class,
            'role_or_permission' => RoleOrPermissionMiddleware::class,
            'subscription.active' => EnsureTenantSubscription::class,
            'plan.feature' => EnsurePlanFeature::class,
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );
    })->create();
