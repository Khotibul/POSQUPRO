<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Warehouse extends Model
{
    use BelongsToTenant, HasFactory;

    protected $fillable = ['branch_id', 'code', 'name', 'phone', 'address', 'active'];

    protected $casts = ['active' => 'boolean'];

    protected $table = 'warehouses';

    public function branch(): BelongsTo
    {
        return $this->belongsTo(Branch::class);
    }
}
