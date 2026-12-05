<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tables that previously stored global rows now belong to a tenant.
     * `settings` keeps tenant_id NULL for platform-wide/legacy defaults that
     * every tenant may read, while writes create tenant-specific rows.
     *
     * @var array<int, string>
     */
    private array $tables = [
        'settings',
        'activity_logs',
        'register_sessions',
        'supplier_invoices',
    ];

    public function up(): void
    {
        foreach ($this->tables as $tableName) {
            if (! Schema::hasTable($tableName) || Schema::hasColumn($tableName, 'tenant_id')) {
                continue;
            }

            Schema::table($tableName, function (Blueprint $table) {
                $table->unsignedBigInteger('tenant_id')->nullable()->after('id');
                $table->index('tenant_id');
            });
        }

        $this->replaceSettingsUniqueKey();
        $this->backfillUserTenants();
        $this->backfillFromColumn('activity_logs', 'user_id', 'users');
        $this->backfillFromColumn('register_sessions', 'register_id', 'registers');
        $this->backfillFromColumn('supplier_invoices', 'purchase_order_id', 'purchase_orders');
    }

    public function down(): void
    {
        foreach ($this->tables as $tableName) {
            if (! Schema::hasTable($tableName) || ! Schema::hasColumn($tableName, 'tenant_id')) {
                continue;
            }

            Schema::table($tableName, function (Blueprint $table) {
                $table->dropIndex(['tenant_id']);
                $table->dropColumn('tenant_id');
            });
        }
    }

    /**
     * `settings.key` used to be globally unique. Tenants need the same key
     * with different values, so uniqueness becomes (tenant_id, key). NULL
     * tenant_id still represents platform defaults shared by every tenant.
     */
    private function replaceSettingsUniqueKey(): void
    {
        if (! Schema::hasTable('settings') || ! Schema::hasColumn('settings', 'key')) {
            return;
        }

        $indexes = collect(Schema::getIndexes('settings'))->pluck('name');

        if ($indexes->contains('settings_key_unique')) {
            Schema::table('settings', function (Blueprint $table) {
                $table->dropUnique('settings_key_unique');
            });
        }

        if (! $indexes->contains('settings_tenant_id_key_unique')) {
            Schema::table('settings', function (Blueprint $table) {
                $table->unique(['tenant_id', 'key']);
            });
        }
    }

    /**
     * Legacy owner accounts were created before users.tenant_id existed but
     * are already linked through tenants.owner_id.
     */
    private function backfillUserTenants(): void
    {
        if (! Schema::hasTable('users') || ! Schema::hasTable('tenants')
            || ! Schema::hasColumn('users', 'tenant_id') || ! Schema::hasColumn('tenants', 'owner_id')) {
            return;
        }

        DB::table('tenants')
            ->whereNotNull('owner_id')
            ->orderBy('id')
            ->select(['id', 'owner_id'])
            ->chunk(100, function ($tenants) {
                foreach ($tenants as $tenant) {
                    DB::table('users')
                        ->where('id', $tenant->owner_id)
                        ->whereNull('tenant_id')
                        ->update(['tenant_id' => $tenant->id]);
                }
            });
    }

    /**
     * Copy tenant_id from a parent row so old child records stay visible to
     * their original tenant instead of leaking into every tenant's list.
     */
    private function backfillFromColumn(string $table, string $foreignKey, string $parentTable): void
    {
        if (! Schema::hasTable($table) || ! Schema::hasColumn($table, 'tenant_id')
            || ! Schema::hasTable($parentTable) || ! Schema::hasColumn($parentTable, 'tenant_id')
            || ! Schema::hasColumn($table, $foreignKey)) {
            return;
        }

        DB::table($table)
            ->whereNull($table.'.tenant_id')
            ->whereNotNull($table.'.'.$foreignKey)
            ->join($parentTable, $parentTable.'.id', '=', $table.'.'.$foreignKey)
            ->whereNotNull($parentTable.'.tenant_id')
            ->select([$table.'.id as child_id', $parentTable.'.tenant_id as parent_tenant_id'])
            ->chunkById(200, function ($rows) use ($table) {
                foreach ($rows as $row) {
                    DB::table($table)->where('id', $row->child_id)->update(['tenant_id' => $row->parent_tenant_id]);
                }
            }, $table.'.id', 'child_id');
    }
};
