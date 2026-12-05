<?php

namespace App\Support;

use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Schema-aware access to the shared `settings` table.
 *
 * Production uses Laravel-style columns (key, value, group, type, label,
 * description, is_public), while Java/desktop installs use
 * (setting_key, setting_value, setting_group). All reads return normalized
 * ['id', 'key', 'value', 'group'] rows so callers never touch a missing column.
 *
 * Settings are tenant-owned: rows written by a tenant keep its tenant_id and
 * override platform defaults (tenant_id NULL) with the same key. Tenants only
 * ever read their own rows plus those shared defaults.
 */
class SettingsStore
{
    protected static ?string $mode = null;

    /**
     * Detect schema: 'laravel', 'java', or null when table is missing.
     */
    public static function mode(): ?string
    {
        if (self::$mode !== null) {
            return self::$mode;
        }

        if (! Schema::hasTable('settings')) {
            return self::$mode = null;
        }

        if (Schema::hasColumn('settings', 'key')) {
            return self::$mode = 'laravel';
        }

        if (Schema::hasColumn('settings', 'setting_key')) {
            return self::$mode = 'java';
        }

        return self::$mode = null;
    }

    public static function resetMode(): void
    {
        self::$mode = null;
    }

    /**
     * All settings visible to the current tenant, normalized to
     * ['id', 'key', 'value', 'group']. Duplicate keys keep the tenant value.
     *
     * @return array<int, array{id: mixed, key: string, value: ?string, group: ?string}>
     */
    public static function all(): array
    {
        if (self::mode() === 'java') {
            return DB::table('settings')->whereNotNull('setting_key')->orderBy('id')
                ->get(['id', 'setting_key', 'setting_value', 'setting_group'])
                ->map(fn ($s) => ['id' => $s->id, 'key' => $s->setting_key, 'value' => $s->setting_value, 'group' => $s->setting_group])
                ->all();
        }

        if (self::mode() !== 'laravel') {
            return [];
        }

        $query = self::visibleQuery();
        if (self::hasTenantColumn()) {
            $query->orderByRaw('tenant_id is null desc');
        }

        $rows = $query
            ->orderBy('id')
            ->get(['id', 'key', 'value', 'group'])
            ->map(fn ($s) => ['id' => $s->id, 'key' => $s->key, 'value' => $s->value, 'group' => $s->group]);

        // Keep the last row per key: tenant-specific rows are listed after the
        // shared platform defaults and therefore win.
        $effective = [];
        foreach ($rows as $row) {
            $effective[$row['key']] = $row;
        }

        return array_values($effective);
    }

    /**
     * Key => value map (for POS/printer/store settings).
     */
    public static function map(): array
    {
        $map = [];
        foreach (self::all() as $row) {
            $map[$row['key']] = $row['value'];
        }

        return $map;
    }

    public static function get(string $key, $default = null)
    {
        $map = self::map();

        return $map[$key] ?? $default;
    }

    public static function getGroup(string $group): array
    {
        return collect(self::all())->where('group', $group)->mapWithKeys(fn ($r) => [$r['key'] => $r['value']])->all();
    }

    public static function getPublic(): array
    {
        if (self::mode() !== 'laravel' || ! Schema::hasColumn('settings', 'is_public')) {
            $public = [];
        } else {
            $query = self::visibleQuery()->where('is_public', true);
            if (self::hasTenantColumn()) {
                $query->orderByRaw('tenant_id is null desc');
            }

            $public = $query
                ->orderBy('id')
                ->get(['key', 'value'])
                ->mapWithKeys(fn ($s) => [$s->key => $s->value])->all();
        }

        // Gate fitur POS selalu ikut terkirim ke client (aman: hanya flag boolean)
        $public['product.pos.custom.price.enabled'] ??= self::get('product.pos.custom.price.enabled', 'false');
        $public['pos.editPrice.autoUpdate.enabled'] ??= self::get('pos.editPrice.autoUpdate.enabled', 'true');

        // Pengaturan klien non-sensitif yang mungkin tersimpan sebelum kolom
        // is_public diisi (legacy web form / seed lama).
        foreach (self::all() as $row) {
            $key = $row['key'] ?? null;
            if ($key !== null && self::isClientFacingKey($key) && ! isset($public[$key])) {
                $public[$key] = $row['value'] ?? '';
            }
        }

        return $public;
    }

    /**
     * Keys that are safe to expose to public/client clients and may be written
     * from the mobile/desktop POS without the settings management permission.
     */
    public static function isClientFacingKey(string $key): bool
    {
        return (bool) preg_match('/^(printer|store|receipt|pos|product\.pos)\./', $key);
    }

    /**
     * Update-or-insert a single key without ever touching a missing column.
     * Tenant users always write their own row, never the shared default.
     */
    public static function set(string $key, $value, string $group = 'general'): bool
    {
        $value = is_array($value) || is_object($value) ? json_encode($value) : (string) ($value ?? '');

        if (self::mode() === 'laravel') {
            $hasTenant = self::hasTenantColumn();
            $tenantId = $hasTenant ? TenantContext::id() : null;

            $query = DB::table('settings')->where('key', $key);
            if ($hasTenant) {
                $tenantId === null
                    ? $query->whereNull('tenant_id')
                    : $query->where('tenant_id', $tenantId);
            }

            $row = ['value' => $value, 'group' => $group];
            if (Schema::hasColumn('settings', 'updated_at')) {
                $row['updated_at'] = now();
            }
            // Client-facing settings (printer/store/receipt/POS flags) must be
            // readable via GET /v1/settings/public on first write.
            if (Schema::hasColumn('settings', 'is_public') && self::isClientFacingKey($key)) {
                $row['is_public'] = true;
            }

            if ($query->exists()) {
                $query->update($row);
            } else {
                $row['key'] = $key;
                if ($hasTenant) {
                    $row['tenant_id'] = $tenantId;
                }
                if (Schema::hasColumn('settings', 'created_at')) {
                    $row['created_at'] = now();
                }
                DB::table('settings')->insert($row);
            }

            return true;
        }

        if (self::mode() === 'java') {
            $exists = DB::table('settings')->where('setting_key', $key)->exists();
            $row = ['setting_value' => $value, 'setting_group' => $group];
            if (Schema::hasColumn('settings', 'updated_at')) {
                $row['updated_at'] = now();
            }
            if ($exists) {
                DB::table('settings')->where('setting_key', $key)->update($row);
            } else {
                $row['setting_key'] = $key;
                DB::table('settings')->insert($row);
            }

            return true;
        }

        return false;
    }

    public static function paginate(int $perPage = 50): LengthAwarePaginator
    {
        $all = collect(self::all());

        $page = max(1, (int) request()->integer('page', 1));

        return new LengthAwarePaginator(
            $all->forPage($page, $perPage)->values(),
            $all->count(),
            $perPage,
            $page,
            ['path' => request()->url(), 'query' => request()->query()]
        );
    }

    private static function hasTenantColumn(): bool
    {
        return self::mode() === 'laravel' && Schema::hasColumn('settings', 'tenant_id');
    }

    /**
     * Query restricted to the current tenant plus shared platform defaults.
     */
    private static function visibleQuery()
    {
        $query = DB::table('settings');

        if (! self::hasTenantColumn()) {
            return $query;
        }

        $tenantId = TenantContext::id();

        if ($tenantId === null) {
            return $query->whereNull('tenant_id');
        }

        return $query->where(function ($builder) use ($tenantId) {
            $builder->where('tenant_id', $tenantId)->orWhereNull('tenant_id');
        });
    }
}
