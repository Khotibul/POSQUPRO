<?php

namespace App\Services;

use App\Models\User;
use Illuminate\Support\Facades\Schema;
use Spatie\Permission\Models\Role;

/**
 * Keeps the Spatie role of a user in sync with the Java `users.role` column.
 *
 * Legacy desktop accounts predate the RBAC tables. On login they get their
 * matching tenant role instead of being locked out or falling back to admin.
 */
class UserRoleService
{
    /**
     * Ensure the user has at least one Spatie role.
     */
    public function sync(User $user): void
    {
        if (! Schema::hasTable('roles') || $user->getRoleNames()->isNotEmpty()) {
            return;
        }

        $role = $this->roleFromJavaRole($user->role ?? null);
        if ($role !== null && Role::where('name', $role)->where('guard_name', 'web')->exists()) {
            $user->syncRoles([$role]);
        }
    }

    public function roleFromJavaRole(?string $javaRole): ?string
    {
        return match (strtoupper(trim((string) $javaRole))) {
            'OWNER' => 'Owner',
            'ADMIN' => 'Admin',
            'MANAGER' => 'Warehouse Manager',
            'CASHIER' => 'Cashier',
            'FINANCE' => 'Finance',
            default => null,
        };
    }

    public function javaRoleFromRole(?string $role): string
    {
        return match ($role) {
            'Owner', 'Super Admin' => 'OWNER',
            'Admin', 'Finance' => 'ADMIN',
            'Warehouse Manager' => 'MANAGER',
            'Cashier' => 'CASHIER',
            default => 'CASHIER',
        };
    }
}
