<?php

use App\Http\Controllers\AuthController;
use App\Http\Controllers\BillingController;
use App\Http\Controllers\DashboardController;
use App\Http\Controllers\EmailVerificationController;
use App\Http\Controllers\GoogleAuthController;
use App\Http\Controllers\InvoiceController;
use App\Http\Controllers\ParkedTransactionController;
use App\Http\Controllers\PlanController;
use App\Http\Controllers\PosController;
use App\Http\Controllers\PurchaseOrderController;
use App\Http\Controllers\RegisterController;
use App\Http\Controllers\SaasController;
use App\Http\Controllers\SettingController;
use App\Http\Controllers\StockCountController;
use App\Http\Controllers\StorageFileController;
use App\Http\Controllers\TenantController;
use App\Http\Controllers\TransactionController;
use App\Models\Branch;
use App\Models\Category;
use App\Models\Customer;
use App\Models\Expense;
use App\Models\InventoryHistory;
use App\Models\Product;
use App\Models\Supplier;
use App\Models\Tax;
use App\Models\Transaction;
use App\Models\TransactionItem;
use App\Models\UnitQuantity;
use App\Models\User;
use App\Models\Warehouse;
use App\Support\TenantContext;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Schema;
use Inertia\Inertia;
use Spatie\Permission\Models\Role;

// Public - Landing page persis pos-next-js (hero, fitur, pricing) untuk guest, redirect ke dashboard untuk auth
Route::get('/', function () {
    if (auth()->check()) {
        return redirect('/dashboard');
    }

    return view('welcome');
});

// Fallback foto/file storage saat symlink public/storage belum ada di server.
Route::get('/storage/{path}', [StorageFileController::class, 'show'])
    ->where('path', '.*')
    ->name('storage.file');

Route::middleware('guest')->group(function () {
    Route::get('/login', [AuthController::class, 'showLogin'])->name('login');
    Route::post('/login', [AuthController::class, 'login']);

    // Self-service signup (URI /daftar agar tidak bentrok dengan /register = Kas & Shift)
    Route::get('/daftar', [AuthController::class, 'showRegister'])->name('daftar');
    Route::post('/daftar', [AuthController::class, 'register'])->name('daftar.store');

    // Google OAuth
    Route::get('/auth/google/redirect', [GoogleAuthController::class, 'redirect'])->name('google.redirect');
    Route::get('/auth/google/callback', [GoogleAuthController::class, 'callback'])->name('google.callback');
});

// Verifikasi email: tautan aman dari email, bisa dibuka tanpa login agar
// pengguna mobile dapat memverifikasi lewat browser ponselnya.
Route::get('/email/verify/{id}/{hash}', [EmailVerificationController::class, 'verify'])
    ->middleware(['signed', 'throttle:6,1'])
    ->name('verification.verify');

// Login wajib, tetapi belum harus terverifikasi (halaman ajakan verifikasi).
Route::middleware('auth')->group(function () {
    Route::post('/logout', [AuthController::class, 'logout'])->name('logout');
    Route::get('/email/verify', [EmailVerificationController::class, 'notice'])->name('verification.notice');
    Route::post('/email/verification-notification', [EmailVerificationController::class, 'send'])
        ->middleware('throttle:6,1')
        ->name('verification.send');
});

// Protected (mirip pos-next-js (private) group - requires auth)
// Email yang belum diverifikasi tetap bisa memakai aplikasi, tetapi diberi
// banner pengingat di layout (lihat AppLayout.vue).
Route::middleware('auth')->group(function () {
    Route::get('/dashboard', [DashboardController::class, 'index'])->name('dashboard');

    // POS - Kasir (role: Cashier, Super Admin, Admin) - menu page, bukan popup (hemat memori)
    Route::middleware(['plan.feature:pos', 'permission:pos.access'])->group(function () {
        Route::get('/pos', [PosController::class, 'index'])->name('pos.index');
        Route::get('/pos/checkout', [PosController::class, 'checkoutPage'])->name('pos.checkout.page');
        Route::get('/pos/park', [PosController::class, 'parkPage'])->name('pos.park.page');
        Route::post('/pos/park', [PosController::class, 'park'])->name('pos.park');
        Route::delete('/pos/park/{id}', [PosController::class, 'destroyPark'])->name('pos.park.destroy');
        Route::put('/pos/product-price/{product}', [PosController::class, 'updateProductPrice'])->name('pos.product-price.update');
        Route::post('/pos/checkout', [PosController::class, 'checkout'])->name('pos.checkout');
    });

    // Products - support search/filter params
    Route::get('/products', function (Request $request) {
        $products = Product::with(['category', 'unitQuantity', 'tax', 'supplier'])
            ->when($request->search, fn ($q, $s) => $q->where(function ($qq) use ($s) {
                $qq->where('name', 'like', "%{$s}%")
                    ->orWhere('sku', 'like', "%{$s}%")
                    ->orWhere('barcode', 'like', "%{$s}%")
                    ->orWhere('category', 'like', "%{$s}%");
            }))
            ->when($request->category_id, fn ($q, $v) => $q->where('category_id', $v))
            ->when($request->type, fn ($q, $v) => $q->where('type', $v))
            ->latest()
            ->paginate(15)
            ->withQueryString();

        return Inertia::render('Products/Index', [
            'products' => $products,
            'categories' => Category::all(),
            'units' => UnitQuantity::all(),
            'taxes' => Tax::all(),
            'suppliers' => Supplier::all(),
            'filters' => $request->only(['search', 'category_id', 'type']),
        ]);
    })->middleware(['plan.feature:products', 'permission:products.view'])->name('web.products.index');

    // Customers
    Route::get('/customers', function () {
        return Inertia::render('Customers/Index', [
            'customers' => Customer::latest()->paginate(15),
        ]);
    })->middleware(['plan.feature:customers', 'permission:customers.view'])->name('web.customers.index');

    // Inventory - tampil sesuai DB (jika inventory_histories kosong, tampilkan stock_movements Java)
    Route::get('/inventory', function () {
        $histories = InventoryHistory::with(['product', 'user'])->latest()->paginate(15);
        if ($histories->total() === 0 && Schema::hasTable('stock_movements')) {
            $histories = DB::table('stock_movements')->orderByDesc('id')->paginate(15);
            $histories->setCollection($histories->getCollection()->map(fn ($m) => (array) $m + ['product' => null, 'user' => null, 'type' => strtolower($m->movement_type), 'quantity' => $m->qty]));
        }

        return Inertia::render('Inventory/Index', [
            'products' => Product::with(['category', 'unitQuantity'])->latest()->paginate(15),
            'histories' => $histories,
        ]);
    })->middleware(['plan.feature:inventory', 'permission:inventory.view'])->name('inventory.index');

    // Transactions
    Route::get('/transactions', [TransactionController::class, 'index'])->middleware(['plan.feature:pos', 'permission:transactions.view'])->name('web.transactions.index');

    // Reports
    Route::get('/reports', function () {
        return Inertia::render('Reports/Index', [
            'stats' => [
                'today_revenue' => Transaction::whereDate('created_at', today())->sum('total'),
                'today_transactions' => Transaction::whereDate('created_at', today())->count(),
                'month_revenue' => Transaction::whereMonth('created_at', now()->month)->sum('total'),
                'low_stock_count' => Product::whereColumn('stock', '<=', 'min_stock')->count(),
            ],
            'salesData' => Transaction::whereDate('created_at', '>=', now()->subDays(30))
                ->where('type', 'sell')->where('status', 'completed')
                ->selectRaw('DATE(created_at) as date, SUM(total) as total, COUNT(*) as count')
                ->groupByRaw('DATE(created_at)')
                ->orderBy('date')
                ->get(),
            'topProducts' => TransactionItem::select('product_id', DB::raw('SUM(quantity) as qty'), DB::raw('SUM(subtotal) as revenue'))
                ->whereHas('transaction', fn ($q) => $q->where('type', 'sell')->where('status', 'completed')->whereDate('created_at', '>=', now()->subDays(30)))
                ->groupBy('product_id')->orderByDesc('qty')->with('product')->limit(10)->get(),
            // Java `payments` table links via sale_id (no transaction_id column)
            'paymentBreakdown' => DB::table('payments')
                ->when(TenantContext::id(), fn ($q, $tenantId) => $q->where('tenant_id', $tenantId))
                ->whereDate('created_at', today())
                ->select('method', DB::raw('SUM(amount) as total'))
                ->groupBy('method')->get(),
        ]);
    })->middleware(['plan.feature:reports', 'permission:reports.view'])->name('reports.index');

    // Users & RBAC
    Route::get('/users', function (Request $request) {
        $viewer = $request->user();
        $isSuperAdmin = $viewer->hasRole('Super Admin');

        return Inertia::render('Users/Index', [
            'users' => User::with('roles')
                ->when(! $isSuperAdmin, fn ($q) => $q->where('tenant_id', $viewer->tenant_id))
                ->when($request->tenant_id, fn ($q, $v) => $q->where('tenant_id', $v))
                ->paginate(15)
                ->withQueryString(),
            'roles' => Role::when(! $isSuperAdmin, fn ($q) => $q->where('name', '!=', 'Super Admin'))->get(),
            'tenantId' => $request->tenant_id,
        ]);
    })->middleware(['plan.feature:users', 'permission:users.view'])->name('web.users.index');

    Route::get('/suppliers', function () {
        return Inertia::render('Suppliers/Index', [
            'suppliers' => Supplier::paginate(15),
        ]);
    })->middleware(['plan.feature:suppliers', 'permission:suppliers.view'])->name('web.suppliers.index');

    // Expenses - shared Java/desktop table (pengeluaran operasional/kas)
    Route::get('/expenses', function () {
        return Inertia::render('Expenses/Index', [
            'expenses' => Expense::with(['branch', 'user'])->latest()->paginate(15),
            'totalMonth' => Expense::whereMonth('created_at', now()->month)->sum('amount'),
            'branches' => Schema::hasTable('branches') ? Branch::select('id', 'name')->get() : [],
        ]);
    })->middleware(['plan.feature:expenses', 'permission:expenses.view'])->name('web.expenses.index');

    // New pos-next-js features
    Route::get('/register', [RegisterController::class, 'index'])->middleware(['plan.feature:pos', 'permission:pos.access'])->name('register.index');
    Route::get('/parked-transactions', [ParkedTransactionController::class, 'index'])->middleware(['plan.feature:pos', 'permission:pos.access'])->name('web.parked-transactions.index');
    Route::get('/purchase-orders', [PurchaseOrderController::class, 'index'])->middleware(['plan.feature:purchase_orders', 'permission:inventory.manage'])->name('web.purchase-orders.index');
    Route::get('/stock-counts', [StockCountController::class, 'index'])->middleware(['plan.feature:stock_counts', 'permission:inventory.manage'])->name('web.stock-counts.index');
    Route::get('/settings', [SettingController::class, 'index'])->middleware('permission:settings.view')->name('web.settings.index');
    Route::middleware('permission:settings.manage')->group(function () {
        Route::post('/settings', [SettingController::class, 'updateGroup'])->name('settings.updateGroup');
        Route::post('/settings/tax', [SettingController::class, 'storeTax'])->name('settings.storeTax');
        Route::put('/settings/tax/{id}', [SettingController::class, 'updateTax'])->name('settings.updateTax');
        Route::delete('/settings/tax/{id}', [SettingController::class, 'destroyTax'])->name('settings.destroyTax');
        Route::put('/settings/payment-method/{id}', [SettingController::class, 'updatePaymentMethod'])->name('settings.updatePaymentMethod');
    });

    // Master data - tampil sesuai DB posqu_pro_desktop (dedicated pages)
    Route::get('/categories', function () {
        $cats = Schema::hasTable('product_categories')
            ? DB::table('product_categories')->select('id', 'name')->get()->map(fn ($c) => ['id' => $c->id, 'name' => $c->name, 'type' => 'Java'])
            : collect();
        $cats2 = Category::select('id', 'name')->get()->map(fn ($c) => ['id' => $c->id, 'name' => $c->name, 'type' => 'Laravel']);
        $all = $cats->merge($cats2);

        return Inertia::render('Categories/Index', ['categories' => Category::paginate(15), 'allCategories' => $all]);
    })->middleware(['plan.feature:products', 'permission:categories.view'])->name('web.categories.index');
    Route::get('/units', function () {
        $units = Schema::hasTable('units') ? DB::table('units')->select('id', 'name')->get() : [];
        $uqs = Schema::hasTable('unit_quantities') ? UnitQuantity::select('id', 'name', 'symbol')->get() : [];

        return Inertia::render('Units/Index', ['units' => UnitQuantity::paginate(15), 'allUnits' => $units, 'unitQuantities' => $uqs]);
    })->middleware(['plan.feature:products', 'permission:unit-quantities.view'])->name('units.index');
    Route::get('/taxes', fn () => Inertia::render('Taxes/Index', ['taxes' => Tax::paginate(15)]))->middleware(['plan.feature:products', 'permission:taxes.view'])->name('web.taxes.index');
    Route::get('/branches', fn () => Inertia::render('Branches/Index', ['branches' => Branch::with('warehouses')->paginate(15)]))->middleware(['plan.feature:multi_branch', 'permission:inventory.view'])->name('web.branches.index');
    Route::get('/warehouses', function () {
        return Inertia::render('Warehouses/Index', [
            'warehouses' => Warehouse::with('branch')->paginate(15),
            'branches' => Branch::select('id', 'name', 'code')->get(),
        ]);
    })->middleware(['plan.feature:multi_branch', 'permission:inventory.view'])->name('web.warehouses.index');

    // Tenant self-service subscription & iPaymu checkout
    Route::get('/billing', [BillingController::class, 'index'])->name('billing.index');
    Route::post('/billing/checkout', [BillingController::class, 'checkout'])->name('billing.checkout');
    Route::get('/billing/payment/{invoice}/return', [BillingController::class, 'paymentReturn'])->name('billing.return');

    // ═══════════════════════════════════════════════════════════════
    // SaaS Management - Super Admin Owner
    // ═══════════════════════════════════════════════════════════════
    Route::middleware('role:Super Admin')->group(function () {
        Route::get('/saas', [SaasController::class, 'dashboard'])->name('saas.dashboard');
        Route::get('/tenants', [TenantController::class, 'index'])->name('tenants.index');
        Route::post('/tenants', [TenantController::class, 'store'])->name('tenants.store');
        Route::get('/tenants/{tenant}', [TenantController::class, 'show'])->name('tenants.show');
        Route::put('/tenants/{tenant}', [TenantController::class, 'update'])->name('tenants.update');
        Route::delete('/tenants/{tenant}', [TenantController::class, 'destroy'])->name('tenants.destroy');
        Route::post('/tenants/{tenant}/suspend', [TenantController::class, 'suspend'])->name('tenants.suspend');
        Route::post('/tenants/{tenant}/activate', [TenantController::class, 'activate'])->name('tenants.activate');

        Route::get('/billing/plans', [PlanController::class, 'index'])->name('plans.index');
        Route::post('/billing/plans', [PlanController::class, 'store'])->name('plans.store');
        Route::put('/billing/plans/{plan}', [PlanController::class, 'update'])->name('plans.update');
        Route::delete('/billing/plans/{plan}', [PlanController::class, 'destroy'])->name('plans.destroy');

        Route::get('/billing/invoices', [InvoiceController::class, 'index'])->name('invoices.index');
        Route::post('/billing/invoices', [InvoiceController::class, 'store'])->name('invoices.store');
        Route::put('/billing/invoices/{invoice}', [InvoiceController::class, 'update'])->name('invoices.update');
        Route::post('/billing/invoices/{invoice}/pay', [InvoiceController::class, 'markPaid'])->name('invoices.markPaid');
        Route::delete('/billing/invoices/{invoice}', [InvoiceController::class, 'destroy'])->name('invoices.destroy');
    });
});
