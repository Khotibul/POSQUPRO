<?php

namespace Database\Seeders;

use App\Models\Tenant;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Spatie\Permission\Models\Permission;
use Spatie\Permission\Models\Role;
use Spatie\Permission\PermissionRegistrar;

class RolePermissionSeeder extends Seeder
{
    /**
     * Tenant roles and the permissions they receive.
     *
     * @var array<string, array<int, string>>
     */
    private array $tenantRoles = [
        'Owner' => [
            'users.view', 'users.create', 'users.edit', 'users.delete',
            'customers.view', 'customers.create', 'customers.edit', 'customers.delete',
            'suppliers.view', 'suppliers.create', 'suppliers.edit', 'suppliers.delete',
            'categories.view', 'categories.manage',
            'unit-quantities.view', 'unit-quantities.manage',
            'taxes.view', 'taxes.manage',
            'products.view', 'products.create', 'products.edit', 'products.delete',
            'inventory.view', 'inventory.manage',
            'transactions.view', 'transactions.create', 'transactions.delete',
            'payments.view', 'payments.manage',
            'reports.view', 'finance.view',
            'expenses.view', 'expenses.create', 'expenses.edit', 'expenses.delete',
            'pos.access', 'settings.view', 'settings.manage',
            'billing.view', 'billing.manage',
        ],
        'Admin' => [
            'users.view', 'users.create', 'users.edit', 'users.delete',
            'customers.view', 'customers.create', 'customers.edit', 'customers.delete',
            'suppliers.view', 'suppliers.create', 'suppliers.edit', 'suppliers.delete',
            'categories.view', 'categories.manage',
            'unit-quantities.view', 'unit-quantities.manage',
            'taxes.view', 'taxes.manage',
            'products.view', 'products.create', 'products.edit', 'products.delete',
            'inventory.view', 'inventory.manage',
            'transactions.view', 'transactions.create', 'transactions.delete',
            'payments.view', 'payments.manage',
            'reports.view', 'finance.view',
            'expenses.view', 'expenses.create', 'expenses.edit', 'expenses.delete',
            'pos.access', 'settings.view', 'settings.manage',
            'billing.view',
        ],
        'Warehouse Manager' => [
            'users.view',
            'customers.view',
            'suppliers.view', 'suppliers.create', 'suppliers.edit',
            'categories.view', 'categories.manage',
            'unit-quantities.view', 'unit-quantities.manage',
            'taxes.view',
            'products.view', 'products.create', 'products.edit',
            'inventory.view', 'inventory.manage',
            'transactions.view',
            'reports.view',
        ],
        'Cashier' => [
            'pos.access',
            'products.view',
            'categories.view',
            'unit-quantities.view',
            'taxes.view',
            'customers.view', 'customers.create',
            'transactions.view', 'transactions.create',
            'payments.view',
        ],
        'Finance' => [
            'customers.view',
            'suppliers.view',
            'products.view',
            'transactions.view',
            'payments.view', 'payments.manage',
            'reports.view', 'finance.view',
            'expenses.view', 'expenses.create', 'expenses.edit',
        ],
    ];

    public function run(): void
    {
        app(PermissionRegistrar::class)->forgetCachedPermissions();

        $permissions = [
            'users.view', 'users.create', 'users.edit', 'users.delete',
            'customers.view', 'customers.create', 'customers.edit', 'customers.delete',
            'suppliers.view', 'suppliers.create', 'suppliers.edit', 'suppliers.delete',
            'categories.view', 'categories.manage',
            'unit-quantities.view', 'unit-quantities.manage',
            'taxes.view', 'taxes.manage',
            'products.view', 'products.create', 'products.edit', 'products.delete',
            'inventory.view', 'inventory.manage',
            'transactions.view', 'transactions.create', 'transactions.delete',
            'payments.view', 'payments.manage',
            'reports.view', 'finance.view',
            'expenses.view', 'expenses.create', 'expenses.edit', 'expenses.delete',
            'pos.access', 'settings.view', 'settings.manage',
            // Platform / SaaS permissions — never granted to tenant roles.
            'tenants.view', 'tenants.create', 'tenants.edit', 'tenants.delete', 'tenants.manage',
            'plans.view', 'plans.manage',
            'invoices.view', 'invoices.create', 'invoices.manage',
            'billing.view', 'billing.manage',
            'saas.view',
        ];

        foreach ($permissions as $permission) {
            Permission::firstOrCreate(['name' => $permission, 'guard_name' => 'web']);
        }

        $superAdmin = Role::firstOrCreate(['name' => 'Super Admin', 'guard_name' => 'web']);
        $superAdmin->syncPermissions([
            'tenants.view', 'tenants.create', 'tenants.edit', 'tenants.delete', 'tenants.manage',
            'plans.view', 'plans.manage',
            'invoices.view', 'invoices.create', 'invoices.manage',
            'billing.view', 'billing.manage',
            'saas.view',
        ]);

        foreach ($this->tenantRoles as $roleName => $rolePermissions) {
            $role = Role::firstOrCreate(['name' => $roleName, 'guard_name' => 'web']);
            $role->syncPermissions($rolePermissions);
        }

        // Existing tenant owners were created as generic Admin before tenant
        // roles existed. Promote them to the Owner role of their own tenant.
        Tenant::with('owner')->whereNotNull('owner_id')->get()->each(function (Tenant $tenant) {
            $owner = $tenant->owner;
            if ($owner === null || $owner->hasRole('Super Admin') || $owner->tenant_id !== $tenant->id) {
                return;
            }

            $owner->forceFill(['role' => 'OWNER'])->save();
            $owner->syncRoles(['Owner']);
        });

        // Create default users for every role. Tenant roles intentionally have
        // no tenant_id here, so seed logins behave as shared demo accounts.
        $this->createUser('Super Admin', 'superadmin@posqupro.test', 'password', 'Super Admin');
        $this->createUser('Owner Demo', 'owner@posqupro.test', 'password', 'Owner');
        $this->createUser('Admin', 'admin@posqupro.test', 'password', 'Admin');
        $this->createUser('Manager', 'warehouse@posqupro.test', 'password', 'Warehouse Manager');
        $this->createUser('Cashier', 'cashier@posqupro.test', 'password', 'Cashier');
        $this->createUser('Finance', 'finance@posqupro.test', 'password', 'Finance');
    }

    private function createUser(string $name, string $email, string $password, string $role): void
    {
        $hashed = Hash::make($password);
        $javaRole = self::javaRole($role);

        $existing = User::where('email', $email)->first();
        if ($existing) {
            $updates = array_filter([
                'password_hash' => $hashed,
                'branch_id' => $existing->branch_id ?? 1,
                'role' => $existing->role ?? $javaRole,
                'active' => 1,
            ]);
            if (Schema::hasColumn('users', 'is_active')) {
                $updates['is_active'] = 1;
            }
            if (Schema::hasColumn('users', 'password') && empty($existing->password)) {
                $updates['password'] = $hashed;
            }
            // Akun demo/seeded adalah akun internal yang sudah dipercaya.
            if (Schema::hasColumn('users', 'email_verified_at')) {
                $updates['email_verified_at'] = $existing->email_verified_at ?? now();
            }
            DB::table('users')->where('id', $existing->id)->update($updates);
            $existing->syncRoles([$role]);

            return;
        }

        $createData = [
            'name' => $name,
            'email' => $email,
            'password' => $password,
            'password_hash' => $hashed,
            'branch_id' => 1,
            'role' => $javaRole,
            'active' => 1,
        ];
        if (Schema::hasColumn('users', 'is_active')) {
            $createData['is_active'] = true;
        }
        if (Schema::hasColumn('users', 'email_verified_at')) {
            $createData['email_verified_at'] = now();
        }
        if (! Schema::hasColumn('users', 'password')) {
            unset($createData['password']);
        }
        $user = User::create($createData);
        $user->syncRoles([$role]);
    }

    /**
     * Map a tenant role to the Java enum stored in users.role (desktop app).
     */
    public static function javaRole(string $role): string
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
