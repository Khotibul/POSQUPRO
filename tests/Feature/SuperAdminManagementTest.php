<?php

namespace Tests\Feature;

use App\Models\Invoice;
use App\Models\Plan;
use App\Models\Tenant;
use App\Models\User;
use Database\Seeders\RolePermissionSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class SuperAdminManagementTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->seed(RolePermissionSeeder::class);
    }

    private function superAdmin(): User
    {
        return User::role('Super Admin')->firstOrFail();
    }

    private function plan(array $attributes = []): Plan
    {
        return Plan::create(array_merge([
            'name' => 'Bisnis',
            'slug' => 'bisnis-'.uniqid(),
            'price' => 99000,
            'price_yearly' => 990000,
            'trial_days' => 14,
            'max_users' => 5,
            'max_products' => 500,
            'max_customers' => 500,
            'max_transactions_per_month' => 1000,
            'max_branches' => 2,
            'features' => ['pos', 'products'],
            'is_active' => true,
            'sort_order' => 1,
        ], $attributes));
    }

    public function test_super_admin_can_update_a_plan(): void
    {
        $plan = $this->plan();

        $this->actingAs($this->superAdmin())
            ->put("/billing/plans/{$plan->id}", [
                'name' => 'Bisnis Plus',
                'slug' => 'bisnis-plus',
                'description' => 'Paket bisnis',
                'price' => 149000,
                'price_yearly' => 1490000,
                'trial_days' => 14,
                'max_users' => 10,
                'max_products' => 1000,
                'max_customers' => 1000,
                'max_transactions_per_month' => 5000,
                'max_branches' => 3,
                'features' => ['pos', 'products', 'expenses'],
                'is_active' => true,
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $plan->refresh();
        $this->assertSame('Bisnis Plus', $plan->name);
        $this->assertSame('bisnis-plus', $plan->slug);
        $this->assertSame('149000.00', (string) $plan->price);
        $this->assertSame(10, (int) $plan->max_users);
        $this->assertContains('expenses', $plan->features);
    }

    public function test_super_admin_can_create_a_plan(): void
    {
        $this->actingAs($this->superAdmin())
            ->post('/billing/plans', [
                'name' => 'Paket Toko',
                'description' => 'Paket dasar',
                'price' => 50000,
                'price_yearly' => 500000,
                'trial_days' => 7,
                'max_users' => 5,
                'max_products' => 100,
                'max_customers' => 50,
                'max_transactions_per_month' => 500,
                'max_branches' => 1,
                'features' => ['pos', 'products'],
                'is_active' => true,
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $plan = Plan::query()->firstOrFail();
        $this->assertSame('Paket Toko', $plan->name);
        $this->assertSame('paket-toko', $plan->slug);
        $this->assertSame('Paket dasar', $plan->description);
        $this->assertSame('50000.00', (string) $plan->price);
        $this->assertSame('500000.00', (string) $plan->price_yearly);
        $this->assertSame(7, (int) $plan->trial_days);
        $this->assertSame(5, (int) $plan->max_users);
        $this->assertSame(100, (int) $plan->max_products);
        $this->assertSame(50, (int) $plan->max_customers);
        $this->assertSame(500, (int) $plan->max_transactions_per_month);
        $this->assertSame(1, (int) $plan->max_branches);
        $this->assertSame(['pos', 'products'], $plan->features);
        $this->assertTrue((bool) $plan->is_active);
    }

    public function test_super_admin_can_create_a_plan_with_the_same_name_through_the_api(): void
    {
        $this->plan(['name' => 'Paket Toko', 'slug' => 'paket-toko']);

        $this->actingAs($this->superAdmin(), 'sanctum')
            ->postJson('/api/v1/plans', [
                'name' => 'Paket Toko',
                'price' => 75000,
                'max_users' => 3,
                'max_products' => 100,
                'max_branches' => 1,
                'features' => ['pos'],
                'is_active' => true,
            ])
            ->assertCreated()
            ->assertJsonPath('slug', 'paket-toko-2');
    }

    public function test_super_admin_can_change_a_plan_slug_through_the_api(): void
    {
        $plan = $this->plan();

        $this->actingAs($this->superAdmin(), 'sanctum')
            ->putJson("/api/v1/plans/{$plan->id}", [
                'name' => 'Bisnis Plus',
                'slug' => 'bisnis-plus',
                'price' => 149000,
                'max_users' => 10,
                'max_products' => 1000,
                'max_branches' => 3,
                'features' => ['pos', 'products'],
                'is_active' => true,
            ])
            ->assertOk()
            ->assertJsonPath('slug', 'bisnis-plus');

        $this->assertSame('bisnis-plus', $plan->refresh()->slug);
    }

    public function test_super_admin_can_create_a_plan_with_the_same_name(): void
    {
        $this->plan(['name' => 'Paket Toko', 'slug' => 'paket-toko']);

        $this->actingAs($this->superAdmin())
            ->post('/billing/plans', [
                'name' => 'Paket Toko',
                'price' => 75000,
                'max_users' => 3,
                'max_products' => 100,
                'max_branches' => 1,
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $this->assertSame(2, Plan::count());
        $this->assertSame('paket-toko-2', Plan::query()->latest('id')->firstOrFail()->slug);
    }

    public function test_super_admin_cannot_create_a_plan_without_name(): void
    {
        $this->actingAs($this->superAdmin())
            ->post('/billing/plans', [
                'price' => 50000,
                'max_users' => 5,
                'max_products' => 100,
                'max_branches' => 1,
            ])
            ->assertRedirect()
            ->assertSessionHasErrors('name');

        $this->assertSame(0, Plan::count());
    }

    public function test_super_admin_can_open_plans_and_invoices_pages(): void
    {
        $this->actingAs($this->superAdmin())->get('/billing/plans')->assertOk();
        $this->actingAs($this->superAdmin())->get('/billing/invoices')->assertOk();
    }

    public function test_super_admin_can_open_settings_and_expenses(): void
    {
        $this->actingAs($this->superAdmin())->get('/settings')->assertOk();
        $this->actingAs($this->superAdmin())->get('/expenses')->assertOk();
    }

    public function test_super_admin_can_update_an_invoice_through_the_api(): void
    {
        $plan = $this->plan();
        $tenant = Tenant::create(['name' => 'Toko API', 'status' => 'trial']);
        $invoice = Invoice::create([
            'tenant_id' => $tenant->id,
            'plan_id' => $plan->id,
            'subtotal' => 99000,
            'tax_amount' => 10890,
            'total' => 109890,
            'status' => 'pending',
            'issued_at' => now(),
            'due_at' => now()->addDays(7),
        ]);

        $this->actingAs($this->superAdmin(), 'sanctum')
            ->putJson("/api/v1/invoices/{$invoice->id}", [
                'amount' => 150000,
                'status' => 'pending',
                'due_at' => now()->addDays(10)->toDateString(),
                'notes' => 'Direvisi dari desktop',
            ])
            ->assertOk()
            ->assertJsonPath('notes', 'Direvisi dari desktop');

        $invoice->refresh();
        $this->assertSame('150000.00', (string) $invoice->subtotal);
        $this->assertSame('16500.00', (string) $invoice->tax_amount);
        $this->assertSame('166500.00', (string) $invoice->total);
    }

    public function test_invoice_index_returns_billing_stats(): void
    {
        $plan = $this->plan();
        $tenant = Tenant::create(['name' => 'Toko Statistik', 'status' => 'trial']);

        Invoice::create([
            'tenant_id' => $tenant->id,
            'plan_id' => $plan->id,
            'subtotal' => 100000,
            'tax_amount' => 11000,
            'total' => 111000,
            'status' => 'paid',
            'issued_at' => now(),
            'due_at' => now()->addDays(7),
            'paid_at' => now(),
        ]);

        Invoice::create([
            'tenant_id' => $tenant->id,
            'plan_id' => $plan->id,
            'subtotal' => 50000,
            'tax_amount' => 5500,
            'total' => 55500,
            'status' => 'pending',
            'issued_at' => now(),
            'due_at' => now()->addDays(3),
        ]);

        $response = $this->actingAs($this->superAdmin(), 'sanctum')
            ->getJson('/api/v1/invoices')
            ->assertOk();

        $this->assertSame(2, $response->json('stats.total'));
        $this->assertSame(1, $response->json('stats.paid'));
        $this->assertSame(1, $response->json('stats.pending'));
        $this->assertSame(0, $response->json('stats.overdue'));
        $this->assertEqualsWithDelta(111000, $response->json('stats.total_revenue'), 0.01);
        $this->assertEqualsWithDelta(55500, $response->json('stats.outstanding'), 0.01);
    }

    public function test_super_admin_can_mark_an_invoice_as_paid(): void
    {
        $plan = $this->plan();
        $tenant = Tenant::create(['name' => 'Toko A', 'status' => 'trial']);
        $invoice = Invoice::create([
            'tenant_id' => $tenant->id,
            'plan_id' => $plan->id,
            'subtotal' => 99000,
            'tax_amount' => 10890,
            'total' => 109890,
            'status' => 'pending',
            'issued_at' => now(),
            'due_at' => now()->addDays(7),
        ]);

        $this->actingAs($this->superAdmin())
            ->post("/billing/invoices/{$invoice->id}/pay", ['payment_method' => 'bank_transfer'])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $this->assertSame('paid', $invoice->refresh()->status);
    }

    public function test_super_admin_can_update_an_invoice(): void
    {
        $plan = $this->plan();
        $tenant = Tenant::create(['name' => 'Toko B', 'status' => 'trial']);
        $invoice = Invoice::create([
            'tenant_id' => $tenant->id,
            'plan_id' => $plan->id,
            'subtotal' => 99000,
            'tax_amount' => 10890,
            'total' => 109890,
            'status' => 'pending',
            'issued_at' => now(),
            'due_at' => now()->addDays(7),
        ]);

        $this->actingAs($this->superAdmin())
            ->put("/billing/invoices/{$invoice->id}", [
                'amount' => 150000,
                'status' => 'pending',
                'due_at' => now()->addDays(14)->toDateString(),
                'notes' => 'Direvisi admin',
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $invoice->refresh();
        $this->assertSame('150000.00', (string) $invoice->subtotal);
        $this->assertSame('16500.00', (string) $invoice->tax_amount);
        $this->assertSame('166500.00', (string) $invoice->total);
        $this->assertSame('Direvisi admin', $invoice->notes);
    }

    public function test_super_admin_can_update_a_tenant(): void
    {
        $tenant = Tenant::create(['name' => 'Toko Lama', 'status' => 'trial']);
        $owner = User::create([
            'name' => 'Owner Lama',
            'email' => 'owner.lama@example.test',
            'password' => Hash::make('password'),
            'tenant_id' => $tenant->id,
            'role' => 'OWNER',
        ]);
        $owner->assignRole('Owner');
        $tenant->update(['owner_id' => $owner->id]);

        $this->actingAs($this->superAdmin())
            ->put("/tenants/{$tenant->id}", [
                'name' => 'Toko Baru',
                'slug' => $tenant->slug,
                'domain' => '',
                'subdomain' => '',
                'status' => 'active',
                'trial_ends_at' => '',
                'suspended_at' => '',
                'email' => '',
                'phone' => '',
                'address' => '',
                'city' => '',
                'province' => '',
                'plan_id' => null,
                'owner_name' => 'Owner Baru',
                'owner_email' => $owner->email,
                'owner_password' => '',
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $this->assertSame('Toko Baru', $tenant->refresh()->name);
        $this->assertSame('Owner Baru', $owner->refresh()->name);
    }

    public function test_tenant_edit_works_when_owner_id_was_never_linked(): void
    {
        $tenant = Tenant::create(['name' => 'Toko Legacy', 'status' => 'trial']);
        $owner = User::create([
            'name' => 'Owner Legacy',
            'email' => 'owner.legacy@example.test',
            'password' => Hash::make('password'),
            'tenant_id' => $tenant->id,
            'role' => 'OWNER',
        ]);
        $owner->assignRole('Owner');
        // Sengaja tidak mengisi tenants.owner_id seperti data lama.

        $this->actingAs($this->superAdmin())
            ->put("/tenants/{$tenant->id}", [
                'name' => 'Toko Legacy Baru',
                'slug' => $tenant->slug,
                'status' => 'active',
                'owner_name' => 'Owner Legacy Baru',
                'owner_email' => $owner->email,
            ])
            ->assertRedirect()
            ->assertSessionHasNoErrors();

        $tenant->refresh();
        $this->assertSame('Toko Legacy Baru', $tenant->name);
        $this->assertSame($owner->id, $tenant->owner_id);
        $this->assertSame('Owner Legacy Baru', $owner->refresh()->name);
        $this->assertSame(1, User::where('email', $owner->email)->count());
    }
}
