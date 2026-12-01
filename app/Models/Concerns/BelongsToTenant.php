<?php

namespace App\Models\Concerns;

use App\Support\TenantContext;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Isolates a model's rows to the current tenant.
 *
 * Models that also expose shared platform defaults (categories, units, taxes,
 * suppliers) set $tenantShared = true so rows with tenant_id NULL stay
 * readable by every tenant.
 */
trait BelongsToTenant
{
    public static function bootBelongsToTenant(): void
    {
        static::addGlobalScope('tenant', function (Builder $builder) {
            $tenantId = TenantContext::id();
            if ($tenantId === null) {
                return;
            }

            $model = $builder->getModel();
            $column = $model->getTable().'.tenant_id';

            if ($model::hasSharedTenantRows()) {
                $builder->where(function (Builder $query) use ($column, $tenantId) {
                    $query->where($column, $tenantId)->orWhereNull($column);
                });

                return;
            }

            $builder->where($column, $tenantId);
        });

        static::creating(function (Model $model) {
            if (! empty($model->getAttribute('tenant_id'))) {
                return;
            }

            $tenantId = TenantContext::id();
            if ($tenantId !== null) {
                $model->setAttribute('tenant_id', $tenantId);
            }
        });
    }

    public static function hasSharedTenantRows(): bool
    {
        return false;
    }

    /**
     * Ignore tenant isolation, e.g. for platform-wide reports or maintenance.
     */
    public static function withoutTenantScope(): Builder
    {
        return static::withoutGlobalScope('tenant');
    }
}
