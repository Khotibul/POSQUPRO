<?php

namespace Tests\Feature;

use App\Models\Tenant;
use App\Services\TenantOwnerService;
use Database\Seeders\RolePermissionSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class InertiaApiSaveTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(RolePermissionSeeder::class);
    }

    private function tenantWithOwner(): array
    {
        $tenant = Tenant::create(['name' => 'Tenant Inertia', 'status' => 'active']);
        [$owner] = app(TenantOwnerService::class)->create($tenant, [
            'name' => 'Owner Inertia',
            'email' => 'owner.inertia@test.local',
            'password' => 'password123',
        ]);

        return [$tenant, $owner];
    }

    public function test_inertia_save_to_api_route_redirects_and_persists_data(): void
    {
        [, $owner] = $this->tenantWithOwner();

        $response = $this->actingAs($owner)
            ->withHeader('X-Inertia', 'true')
            ->withHeader('Referer', 'http://localhost/categories')
            ->post('/api/v1/categories', ['name' => 'Kategori Inertia']);

        $response->assertRedirect();
        $this->assertDatabaseHas('categories', ['name' => 'Kategori Inertia']);
    }

    public function test_inertia_validation_error_redirects_with_errors_instead_of_json(): void
    {
        [, $owner] = $this->tenantWithOwner();

        $response = $this->actingAs($owner)
            ->withHeader('X-Inertia', 'true')
            ->withHeader('Referer', 'http://localhost/categories')
            ->post('/api/v1/categories', ['name' => '']);

        $response->assertRedirect();
        $response->assertSessionHasErrors('name');
    }

    public function test_plain_api_request_still_receives_json(): void
    {
        [, $owner] = $this->tenantWithOwner();

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/categories', ['name' => 'Kategori Mobile'])
            ->assertCreated()
            ->assertJsonPath('name', 'Kategori Mobile');
    }
}
