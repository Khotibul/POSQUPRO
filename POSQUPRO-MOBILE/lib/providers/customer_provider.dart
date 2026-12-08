import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../models/customer.dart';
import '../models/paginated_response.dart';

class CustomerProvider extends ChangeNotifier {
  final ApiService _api = ApiService();

  List<Customer> _customers = [];
  bool _isLoading = false;
  bool _hasMore = true;
  int _currentPage = 1;
  String _searchQuery = '';
  String? _error;
  bool _refreshQueued = false;
  DateTime? _allLoadedAt;

  /// Daftar pelanggan lengkap dipakai ulang sebentar agar membuka kasir tidak
  /// selalu menarik seluruh halaman pelanggan.
  static const Duration _allTtl = Duration(minutes: 5);

  List<Customer> get customers => _customers;
  bool get isLoading => _isLoading;
  bool get hasMore => _hasMore;
  String? get error => _error;

  /// Memuat semua pelanggan agar pencarian di checkout tidak terbatas
  /// pada 15 pelanggan pertama.
  Future<void> loadAllCustomers() async {
    if (_isLoading) return;

    final loadedAt = _allLoadedAt;
    if (loadedAt != null &&
        _customers.isNotEmpty &&
        DateTime.now().difference(loadedAt) < _allTtl) {
      return;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final all = <Customer>[];
      var page = 1;
      var lastPage = 1;
      do {
        final res = await _api.get(ApiConstants.customers, queryParams: {
          'page': '$page',
          'per_page': '200',
        });
        if (res['success'] != true) {
          _error = res['message'] ?? 'Gagal memuat pelanggan';
          break;
        }
        final parsed = PaginatedResponse.fromJson(
          res['data'],
          (json) => Customer.fromJson(json),
        );
        all.addAll(parsed.data);
        lastPage = parsed.lastPage;
        if (parsed.data.isEmpty) break;
        page++;
      } while (page <= lastPage && page <= 100);

      if (all.isNotEmpty || _error == null) {
        _customers = all;
        _hasMore = false;
        _currentPage = lastPage + 1;
        _allLoadedAt = all.isEmpty ? null : DateTime.now();
      }
    } catch (e) {
      _error = 'Gagal memuat pelanggan';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadCustomers({bool refresh = false}) async {
    if (refresh) {
      // Antrekan bila request sebelumnya belum selesai, agar pencarian
      // terakhir tidak hilang dan daftar tidak berakhir kosong.
      if (_isLoading) {
        _refreshQueued = true;
        return;
      }
      _currentPage = 1;
      _hasMore = true;
      _customers = [];
    }
    if (!_hasMore || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final params = <String, String>{
        'page': _currentPage.toString(),
        'per_page': '50',
      };
      if (_searchQuery.isNotEmpty) params['search'] = _searchQuery;

      final res = await _api.get(ApiConstants.customers, queryParams: params);
      if (res['success'] == true) {
        final parsed = PaginatedResponse.fromJson(
          res['data'],
          (json) => Customer.fromJson(json),
        );
        if (refresh) {
          _customers = parsed.data;
          // Daftar halaman menggantikan daftar lengkap di memori.
          _allLoadedAt = null;
        } else {
          _customers.addAll(parsed.data);
        }
        _hasMore = parsed.hasMorePages;
        _currentPage++;
      } else {
        _error = res['message'];
      }
    } catch (e) {
      _error = 'Gagal memuat pelanggan';
    }

    _isLoading = false;
    notifyListeners();

    if (_refreshQueued) {
      _refreshQueued = false;
      await loadCustomers(refresh: true);
    }
  }

  Future<Customer?> createCustomer(Map<String, dynamic> data) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.post(ApiConstants.customers, body: data);
      if (res['success'] == true) {
        final customer = Customer.fromJson(ApiService.unwrapResource(res));
        _customers.insert(0, customer);
        _isLoading = false;
        notifyListeners();
        return customer;
      }
      _error = res['message'] ?? 'Gagal membuat pelanggan';
    } catch (e) {
      _error = 'Gagal membuat pelanggan';
    }

    _isLoading = false;
    notifyListeners();
    return null;
  }

  Future<Customer?> updateCustomer(int id, Map<String, dynamic> data) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.put('${ApiConstants.customers}/$id', body: data);
      if (res['success'] == true) {
        final customer = Customer.fromJson(ApiService.unwrapResource(res));
        final index = _customers.indexWhere((c) => c.id == id);
        if (index >= 0) _customers[index] = customer;
        _isLoading = false;
        notifyListeners();
        return customer;
      }
      _error = res['message'] ?? 'Gagal memperbarui pelanggan';
    } catch (e) {
      _error = 'Gagal memperbarui pelanggan';
    }

    _isLoading = false;
    notifyListeners();
    return null;
  }

  Future<bool> deleteCustomer(int id) async {
    try {
      final res = await _api.delete('${ApiConstants.customers}/$id');
      if (res['success'] == true) {
        _customers.removeWhere((c) => c.id == id);
        notifyListeners();
        return true;
      }
      _error = res['message'];
    } catch (e) {
      _error = 'Gagal menghapus pelanggan';
    }
    notifyListeners();
    return false;
  }

  void search(String query) {
    _searchQuery = query;
    loadCustomers(refresh: true);
  }
}
