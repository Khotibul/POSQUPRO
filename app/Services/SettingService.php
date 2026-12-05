<?php

namespace App\Services;

use App\Support\SettingsStore;
use App\Support\TenantContext;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

class SettingService
{
    public function get(string $key, $default = null)
    {
        return Cache::remember($this->cacheKey($key), 3600, fn () => SettingsStore::get($key, $default));
    }

    public function set(string $key, $value, string $type = 'string', string $group = 'general', ?string $label = null, ?string $description = null): bool
    {
        // Extra metadata (type/label/description) only exists on Laravel-style schema
        if (SettingsStore::mode() === 'laravel') {
            $row = ['value' => is_array($value) || is_object($value) ? json_encode($value) : (string) ($value ?? '')];
            if (Schema::hasColumn('settings', 'type')) {
                $row['type'] = $type;
            }
            if ($label !== null && Schema::hasColumn('settings', 'label')) {
                $row['label'] = $label;
            }
            if ($description !== null && Schema::hasColumn('settings', 'description')) {
                $row['description'] = $description;
            }
            if (Schema::hasColumn('settings', 'updated_at')) {
                $row['updated_at'] = now();
            }

            $hasTenant = Schema::hasColumn('settings', 'tenant_id');
            $tenantId = $hasTenant ? TenantContext::id() : null;
            if (SettingsStore::isClientFacingKey($key) && Schema::hasColumn('settings', 'is_public')) {
                $row['is_public'] = true;
            }

            $query = DB::table('settings')->where('key', $key);
            if ($hasTenant) {
                $tenantId === null
                    ? $query->whereNull('tenant_id')
                    : $query->where('tenant_id', $tenantId);
            }

            if ($query->exists()) {
                $query->update($row);
            } else {
                $row['key'] = $key;
                $row['group'] = $group;
                if ($hasTenant) {
                    $row['tenant_id'] = $tenantId;
                }
                if (Schema::hasColumn('settings', 'created_at')) {
                    $row['created_at'] = now();
                }
                DB::table('settings')->insert($row);
            }
        } else {
            SettingsStore::set($key, $value, $group);
        }
        Cache::forget($this->cacheKey($key));

        return true;
    }

    private function cacheKey(string $key): string
    {
        return 'setting.'.(TenantContext::id() ?? 'platform').'.'.$key;
    }

    public function getGroup(string $group): array
    {
        return SettingsStore::getGroup($group);
    }

    public function getPublic(): array
    {
        return SettingsStore::getPublic();
    }
}
