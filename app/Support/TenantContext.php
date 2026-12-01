<?php

namespace App\Support;

use App\Models\User;

/**
 * Resolves the tenant that owns the current request.
 *
 * Super Admin works at platform level and has no tenant, so its queries stay
 * unscoped. Every other authenticated user only sees data of its own tenant.
 */
class TenantContext
{
    protected static int $bypassDepth = 0;

    public static function id(): ?int
    {
        if (self::$bypassDepth > 0) {
            return null;
        }

        if (! app()->bound('request') || ! auth()->hasUser()) {
            return null;
        }

        return self::forUser(auth()->user());
    }

    public static function forUser(?User $user): ?int
    {
        if ($user === null) {
            return null;
        }

        if (method_exists($user, 'hasRole') && $user->hasRole('Super Admin')) {
            return null;
        }

        return $user->tenant_id ? (int) $user->tenant_id : null;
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
        // Kept for callers that explicitly reset context between requests.
    }
}
