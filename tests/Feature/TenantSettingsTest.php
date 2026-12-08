<?php

namespace Tests\Feature;

use App\Models\ActivityLog;
use App\Models\Product;
use App\Models\Tenant;
use App\Models\User;
use App\Services\TenantOwnerService;
use Database\Seeders\RolePermissionSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class TenantSettingsTest extends TestCase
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

    public function test_public_settings_route_is_not_shadowed_by_the_resource_route(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant Routes', 'owner.routes@test.local');

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonStructure(['product.pos.custom.price.enabled']);
    }

    public function test_tenant_settings_do_not_leak_to_another_tenant(): void
    {
        [, $ownerA] = $this->tenantWithOwner('Tenant A', 'owner.settings.a@test.local');
        [, $ownerB] = $this->tenantWithOwner('Tenant B', 'owner.settings.b@test.local');

        $this->actingAs($ownerA, 'sanctum')
            ->postJson('/api/v1/settings/client', ['key' => 'printer.name', 'value' => 'Printer A'])
            ->assertOk();

        $this->actingAs($ownerA, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonFragment(['printer.name' => 'Printer A']);

        // Tenant B sees its own (empty) value, not printer A.
        $responseB = $this->actingAs($ownerB, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk();
        $this->assertArrayNotHasKey('printer.name', $responseB->json());

        $this->actingAs($ownerB, 'sanctum')
            ->postJson('/api/v1/settings/client', ['key' => 'printer.name', 'value' => 'Printer B'])
            ->assertOk();

        $this->actingAs($ownerA, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonFragment(['printer.name' => 'Printer A']);
    }

    public function test_cashier_can_save_printer_settings_without_settings_permission(): void
    {
        [$tenant] = $this->tenantWithOwner('Tenant Kasir', 'owner.kasir@test.local');

        $cashier = User::create([
            'name' => 'Kasir',
            'email' => 'kasir.settings@test.local',
            'password' => 'password123',
            'tenant_id' => $tenant->id,
            'role' => 'CASHIER',
            'active' => 1,
        ]);
        $cashier->assignRole('Cashier');

        $this->assertFalse($cashier->hasPermissionTo('settings.manage'));

        $this->actingAs($cashier, 'sanctum')
            ->postJson('/api/v1/settings/client', ['key' => 'printer.auto.print', 'value' => 'true'])
            ->assertOk();

        // Hanya key milik client yang boleh ditulis lewat endpoint ini.
        $this->actingAs($cashier, 'sanctum')
            ->postJson('/api/v1/settings/client', ['key' => 'app.secret', 'value' => 'x'])
            ->assertStatus(422);
    }

    public function test_client_settings_can_be_saved_in_one_batch_request(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant Batch', 'owner.batch@test.local');

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/settings/client', [
                'settings' => [
                    ['key' => 'printer.name', 'value' => 'Printer Batch'],
                    ['key' => 'printer.paper.width', 'value' => '80'],
                    ['key' => 'receipt.footer', 'value' => 'Terima kasih'],
                ],
            ])
            ->assertOk()
            ->assertJson(['success' => true, 'count' => 3]);

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonFragment([
                'printer.name' => 'Printer Batch',
                'printer.paper.width' => '80',
                'receipt.footer' => 'Terima kasih',
            ]);
    }

    public function test_batch_with_a_forbidden_key_saves_nothing(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant Batch Tolak', 'owner.batch.reject@test.local');

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/settings/client', [
                'settings' => [
                    ['key' => 'printer.name', 'value' => 'Setengah Tersimpan'],
                    ['key' => 'app.secret', 'value' => 'x'],
                ],
            ])
            ->assertStatus(422)
            ->assertJsonFragment(['key' => 'app.secret']);

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonMissing(['printer.name' => 'Setengah Tersimpan']);
    }

    public function test_cashier_cannot_save_store_settings_in_a_batch(): void
    {
        [$tenant] = $this->tenantWithOwner('Tenant Kasir Batch', 'owner.kasir.batch@test.local');

        $cashier = User::create([
            'name' => 'Kasir Batch',
            'email' => 'kasir.batch@test.local',
            'password' => 'password123',
            'tenant_id' => $tenant->id,
            'role' => 'CASHIER',
            'active' => 1,
        ]);
        $cashier->assignRole('Cashier');

        $this->actingAs($cashier, 'sanctum')
            ->postJson('/api/v1/settings/client', [
                'settings' => [
                    ['key' => 'printer.name', 'value' => 'Printer Kasir'],
                    ['key' => 'store.name', 'value' => 'Toko Kasir'],
                ],
            ])
            ->assertStatus(403);

        $this->actingAs($cashier, 'sanctum')
            ->getJson('/api/v1/settings/public')
            ->assertOk()
            ->assertJsonMissing(['printer.name' => 'Printer Kasir']);
    }

    public function test_batch_payload_requires_at_least_one_setting(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant Batch Kosong', 'owner.batch.empty@test.local');

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/settings/client', ['settings' => []])
            ->assertStatus(422);
    }

    public function test_duplicate_keys_in_a_batch_keep_the_last_value(): void
    {
        [, $owner] = $this->tenantWithOwner('Tenant Batch Duplikat', 'owner.batch.duplicate@test.local');

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/settings/client', [
                'settings' => [
                    ['key' => 'printer.name', 'value' => 'Lama'],
                    ['key' => 'printer.name', 'value' => 'Baru'],
                ],
            ])
            ->assertOk()
            ->assertJson([
                'success' => true,
                'count' => 1,
                'settings' => ['printer.name' => 'Baru'],
            ]);
    }

    public function test_activity_logs_and_register_sessions_are_tenant_scoped(): void
    {
        [$tenantA, $ownerA] = $this->tenantWithOwner('Tenant Log A', 'owner.log.a@test.local');
        [$tenantB] = $this->tenantWithOwner('Tenant Log B', 'owner.log.b@test.local');

        ActivityLog::create(['tenant_id' => $tenantA->id, 'event' => 'created', 'description' => 'A']);
        ActivityLog::create(['tenant_id' => $tenantB->id, 'event' => 'created', 'description' => 'B']);

        $this->actingAs($ownerA, 'sanctum');

        $this->assertSame(['A'], ActivityLog::pluck('description')->all());
    }

    public function test_legacy_owner_without_tenant_id_is_locked_to_its_tenant(): void
    {
        [$tenantA, $ownerA] = $this->tenantWithOwner('Tenant Legacy A', 'owner.legacy.a@test.local');
        [$tenantB] = $this->tenantWithOwner('Tenant Legacy B', 'owner.legacy.b@test.local');

        // Simulasikan akun lama yang belum punya tenant_id.
        User::withoutEvents(fn () => User::whereKey($ownerA->id)->update(['tenant_id' => null]));

        Product::create(['tenant_id' => $tenantA->id, 'name' => 'Produk A', 'sku' => 'LA-1', 'type' => 'finished_goods', 'cost_price' => 1, 'selling_price' => 2, 'stock' => 1]);
        Product::create(['tenant_id' => $tenantB->id, 'name' => 'Produk B', 'sku' => 'LB-1', 'type' => 'finished_goods', 'cost_price' => 1, 'selling_price' => 2, 'stock' => 1]);

        $legacyOwner = User::find($ownerA->id);
        $this->actingAs($legacyOwner, 'sanctum');

        $this->assertSame(['Produk A'], Product::pluck('name')->all());
        $this->assertSame($tenantA->id, $legacyOwner->fresh()->tenant_id);
    }
}
