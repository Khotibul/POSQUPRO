namespace Posqupro.Desktop.Models;

/// <summary>SaaS invoice row managed from the desktop Invoice page.</summary>
public sealed class SaaSInvoice
{
    public long Id { get; set; }
    public string InvoiceNumber { get; set; } = "";
    public string TenantName { get; set; } = "";
    public string PlanName { get; set; } = "";
    public decimal Subtotal { get; set; }
    public decimal TaxAmount { get; set; }
    public decimal Total { get; set; }
    public string Status { get; set; } = "pending";
    public DateTime? IssuedAt { get; set; }
    public DateTime? DueAt { get; set; }
    public DateTime? PaidAt { get; set; }
    public string? Notes { get; set; }
    public string? PaymentMethod { get; set; }

    public bool IsOverdue => Status == "pending" && DueAt is { } due && due.Date < DateTime.Today;

    public string DisplayStatus => IsOverdue && Status == "pending" ? "overdue" : Status;

    public string StatusLabel => DisplayStatus switch
    {
        "paid" => "Lunas",
        "pending" => "Belum Bayar",
        "overdue" => "Jatuh Tempo",
        "draft" => "Draft",
        "cancelled" => "Dibatalkan",
        _ => Status,
    };

    public bool CanMarkPaid => Status is "pending" or "overdue" or "draft";
    public bool CanDelete => Status != "paid";

    public string TotalLabel => $"Rp {Total:N0}";
    public string BaseLabel => $"Dasar Rp {Subtotal:N0} + PPN Rp {TaxAmount:N0}";
    public string IssuedLabel => IssuedAt?.ToString("dd/MM/yyyy") ?? "-";
    public string DueLabel => DueAt?.ToString("dd/MM/yyyy") ?? "-";
    public string NotesLabel => string.IsNullOrWhiteSpace(Notes) ? "" : Notes;
}

/// <summary>Aggregate invoice figures returned by the API index.</summary>
public sealed class SaaSInvoiceStats
{
    public int Total { get; set; }
    public int Paid { get; set; }
    public int Pending { get; set; }
    public int Overdue { get; set; }
    public decimal TotalRevenue { get; set; }
    public decimal Outstanding { get; set; }

    public string RevenueLabel => $"Rp {TotalRevenue:N0}";
    public string OutstandingLabel => $"Rp {Outstanding:N0}";
}
