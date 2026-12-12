using System.Collections.ObjectModel;
using System.Globalization;
using System.Text.Json;
using System.Windows.Input;
using Posqupro.Desktop.Models;
using Posqupro.Desktop.Services;

namespace Posqupro.Desktop.ViewModels;

/// <summary>
/// Paket (plans) editor, mirroring the website /billing/plans page: price, quotas,
/// active flag and the plan feature list.
/// </summary>
public sealed class PlansViewModel : ViewModelBase
{
    private const string AccessHint =
        "Halaman Paket hanya dapat diubah oleh Super Admin platform melalui akun website.";

    private bool _isEditing;
    private long _editingId;
    private string _editingTitle = "Tambah Paket";
    private string _name = "";
    private string _slug = "";
    private string _description = "";
    private string _price = "0";
    private string _priceYearly = "0";
    private string _trialDays = "30";
    private string _maxUsers = "3";
    private string _maxProducts = "1000";
    private string _maxCustomers = "500";
    private string _maxTransactionsPerMonth = "3000";
    private string _maxBranches = "1";
    private string _sortOrder = "0";
    private bool _isActive = true;

    public PlansViewModel()
    {
        Plans = [];
        FeatureOptions = [];
        foreach (var (key, label) in PlanFeatureCatalog.All)
        {
            FeatureOptions.Add(new PlanFeatureOption { Key = key, Label = label });
        }

        AddCommand = new RelayCommand(BeginAdd);
        EditCommand = new RelayCommand<PlanAdmin>(plan =>
        {
            if (plan is not null)
            {
                BeginEdit(plan);
            }
        });
        DeleteCommand = new RelayCommand<PlanAdmin>(plan =>
        {
            if (plan is not null)
            {
                _ = DeleteAsync(plan);
            }
        });
        SaveCommand = new AsyncRelayCommand(SaveAsync, () => IsEditing);
        CancelCommand = new RelayCommand(CancelEdit);
        RefreshCommand = new AsyncRelayCommand(LoadAsync);

        _ = LoadAsync();
    }

    public ObservableCollection<PlanAdmin> Plans { get; }
    public ObservableCollection<PlanFeatureOption> FeatureOptions { get; }

    public ICommand AddCommand { get; }
    public ICommand EditCommand { get; }
    public ICommand DeleteCommand { get; }
    public ICommand SaveCommand { get; }
    public ICommand CancelCommand { get; }
    public ICommand RefreshCommand { get; }

    public string EditingTitle
    {
        get => _editingTitle;
        private set => SetProperty(ref _editingTitle, value);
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

    public string Name { get => _name; set => SetProperty(ref _name, value); }
    public string Slug { get => _slug; set => SetProperty(ref _slug, value); }
    public string Description { get => _description; set => SetProperty(ref _description, value); }
    public string Price { get => _price; set => SetProperty(ref _price, value); }
    public string PriceYearly { get => _priceYearly; set => SetProperty(ref _priceYearly, value); }
    public string TrialDays { get => _trialDays; set => SetProperty(ref _trialDays, value); }
    public string MaxUsers { get => _maxUsers; set => SetProperty(ref _maxUsers, value); }
    public string MaxProducts { get => _maxProducts; set => SetProperty(ref _maxProducts, value); }
    public string MaxCustomers { get => _maxCustomers; set => SetProperty(ref _maxCustomers, value); }
    public string MaxTransactionsPerMonth { get => _maxTransactionsPerMonth; set => SetProperty(ref _maxTransactionsPerMonth, value); }
    public string MaxBranches { get => _maxBranches; set => SetProperty(ref _maxBranches, value); }
    public string SortOrder { get => _sortOrder; set => SetProperty(ref _sortOrder, value); }
    public bool IsActive { get => _isActive; set => SetProperty(ref _isActive, value); }

    private async Task LoadAsync()
    {
        IsBusy = true;
        var result = await AppServices.Api.GetAsync("plans");
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403
                ? $"Akses ditolak. {AccessHint}"
                : result.Message;
            return;
        }

        if (result.Data.ValueKind != JsonValueKind.Array)
        {
            StatusMessage = "Daftar paket dari server tidak dikenali.";
            return;
        }

        Plans.Clear();
        foreach (var element in result.Data.EnumerateArray())
        {
            Plans.Add(Map(element));
        }

        StatusMessage = $"{Plans.Count} paket tersedia.";
        OnPropertyChanged(nameof(Plans));
    }

    private void BeginAdd()
    {
        _editingId = 0;
        EditingTitle = "Tambah Paket";
        Name = "";
        Slug = "";
        Description = "";
        Price = "0";
        PriceYearly = "0";
        TrialDays = "30";
        MaxUsers = "3";
        MaxProducts = "1000";
        MaxCustomers = "500";
        MaxTransactionsPerMonth = "3000";
        MaxBranches = "1";
        SortOrder = "0";
        IsActive = true;
        SetFeatureSelection([]);
        IsEditing = true;
    }

    private void BeginEdit(PlanAdmin plan)
    {
        _editingId = plan.Id;
        EditingTitle = $"Ubah Paket · {plan.Name}";
        Name = plan.Name;
        Slug = plan.Slug;
        Description = plan.Description ?? "";
        Price = plan.Price.ToString("0.##", CultureInfo.InvariantCulture);
        PriceYearly = plan.PriceYearly.ToString("0.##", CultureInfo.InvariantCulture);
        TrialDays = plan.TrialDays.ToString(CultureInfo.InvariantCulture);
        MaxUsers = plan.MaxUsers.ToString(CultureInfo.InvariantCulture);
        MaxProducts = plan.MaxProducts.ToString(CultureInfo.InvariantCulture);
        MaxCustomers = plan.MaxCustomers.ToString(CultureInfo.InvariantCulture);
        MaxTransactionsPerMonth = plan.MaxTransactionsPerMonth.ToString(CultureInfo.InvariantCulture);
        MaxBranches = plan.MaxBranches.ToString(CultureInfo.InvariantCulture);
        SortOrder = plan.SortOrder.ToString(CultureInfo.InvariantCulture);
        IsActive = plan.IsActive;
        SetFeatureSelection(plan.Features);
        IsEditing = true;
    }

    private void CancelEdit()
    {
        IsEditing = false;
        StatusMessage = "";
    }

    private async Task SaveAsync()
    {
        if (string.IsNullOrWhiteSpace(Name))
        {
            Ui.Error("Nama paket wajib diisi.");
            return;
        }

        if (!TryParseNumber(Price, out var price) || price < 0)
        {
            Ui.Error("Harga bulanan harus berupa angka 0 atau lebih.");
            return;
        }

        if (!TryParseNumber(PriceYearly, out var priceYearly) || priceYearly < 0)
        {
            Ui.Error("Harga tahunan harus berupa angka 0 atau lebih.");
            return;
        }

        var payload = new
        {
            name = Name.Trim(),
            slug = string.IsNullOrWhiteSpace(Slug) ? null : Slug.Trim(),
            description = string.IsNullOrWhiteSpace(Description) ? null : Description.Trim(),
            price,
            price_yearly = priceYearly,
            trial_days = ParseInt(TrialDays),
            max_users = ParseInt(MaxUsers),
            max_products = ParseInt(MaxProducts),
            max_customers = ParseInt(MaxCustomers),
            max_transactions_per_month = ParseInt(MaxTransactionsPerMonth),
            max_branches = ParseInt(MaxBranches),
            sort_order = ParseInt(SortOrder),
            features = FeatureOptions.Where(option => option.IsSelected).Select(option => option.Key).ToList(),
            is_active = IsActive,
        };

        IsBusy = true;
        StatusMessage = "Menyimpan paket...";
        var result = _editingId == 0
            ? await AppServices.Api.PostAsync("plans", payload)
            : await AppServices.Api.PutAsync($"plans/{_editingId}", payload);
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403
                ? $"Akses ditolak. {AccessHint}"
                : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        var savedMessage = _editingId == 0 ? "Paket ditambahkan." : "Paket diperbarui.";
        IsEditing = false;
        await LoadAsync();
        StatusMessage = savedMessage;
        _ = AppServices.Subscription.RefreshAsync();
    }

    private async Task DeleteAsync(PlanAdmin plan)
    {
        if (!Ui.Confirm($"Hapus paket \"{plan.Name}\"?", "Hapus Paket"))
        {
            return;
        }

        IsBusy = true;
        var result = await AppServices.Api.DeleteAsync($"plans/{plan.Id}");
        IsBusy = false;

        if (!result.Success)
        {
            StatusMessage = result.StatusCode == 403
                ? $"Akses ditolak. {AccessHint}"
                : result.Message;
            Ui.Error(StatusMessage);
            return;
        }

        if (_editingId == plan.Id)
        {
            IsEditing = false;
        }

        await LoadAsync();
        StatusMessage = $"Paket {plan.Name} dihapus.";
        _ = AppServices.Subscription.RefreshAsync();
    }

    private void SetFeatureSelection(IEnumerable<string> selected)
    {
        var keys = selected.Select(key => key.Trim().ToLowerInvariant()).ToHashSet();
        foreach (var option in FeatureOptions)
        {
            option.IsSelected = keys.Contains(option.Key);
        }

        OnPropertyChanged(nameof(FeatureOptions));
    }

    private static PlanAdmin Map(JsonElement element) => new()
    {
        Id = (long)ReadNumber(element, "id"),
        Name = ReadString(element, "name"),
        Slug = ReadString(element, "slug"),
        Description = ReadString(element, "description"),
        Price = ReadNumber(element, "price"),
        PriceYearly = ReadNumber(element, "price_yearly"),
        TrialDays = (int)ReadNumber(element, "trial_days"),
        MaxUsers = (int)ReadNumber(element, "max_users"),
        MaxProducts = (int)ReadNumber(element, "max_products"),
        MaxCustomers = (int)ReadNumber(element, "max_customers"),
        MaxTransactionsPerMonth = (int)ReadNumber(element, "max_transactions_per_month"),
        MaxBranches = (int)ReadNumber(element, "max_branches"),
        SortOrder = (int)ReadNumber(element, "sort_order"),
        IsActive = ReadBool(element, "is_active"),
        TenantsCount = (int)ReadNumber(element, "tenants_count"),
        Features = ReadFeatures(element),
    };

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

    private static bool ReadBool(JsonElement element, string property)
    {
        if (element.ValueKind != JsonValueKind.Object || !element.TryGetProperty(property, out var value))
        {
            return false;
        }

        return value.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.Number => value.TryGetInt32(out var number) && number != 0,
            JsonValueKind.String => bool.TryParse(value.GetString(), out var parsed) && parsed,
            _ => false,
        };
    }

    private static List<string> ReadFeatures(JsonElement element)
    {
        if (element.ValueKind != JsonValueKind.Object ||
            !element.TryGetProperty("features", out var features) ||
            features.ValueKind != JsonValueKind.Array)
        {
            return [];
        }

        return features.EnumerateArray()
            .Where(item => item.ValueKind == JsonValueKind.String)
            .Select(item => (item.GetString() ?? "").Trim().ToLowerInvariant())
            .Where(item => item.Length > 0)
            .ToList();
    }

    private static bool TryParseNumber(string? text, out decimal value)
    {
        value = 0m;
        if (string.IsNullOrWhiteSpace(text))
        {
            return true;
        }

        var raw = text.Trim().Replace("Rp", "", StringComparison.OrdinalIgnoreCase).Replace(" ", "");
        return decimal.TryParse(raw, NumberStyles.Number, CultureInfo.CurrentCulture, out value)
               || decimal.TryParse(raw, NumberStyles.Number, CultureInfo.InvariantCulture, out value);
    }

    private static int ParseInt(string? text) =>
        TryParseNumber(text, out var value) ? (int)value : 0;
}
