using System.Collections.ObjectModel;
using System.Windows.Input;
using Posqupro.Desktop.Models;
using Posqupro.Desktop.Services;

namespace Posqupro.Desktop.ViewModels;

/// <summary>
/// Daftar pembayaran yang tercatat dari transaksi kasir, mengikuti konsep menu
/// Pembayaran di aplikasi Android dan endpoint payments di website.
/// </summary>
public sealed class PaymentsViewModel : ViewModelBase
{
    private readonly List<Payment> _all = [];
    private string _search = "";
    private DateTime? _from = DateTime.Today.AddDays(-30);
    private DateTime? _to = DateTime.Today;

    public PaymentsViewModel()
    {
        Payments = [];
        RefreshCommand = new AsyncRelayCommand(LoadAsync);
        _ = LoadAsync();
    }

    public ObservableCollection<Payment> Payments { get; }
    public ICommand RefreshCommand { get; }

    public string Search
    {
        get => _search;
        set
        {
            if (SetProperty(ref _search, value))
            {
                ApplyFilter();
            }
        }
    }

    public DateTime? From
    {
        get => _from;
        set
        {
            if (SetProperty(ref _from, value))
            {
                ApplyFilter();
            }
        }
    }

    public DateTime? To
    {
        get => _to;
        set
        {
            if (SetProperty(ref _to, value))
            {
                ApplyFilter();
            }
        }
    }

    public int TotalCount => Payments.Count;
    public decimal TotalAmount => Payments.Sum(payment => payment.Amount);
    public int MethodCount => Payments.Select(payment => payment.Method).Distinct(StringComparer.OrdinalIgnoreCase).Count();

    private async Task LoadAsync()
    {
        _all.Clear();
        _all.AddRange(await AppServices.Queries.GetPaymentsAsync());
        ApplyFilter();
    }

    private void ApplyFilter()
    {
        var search = Search.Trim();

        var rows = _all.Where(payment =>
            (From is null || payment.CreatedAt is null || payment.CreatedAt.Value.Date >= From.Value.Date) &&
            (To is null || payment.CreatedAt is null || payment.CreatedAt.Value.Date <= To.Value.Date) &&
            (search.Length == 0 ||
             payment.Method.Contains(search, StringComparison.OrdinalIgnoreCase) ||
             (payment.ReferenceNo?.Contains(search, StringComparison.OrdinalIgnoreCase) ?? false)));

        Payments.Clear();
        foreach (var payment in rows)
        {
            Payments.Add(payment);
        }

        StatusMessage = $"{TotalCount} pembayaran · Rp {TotalAmount:N0}";
        OnPropertyChanged(nameof(TotalCount));
        OnPropertyChanged(nameof(TotalAmount));
        OnPropertyChanged(nameof(MethodCount));
    }
}
