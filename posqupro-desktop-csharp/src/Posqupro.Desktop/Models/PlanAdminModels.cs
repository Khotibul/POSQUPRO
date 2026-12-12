namespace Posqupro.Desktop.Models;

/// <summary>Catalog of plan features, mirroring App\Models\Plan::FEATURE_LABELS.</summary>
public static class PlanFeatureCatalog
{
    public static IReadOnlyList<(string Key, string Label)> All { get; } =
    [
        ("pos", "POS / Kasir"),
        ("products", "Produk & Stok"),
        ("customers", "Pelanggan"),
        ("suppliers", "Supplier"),
        ("inventory", "Inventory"),
        ("expenses", "Pengeluaran"),
        ("users", "Pengguna & RBAC"),
        ("reports", "Laporan & Analitik"),
        ("purchase_orders", "Purchase Order"),
        ("stock_counts", "Stock Opname"),
        ("multi_branch", "Multi Cabang & Gudang"),
        ("api_access", "Akses API / Mobile"),
        ("priority_support", "Priority Support"),
    ];

    public static string Label(string key) =>
        All.FirstOrDefault(feature => string.Equals(feature.Key, key, StringComparison.OrdinalIgnoreCase)).Label ?? key;
}

/// <summary>Feature row used by the plan editor checkboxes.</summary>
public sealed class PlanFeatureOption
{
    public required string Key { get; init; }
    public required string Label { get; init; }
    public bool IsSelected { get; set; }
}

/// <summary>Plan row managed from the desktop Paket page.</summary>
public sealed class PlanAdmin
{
    public long Id { get; set; }
    public string Name { get; set; } = "";
    public string Slug { get; set; } = "";
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public decimal PriceYearly { get; set; }
    public int TrialDays { get; set; }
    public int MaxUsers { get; set; }
    public int MaxProducts { get; set; }
    public int MaxCustomers { get; set; }
    public int MaxTransactionsPerMonth { get; set; }
    public int MaxBranches { get; set; }
    public int SortOrder { get; set; }
    public bool IsActive { get; set; } = true;
    public int TenantsCount { get; set; }
    public List<string> Features { get; set; } = [];

    public bool IsInactive => !IsActive;
    public bool HasDescription => !string.IsNullOrWhiteSpace(Description);
    public bool HasYearly => PriceYearly > 0;
    public bool HasTrial => TrialDays > 0;

    public string PriceLabel => $"Rp {Price:N0}";
    public string YearlyLabel => PriceYearly <= 0
        ? ""
        : $"Tahunan Rp {PriceYearly:N0} (hemat {YearlySaving}%)";
    public string TrialLabel => TrialDays > 0 ? $"{TrialDays} hari trial" : "";
    public string TenantLabel => $"{TenantsCount} tenant";

    public int YearlySaving =>
        Price <= 0 || PriceYearly <= 0
            ? 0
            : (int)Math.Round((1 - PriceYearly / (Price * 12)) * 100);

    public string LimitsLabel =>
        $"{Limit(MaxUsers)} user · {Limit(MaxProducts)} produk · {Limit(MaxCustomers)} pelanggan · " +
        $"{Limit(MaxTransactionsPerMonth)} transaksi/bulan · {Limit(MaxBranches)} cabang";

    public List<string> FeatureLabels => Features.Select(PlanFeatureCatalog.Label).ToList();

    private static string Limit(int value) => value <= 0 ? "Unlimited" : value.ToString();
}
