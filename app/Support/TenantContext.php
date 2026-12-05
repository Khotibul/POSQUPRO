<?php

namespace App\Support;

use App\Models\Tenant;
use App\Models\User;
use Illuminate\Support\Facades\Schema;

/**
 * Resolves the tenant that owns the current request.
 *
 * Super Admin works at platform level and has no tenant, so its queries stay
 * unscoped. Every other authenticated user only sees data of its own tenant.
 */
class TenantContext
{
    protected static int $bypassDepth = 0;

    /**
     * Cache per instance request, bukan sekadar per id: user id yang sama bisa
     * dipakai ulang oleh proses lain (mis. test/worker) dengan tenant berbeda.
     *
     * @var array<string, int|null>
     */
    protected static array $resolved = [];

    public static function id(): ?int
    {
        if (self::$bypassDepth > 0) {
            return null;
        }

        if (! app()->bound('request')) {
            return null;
        }

        $user = auth()->hasUser() ? auth()->user() : request()->user();

        return self::forUser($user);
    }

    public static function forUser(?User $user): ?int
    {
        if ($user === null) {
            return null;
        }

        if (method_exists($user, 'hasRole') && $user->hasRole('Super Admin')) {
            return null;
        }

        if ($user->tenant_id) {
            return (int) $user->tenant_id;
        }

        // Akun lama (dibuat sebelum kolom tenant_id ada) tetap harus terkunci
        // ke tenant-nya. Resolusi hanya sekali per request agar tidak menjadi
        // query tambahan pada setiap query Eloquent.
        $cacheKey = $user->id.':'.spl_object_id($user);
        if (array_key_exists($cacheKey, self::$resolved)) {
            return self::$resolved[$cacheKey];
        }

        $tenantId = self::resolveLegacyTenant($user);

        if ($tenantId !== null && Schema::hasColumn('users', 'tenant_id')) {
            // Simpan agar request dan platform lain memakai tenant yang sama.
            $user->forceFill(['tenant_id' => $tenantId])->saveQuietly();
        }

        return self::$resolved[$cacheKey] = $tenantId;
    }

    private static function resolveLegacyTenant(User $user): ?int
    {
        if (! Schema::hasTable('tenants')) {
            return null;
        }

        if (Schema::hasColumn('tenants', 'owner_id')) {
            $tenantId = Tenant::query()->where('owner_id', $user->id)->value('id');
            if ($tenantId !== null) {
                return (int) $tenantId;
            }
        }

        if ($user->email) {
            $tenantId = Tenant::query()->where('email', $user->email)->value('id');
            if ($tenantId !== null) {
                return (int) $tenantId;
            }
        }

        return null;
    }

    /**
     * Run a callback without tenant filtering (platform/seed operations).
     *
     * @template TReturn
     *
     * @param  callable(): TReturn  $callback
     * @return TReturn
     */
    public static function bypass(callable $callback)
    {
        self::$bypassDepth++;

        try {
            return $callback();
        } finally {
            self::$bypassDepth--;
        }
    }

    public static function forget(): void
    {
        self::$resolved = [];
    }
}
