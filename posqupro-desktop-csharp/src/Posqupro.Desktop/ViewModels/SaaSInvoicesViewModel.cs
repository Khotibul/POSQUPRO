using System.Collections.ObjectModel;
using System.Globalization;
using System.Text.Json;
using System.Windows.Input;
using Posqupro.Desktop.Models;
using Posqupro.Desktop.Services;

namespace Posqupro.Desktop.ViewModels;

public sealed class InvoiceStatusOption
{
    public required string Key { get; init; }
    public required string Label { get; init; }
}

public sealed class InvoiceTenantOption
{
    public long Id { get; init; }
    public string Name { get; init; } = "";
    public override string ToString() => Name;
}

public sealed class InvoicePlanOption
{
    public long Id { get; init; }
    public string Name { get; init; } = "";
    public decimal Price { get; init; }
    public override string ToString() => Name;
}

/// <summary>
/// SaaS invoice management, mirroring the website /billing/invoices page and the
/// Android Invoice screen: stats, status filter, create, edit, mark paid, delete.
/// </summary>
public sealed class SaaSInvoicesViewModel : ViewModelBase
{
    private const string AccessHint =
        "Halaman Invoice SaaS hanya dapat diubah oleh Super Admin platform melalui akun website.";

    private static readonly (string Key, string Label)[] Statuses =
    [
        ("draft", "Draft"),
        ("pending", "Belum Bayar"),
        ("paid", "Lunas"),
        ("overdue", "Jatuh Tempo"),
        ("cancelled", "Dibatalkan"),
    ];

    private readonly SaaSInvoiceStats _stats = new();
    private bool _loading;
    private bool _isEditing;
    private bool _isCreating;
    private long _editingId;
    private string _editingTitle = "Buat Invoice";
    private string _search = "";
    private InvoiceStatusOption _filter;
    private InvoiceTenantOption? _selectedTenant;
    private InvoicePlanOption? _selectedPlan;
    private InvoiceStatusOption _selectedStatus;
    private string _amount = "";
    private string _notes = "";
    private DateTime? _dueDate;
    private string _editingTenantName = "";
    private string _editingPlanName = "";

    public SaaSInvoicesViewModel()
    {
        Invoices = [];
        Tenants = [];
        Plans = [];
        StatusOptions = [];
        FilterOptions = [];

        foreach (var (key, label) in Statuses)
        {
            StatusOptions.Add(new InvoiceStatusOption { Key = key, Label = label });
        }

        FilterOptions.Add(new InvoiceStatusOption { Key = "", Label = "Semua Status" });
        foreach (var option in StatusOptions)
        {
            FilterOptions.Add(option);
        }

        _filter = FilterOptions[0];
        _selectedStatus = StatusOptions[1];

        CreateCommand = new RelayCommand(() => _ = BeginCreateAsync());
        EditCommand = new RelayCommand<SaaSInvoice>(invoice =>
        {
            if (invoice is not null)
            {
                BeginEdit(invoice);
            }
        });
        MarkPaidCommand = new RelayCommand<SaaSInvoice>(invoice =>
        {
            if (invoice is not null)
            {
                _ = MarkPaidAsync(invoice);
            }
        });
        DeleteCommand = new RelayCommand<SaaSInvoice>(invoice =>
        {
            if (invoice is not null)
            {
                _ = DeleteAsync(invoice);
            }
        });
        SaveCommand = new AsyncRelayCommand(SaveAsync, () => IsEditing);
        CancelCommand = new RelayCommand(CancelEdit);
        RefreshCommand = new AsyncRelayCommand(LoadAsync);

        _ = LoadAsync();
    }

    public ObservableCollection<SaaSInvoice> Invoices { get; }
    public ObservableCollection<InvoiceTenantOption> Tenants { get; }
    public ObservableCollection<InvoicePlanOption> Plans { get; }
    public ObservableCollection<InvoiceStatusOption> StatusOptions { get; }
    public ObservableCollection<InvoiceStatusOption> FilterOptions { get; }

    public ICommand CreateCommand { get; }
    public ICommand EditCommand { get; }
    public ICommand MarkPaidCommand { get; }
    public ICommand DeleteCommand { get; }
    public ICommand SaveCommand { get; }
    public ICommand CancelCommand { get; }
    public ICommand RefreshCommand { get; }

    public string Search
    {
        get => _search;
        set => SetProperty(ref _search, value);
    }

    public InvoiceStatusOption Filter
    {
        get => _filter;
        set
        {
            if (SetProperty(ref _filter, value))
            {
                _ = LoadAsync();
            }
        }
    }

    public bool IsEditing
    {
        get => _isEditing;
        private set
        {
            if (SetProperty(ref _isEditing, value))
            {
                (SaveCommand as AsyncRelayCommand)?.RaiseCanExecuteChanged();
            }
        }
    }

    public bool IsCreating
    {
        get => _isCreating;
        private set
        {
            if (SetProperty(ref _isCreating, value))
            {
                OnPropertyChanged(nameof(IsEditableInvoice));
                OnPropertyChanged(nameof(SaveLabel));
            }
        }
    }

    public bool IsEditableInvoice => !IsCreating;
    public string SaveLabel => IsCreating ? "Buat Invoice" : "Simpan Invoice";

    public string EditingTenantName
    {
        get => _editingTenantName;
        private set => SetProperty(ref _editingTenantName, value);
    }

    public string EditingPlanName
    {
        get => _editingPlanName;
        private set => SetProperty(ref _editingPlanName, value);
    }

    public string EditingTitle
    {
        get => _editingTitle;
        private set => SetProperty(ref _editingTitle, value);
    }

    public InvoiceTenantOption? SelectedTenant
    {
        get => _selectedTenant;
        set => SetProperty(ref _selectedTenant, value);
    }

    public InvoicePlanOption? SelectedPlan
    {
        get => _selectedPlan;
        set
        {
            if (SetProperty(ref _selectedPlan, value) &&
                IsCreating &&
                value is not null &&
                string.IsNullOrWhiteSpace(Amount))
            {
                Amount = value.Price.ToString("0.##", CultureInfo.InvariantCulture);
            }
        }
    }

    public InvoiceStatusOption SelectedStatus
    {
        get => _selectedStatus;
        set => SetProperty(ref _selectedStatus, value);
    }

    public string Amount
    {
        get => _amount;
        set => SetProperty(ref _amount, value);
    }

    public string Notes
    {
        get => _notes;
        set => SetProperty(ref _notes, value);
    }

    public DateTime? DueDate
    {
        get => _dueDate;
        set => SetProperty(ref _dueDate, value);
    }

    public int TotalCount => _stats.Total;
    public int PaidCount => _stats.Paid;
    public int PendingCount => _stats.Pending;
    public int OverdueCount => _stats.Overdue;
    public string RevenueLabel => _stats.RevenueLabel;
    public string OutstandingLabel => _stats.OutstandingLabel;

    private async Task LoadAsync()
    {
        if (_loading)
        {
            return;
        }

        _loading = true;
        IsBusy = true;
        Invoices.Clear();

        var page = 1;
        var lastPage = 1;

        do
        {
            var query = new List<string> { $"page={page}" };
            if (!string.IsNullOrWhiteSpace(Search))
            {
                query.Add($"search={Uri.EscapeDataString(Search.Trim())}");
            }

            if (!string.IsNullOrWhiteSpace(Filter?.Key))
            {
                query.Add($"status={Uri.EscapeDataString(Filter.Key)}");
            }

            var result = await AppServices.Api.GetAsync($"invoices?{string.Join("&", query)}");
            if (!result.Success)
            {
                StatusMessage = result.StatusCode == 403
                    ? $"Akses ditolak. {AccessHint}"
                    : result.Message;
                break;
            }

            if (result.Data.ValueKind != JsonValueKind.Object)
            {
                StatusMessage = "Daftar invoice dari server tidak dikenali.";
                break;
            }

            if (page == 1)
            {
                ReadStats(result.Data);
            }

            if (result.Data.TryGetProperty("data", out var rows) && rows.ValueKind == JsonValueKind.Array)
            {
                foreach (var row in rows.EnumerateArray())
                {
                    Invoices.Add(Map(row));
                }
            }

            lastPage = ReadInt(result.Data, "last_page", 1);
            page++;
        }
        while (page <= lastPage && page <= 30);

        _loading = false;
        IsBusy = false;
        OnPropertyChanged(nameof(TotalCount));
        OnPropertyChanged(nameof(PaidCount));
        OnPropertyChanged(nameof(PendingCount));
        OnPropertyChanged(nameof(OverdueCount));
        OnPropertyChanged(nameof(RevenueLabel));
        OnPropertyChanged(nameof(OutstandingLabel));

        if (Invoices.Count == 0 && string.IsNullOrEmpty(StatusMessage))
        {
            StatusMessage = "Belum ada invoice.";
        }
    }

    private async Task BeginCreateAsync()
    {
        await EnsureMastersAsync();
        if (Tenants.Count == 0 || Plans.Count == 0)
        {
            return;
        }

        _editingId = 0;
        IsCreating = true;
        EditingTitle = "Buat Invoice";
        SelectedTenant = null;
        SelectedPlan = null;
        EditingTenantName = "";
        EditingPlanName = "";
        Amount = "";
        Notes = "";
        DueDate = DateTime.Today.AddDays(7);
        SelectedStatus = StatusOptions[1];
        IsEditing = true;
    }

    private void BeginEdit(SaaSInvoice invoice)
    {
        _editingId = invoice.Id;
        IsCreating = false;
        EditingTitle = $"Ubah Invoice · {invoice.InvoiceNumber}";
        EditingTenantName = invoice.TenantName;
        EditingPlanName = invoice.PlanName;
        SelectedTenant = null;
        SelectedPlan = null;
        Amount = invoice.Subtotal.ToString("0.##", CultureInfo.InvariantCulture);
        Notes = invoice.Notes ?? "";
        DueDate = invoice.DueAt;
        SelectedStatus = StatusOptions.FirstOrDefault(option => option.Key == invoice.DisplayStatus)
            ?? StatusOptions[1];
        IsEditing = true;
    }

    private void CancelEdit()
    {
        IsEditing = false;
        StatusMessage = "";
    }

    private async Task SaveAsync()
    {
        if (IsCreating)
        {
            await CreateAsync();
            return;
        }

        if (!TryParseAmount(Amount, out var amount) || amount < 0)
        {
            Ui.Error("Nominal dasar harus berupa angka 0 atau lebih.");
            return;
        }

        IsBusy = true;
        StatusMessage = "Menyimpan invoice...";
        var result = await AppServices.Api.PutAsync($"invoices/{_editingId}", new
        {
            amount,
            status = SelectedStatus.Key,
            due_at = DueDate?.ToString("yyyy-MM-dd"),
            notes = string.IsNullOrWhiteSpace(Notes) ? null : Notes.Trim(),
        });
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403 ? $"Akses ditolak. {AccessHint}" : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        IsEditing = false;
        await LoadAsync();
        StatusMessage = "Invoice diperbarui.";
    }

    private async Task CreateAsync()
    {
        if (SelectedTenant is null || SelectedPlan is null)
        {
            Ui.Error("Tenant dan paket wajib dipilih.");
            return;
        }

        decimal? amount = null;
        if (!string.IsNullOrWhiteSpace(Amount))
        {
            if (!TryParseAmount(Amount, out var parsed) || parsed < 0)
            {
                Ui.Error("Jumlah harus berupa angka 0 atau lebih.");
                return;
            }

            amount = parsed;
        }

        IsBusy = true;
        StatusMessage = "Membuat invoice...";
        var result = await AppServices.Api.PostAsync("invoices", new
        {
            tenant_id = SelectedTenant.Id,
            plan_id = SelectedPlan.Id,
            amount,
            notes = string.IsNullOrWhiteSpace(Notes) ? null : Notes.Trim(),
        });
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403 ? $"Akses ditolak. {AccessHint}" : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        IsEditing = false;
        await LoadAsync();
        StatusMessage = "Invoice dibuat.";
    }

    private async Task MarkPaidAsync(SaaSInvoice invoice)
    {
        if (!Ui.Confirm(
                $"Tandai invoice {invoice.InvoiceNumber} sebagai lunas? Langganan tenant akan diperbarui.",
                "Tandai Lunas"))
        {
            return;
        }

        IsBusy = true;
        var result = await AppServices.Api.PostAsync(
            $"invoices/{invoice.Id}/pay",
            new { payment_method = "bank_transfer" });
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403 ? $"Akses ditolak. {AccessHint}" : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        await LoadAsync();
        StatusMessage = $"Invoice {invoice.InvoiceNumber} ditandai lunas.";
        _ = AppServices.Subscription.RefreshAsync();
    }

    private async Task DeleteAsync(SaaSInvoice invoice)
    {
        if (!Ui.Confirm($"Hapus invoice {invoice.InvoiceNumber}?", "Hapus Invoice"))
        {
            return;
        }

        IsBusy = true;
        var result = await AppServices.Api.DeleteAsync($"invoices/{invoice.Id}");
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403 ? $"Akses ditolak. {AccessHint}" : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        if (_editingId == invoice.Id)
        {
            IsEditing = false;
        }

        await LoadAsync();
        StatusMessage = $"Invoice {invoice.InvoiceNumber} dihapus.";
    }

    private async Task EnsureMastersAsync()
    {
        if (Tenants.Count > 0 && Plans.Count > 0)
        {
            return;
        }

        var tenantRows = await AppServices.Api.GetAllPagesAsync("tenants");
        Tenants.Clear();
        foreach (var row in tenantRows)
        {
            var id = (long)ReadNumber(row, "id");
            if (id > 0)
            {
                Tenants.Add(new InvoiceTenantOption { Id = id, Name = ReadString(row, "name") });
            }
        }

        var plansResult = await AppServices.Api.GetAsync("plans");
        Plans.Clear();
        if (plansResult.Success && plansResult.Data.ValueKind == JsonValueKind.Array)
        {
            foreach (var row in plansResult.Data.EnumerateArray())
            {
                var id = (long)ReadNumber(row, "id");
                if (id > 0)
                {
                    Plans.Add(new InvoicePlanOption
                    {
                        Id = id,
                        Name = ReadString(row, "name"),
                        Price = ReadNumber(row, "price"),
                    });
                }
            }
        }

        if (Tenants.Count == 0 || Plans.Count == 0)
        {
            var message = plansResult.StatusCode == 403
                ? $"Akses ditolak. {AccessHint}"
                : "Data tenant atau paket belum tersedia di server.";
            StatusMessage = message;
            Ui.Error(message);
        }
    }

    private void ReadStats(JsonElement data)
    {
        if (!data.TryGetProperty("stats", out var stats) || stats.ValueKind != JsonValueKind.Object)
        {
            return;
        }

        _stats.Total = ReadInt(stats, "total");
        _stats.Paid = ReadInt(stats, "paid");
        _stats.Pending = ReadInt(stats, "pending");
        _stats.Overdue = ReadInt(stats, "overdue");
        _stats.TotalRevenue = ReadNumber(stats, "total_revenue");
        _stats.Outstanding = ReadNumber(stats, "outstanding");
    }

    private static SaaSInvoice Map(JsonElement element) => new()
    {
        Id = (long)ReadNumber(element, "id"),
        InvoiceNumber = ReadString(element, "invoice_number"),
        TenantName = ReadRelationName(element, "tenant"),
        PlanName = ReadRelationName(element, "plan"),
        Subtotal = ReadNumber(element, "subtotal"),
        TaxAmount = ReadNumber(element, "tax_amount"),
        Total = ReadNumber(element, "total"),
        Status = ReadString(element, "status"),
        IssuedAt = ReadDate(element, "issued_at"),
        DueAt = ReadDate(element, "due_at"),
        PaidAt = ReadDate(element, "paid_at"),
        Notes = ReadString(element, "notes"),
        PaymentMethod = ReadString(element, "payment_method"),
    };

    private static string ReadRelationName(JsonElement element, string property) =>
        element.ValueKind == JsonValueKind.Object &&
        element.TryGetProperty(property, out var relation) &&
        relation.ValueKind == JsonValueKind.Object
            ? ReadString(relation, "name")
            : "";

    private static string ReadString(JsonElement element, string property) =>
        element.ValueKind == JsonValueKind.Object &&
        element.TryGetProperty(property, out var value) &&
        value.ValueKind == JsonValueKind.String
            ? value.GetString() ?? ""
            : "";

    private static decimal ReadNumber(JsonElement element, string property)
    {
        if (element.ValueKind != JsonValueKind.Object || !element.TryGetProperty(property, out var value))
        {
            return 0m;
        }

        return value.ValueKind switch
        {
            JsonValueKind.Number => value.TryGetDecimal(out var number) ? number : 0m,
            JsonValueKind.String => decimal.TryParse(
                value.GetString(),
                NumberStyles.Any,
                CultureInfo.InvariantCulture,
                out var parsed) ? parsed : 0m,
            _ => 0m,
        };
    }

    private static int ReadInt(JsonElement element, string property, int fallback = 0)
    {
        var value = ReadNumber(element, property);
        return value == 0m && !(element.ValueKind == JsonValueKind.Object &&
                                element.TryGetProperty(property, out var raw) &&
                                raw.ValueKind == JsonValueKind.Number)
            ? fallback
            : (int)value;
    }

    private static DateTime? ReadDate(JsonElement element, string property)
    {
        var raw = ReadString(element, property);
        return DateTime.TryParse(raw, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var parsed)
            ? parsed
            : null;
    }

    private static bool TryParseAmount(string? text, out decimal value)
    {
        value = 0m;
        if (string.IsNullOrWhiteSpace(text))
        {
            return false;
        }

        var raw = text.Trim().Replace("Rp", "", StringComparison.OrdinalIgnoreCase).Replace(" ", "");
        return decimal.TryParse(raw, NumberStyles.Number, CultureInfo.CurrentCulture, out value)
               || decimal.TryParse(raw, NumberStyles.Number, CultureInfo.InvariantCulture, out value);
    }
}
