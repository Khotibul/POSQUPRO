import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../models/product.dart';
import '../models/category.dart';
import '../models/paginated_response.dart';

/// Seam untuk pengujian: produksi memakai `ApiService().get`, test bisa
/// menyuntikkan respons palsu tanpa jaringan.
typedef ProductFetcher = Future<Map<String, dynamic>> Function(
  String endpoint, {
  Map<String, String>? queryParams,
});

class ProductProvider extends ChangeNotifier {
  ProductProvider({ProductFetcher? fetcher})
      : _fetch = fetcher ?? ApiService().get;

  final ProductFetcher _fetch;

  List<Product> _products = [];
  List<Category> _categories = [];
  List<Product> _filteredProducts = [];
  bool _isLoading = false;
  bool _refreshQueued = false;
  bool _hasMore = true;
  int _currentPage = 1;

  /// Filter lokal untuk kasir (katalog penuh sudah ada di memori).
  String _searchQuery = '';

  /// Filter yang dikirim ke server untuk daftar berpaginasi.
  String _serverSearch = '';
  int? _selectedCategoryId;
  String? _error;

  List<Product> get products => _filteredProducts;
  List<Category> get categories => _categories;
  bool get isLoading => _isLoading;
  bool get hasMore => _hasMore;
  String? get error => _error;
  int? get selectedCategoryId => _selectedCategoryId;

  bool _catalogLoaded = false;
  DateTime? _catalogLoadedAt;
  Future<void>? _catalogLoad;

  /// Katalog penuh dipakai ulang selama masih segar supaya membuka kasir
  /// tidak selalu memicu puluhan request.
  static const Duration _catalogTtl = Duration(minutes: 3);

  /// Memuat seluruh katalog (bukan hanya halaman pertama) untuk kasir.
  /// Pencarian di layar kasir menjadi akurat untuk semua produk, termasuk
  /// SKU/barcode yang berada di halaman berikutnya.
  Future<void> loadAllProductsForPos({bool force = false}) {
    // Panggilan saat pemuatan masih berjalan berbagi future yang sama agar
    // tidak ada dua rangkaian request paralel yang saling menimpa data.
    final inFlight = _catalogLoad;
    if (inFlight != null) return inFlight;

    final loadedAt = _catalogLoadedAt;
    final isFresh = _catalogLoaded &&
        _products.isNotEmpty &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < _catalogTtl;
    if (!force && isFresh) return Future.value();

    final future = _loadAllProductsForPos().whenComplete(() {
      _catalogLoad = null;
    });
    _catalogLoad = future;
    return future;
  }

  Future<void> _loadAllProductsForPos() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final all = <Product>[];
      var page = 1;
      var lastPage = 1;
      // Empat halaman sekaligus: memuat 34 ribu produk turun dari ratusan
      // putaran berurutan menjadi puluhan, tanpa membanjiri server.
      const batchSize = 4;
      while (page <= lastPage && page <= 200) {
        final batchEnd =
            page + batchSize - 1 <= lastPage ? page + batchSize - 1 : lastPage;
        final pages = <Future<PaginatedResponse<Product>?>>[
          for (var p = page; p <= batchEnd; p++) _fetchProductsPage(p),
        ];
        final results = await Future.wait(pages);

        var stop = false;
        for (final parsed in results) {
          if (parsed == null) {
            stop = true;
            break;
          }
          all.addAll(parsed.data);
          lastPage = parsed.lastPage;
          if (parsed.data.isEmpty) {
            stop = true;
            break;
          }
        }
        if (stop) break;
        page = batchEnd + 1;
      }

      if (all.isNotEmpty || _error == null) {
        _products = all;
        _serverSearch = '';
        _currentPage = lastPage + 1;
        _hasMore = false;
        _catalogLoaded = all.isNotEmpty;
        _catalogLoadedAt = all.isEmpty ? null : DateTime.now();
        _applyFilter();
      }
    } catch (e) {
      _error = 'Gagal memuat produk';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<PaginatedResponse<Product>?> _fetchProductsPage(int page) async {
    final res = await _fetch(ApiConstants.products, queryParams: {
      'page': '$page',
      'per_page': '200',
    });
    if (res['success'] != true) {
      _error = res['message'] ?? 'Gagal memuat produk';
      return null;
    }
    return PaginatedResponse.fromJson(
      res['data'],
      (json) => Product.fromJson(json),
    );
  }

  /// Kurangi stok lokal setelah transaksi berhasil, sebagai pengganti memuat
  /// ulang seluruh katalog yang memakan banyak request dan membuat kasir
  /// menunggu. Server tetap menjadi penentu stok akhir saat transaksi dibuat.
  void applyStockUpdate(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return;
    final sold = <int, int>{};
    for (final item in items) {
      final id = (item['product_id'] as num?)?.toInt();
      final qty = (item['quantity'] as num?)?.toInt() ?? 0;
      if (id == null || qty <= 0) continue;
      sold[id] = (sold[id] ?? 0) + qty;
    }
    if (sold.isEmpty) return;

    var changed = false;
    _products = _products.map((product) {
      final qty = sold[product.id];
      if (qty == null || product.type == 'service') return product;
      changed = true;
      return product.copyWith(stock: (product.stock - qty).clamp(0, 1 << 31));
    }).toList();

    if (!changed) return;
    _applyFilter();
    notifyListeners();
  }

  Future<void> loadProducts({bool refresh = false}) async {
    if (refresh) {
      // Jangan buang refresh saat request sebelumnya masih berjalan; antrekan
      // agar produk/foto yang baru diunggah tetap muncul setelah request itu
      // selesai.
      if (_isLoading) {
        _refreshQueued = true;
        return;
      }
      _currentPage = 1;
      _hasMore = true;
      _products = [];
    }

    if (!_hasMore || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final params = <String, String>{
        'page': _currentPage.toString(),
        'per_page': '20',
      };
      if (_serverSearch.isNotEmpty) params['search'] = _serverSearch;
      if (_selectedCategoryId != null) {
        params['category_id'] = _selectedCategoryId.toString();
      }

      final res = await _fetch(ApiConstants.products, queryParams: params);

      if (res['success'] == true) {
        final parsed = PaginatedResponse.fromJson(
          res['data'],
          (json) => Product.fromJson(json),
        );
        if (refresh) {
          // Daftar halaman menggantikan katalog penuh di memori; tandai katalog
          // tidak lagi lengkap agar kasir memuat ulang saat dibuka.
          _products = parsed.data;
          _catalogLoaded = false;
          _catalogLoadedAt = null;
        } else {
          _products.addAll(parsed.data);
        }
        _hasMore = parsed.hasMorePages;
        _currentPage++;
        _applyFilter();
      } else {
        _error = res['message'];
      }
    } catch (e) {
      _error = 'Gagal memuat produk';
    }

    _isLoading = false;
    notifyListeners();

    if (_refreshQueued) {
      _refreshQueued = false;
      await loadProducts(refresh: true);
    }
  }

  Future<void> loadCategories() async {
    try {
      final res =
          await _fetch(ApiConstants.categories, queryParams: {'per_page': '200'});
      if (res['success'] == true) {
        final items = (res['data']['data'] as List<dynamic>? ?? [])
            .map((e) => Category.fromJson(e))
            .toList();
        _categories = items;
        notifyListeners();
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> _units = [];
  List<Map<String, dynamic>> _taxes = [];
  List<Map<String, dynamic>> _suppliers = [];
  bool _masterLoaded = false;

  List<Map<String, dynamic>> get units => _units;
  List<Map<String, dynamic>> get taxes => _taxes;
  List<Map<String, dynamic>> get suppliers => _suppliers;

  Future<void> loadMasterData({bool force = false}) async {
    if (_masterLoaded && !force) return;
    try {
      final results = await Future.wait([
        _fetch(ApiConstants.units),
        _fetch(ApiConstants.taxes),
        _fetch(ApiConstants.suppliers),
      ]);
      List<Map<String, dynamic>> parse(dynamic res) {
        if (res is! Map || res['success'] != true) return [];
        final data = res['data'];
        final list = data is Map ? (data['data'] ?? []) : data;
        return (list as List).map((e) => Map<String, dynamic>.from(e)).toList();
      }

      _units = parse(results[0]);
      _taxes = parse(results[1]);
      _suppliers = parse(results[2]);
      _masterLoaded = true;
      notifyListeners();
    } catch (_) {}
  }

  /// Pencarian: katalog penuh di memori disaring lokal (instan), sedangkan
  /// daftar berpaginasi mencari ke server agar produk di halaman berikutnya
  /// tetap ditemukan.
  void search(String query) {
    final normalized = query.trim().toLowerCase();

    // Selama katalog kasir sedang dimuat, saring lokal saja; katalog yang
    // datang akan langsung memakai filter ini.
    if (_catalogLoaded || _catalogLoad != null) {
      if (_searchQuery == normalized) return;
      _searchQuery = normalized;
      _applyFilter();
      notifyListeners();
      return;
    }

    if (_serverSearch == normalized) return;
    _serverSearch = normalized;
    _searchQuery = '';
    loadProducts(refresh: true);
  }

  void filterByCategory(int? categoryId) {
    final previous = _selectedCategoryId;
    _selectedCategoryId = categoryId;

    if (_catalogLoaded || _catalogLoad != null) {
      _applyFilter();
      notifyListeners();
      return;
    }

    if (previous == categoryId) return;
    loadProducts(refresh: true);
  }

  void _applyFilter() {
    _filteredProducts = _products.where((p) {
      if (!p.isActive) return false;
      if (_searchQuery.isNotEmpty && !p.matchesQuery(_searchQuery)) {
        return false;
      }
      if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) {
        return false;
      }
      return true;
    }).toList();
  }
}
