<?php

namespace Tests\Feature;

use App\Models\Product;
use App\Models\Tenant;
use App\Models\User;
use App\Services\TenantOwnerService;
use Database\Seeders\RolePermissionSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class TenantIsolationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(RolePermissionSeeder::class);
    }

    private function tenantWithOwner(string $name, string $email): array
    {
        $tenant = Tenant::create(['name' => $name, 'status' => 'active']);
        [$owner] = app(TenantOwnerService::class)->create($tenant, [
            'name' => $name.' Owner',
            'email' => $email,
            'password' => 'password123',
        ]);

        return [$tenant, $owner];
    }

    public function test_tenant_only_sees_its_own_products(): void
    {
        [$tenantA, $ownerA] = $this->tenantWithOwner('Tenant A', 'owner.a@test.local');
        [$tenantB] = $this->tenantWithOwner('Tenant B', 'owner.b@test.local');

        $productA = Product::create(['tenant_id' => $tenantA->id, 'name' => 'Produk A', 'sku' => 'A-1', 'type' => 'finished_goods', 'cost_price' => 10, 'selling_price' => 20, 'stock' => 5]);
        Product::create(['tenant_id' => $tenantB->id, 'name' => 'Produk B', 'sku' => 'B-1', 'type' => 'finished_goods', 'cost_price' => 10, 'selling_price' => 20, 'stock' => 5]);

        $this->actingAs($ownerA);

        $this->assertSame([$productA->id], Product::pluck('id')->all());
        $this->assertSame(1, Product::count());
    }

    public function test_super_admin_has_platform_access_but_tenant_owner_does_not(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant C', 'owner.c@test.local');
        $superAdmin = User::where('email', 'superadmin@posqupro.test')->firstOrFail();

        $this->assertTrue($owner->hasRole('Owner'));
        $this->assertTrue($owner->hasPermissionTo('products.create'));
        $this->assertFalse($owner->hasPermissionTo('tenants.view'));
        $this->assertFalse($owner->hasRole('Super Admin'));

        $this->assertTrue($superAdmin->hasRole('Super Admin'));
        $this->assertTrue($superAdmin->hasPermissionTo('tenants.manage'));
        $this->assertFalse($superAdmin->hasPermissionTo('products.create'));

        $this->actingAs($owner)
            ->getJson('/api/v1/tenants')
            ->assertForbidden();
    }

    public function test_tenant_owner_can_login_to_mobile_api(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant D', 'owner.d@test.local');

        $response = $this->postJson('/api/v1/login', [
            'email' => $owner->email,
            'password' => 'password123',
        ])
            ->assertOk()
            ->assertJsonPath('user.role', 'OWNER')
            ->assertJsonPath('user.roles.0', 'Owner');

        // Desktop memakai daftar permission ini untuk menyembunyikan menu.
        $this->assertContains('pos.access', $response->json('user.permissions'));
        $this->assertContains('products.edit', $response->json('user.permissions'));
        $this->assertNotContains('tenants.view', $response->json('user.permissions'));
    }
}
