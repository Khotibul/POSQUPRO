<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tables that hold tenant-owned business data. Every row belongs to one
     * tenant; legacy rows keep tenant_id NULL and are treated as shared
     * defaults (reference data) or platform data.
     *
     * @var array<int, string>
     */
    private array $tables = [
        'categories',
        'unit_quantities',
        'taxes',
        'suppliers',
        'payments',
        'expenses',
        'inventory_histories',
        'parked_transactions',
        'registers',
        'purchase_orders',
        'stock_counts',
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
};
