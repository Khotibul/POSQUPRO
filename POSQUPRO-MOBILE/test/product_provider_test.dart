import 'package:flutter_test/flutter_test.dart';
import 'package:posqupro_mobile/models/product.dart';
import 'package:posqupro_mobile/providers/product_provider.dart';

/// Katalog palsu: dua halaman berisi dua produk masing-masing, tanpa jaringan.
class _FakeCatalog {
  _FakeCatalog(this.pages);

  final List<List<Map<String, dynamic>>> pages;
  int calls = 0;

  Future<Map<String, dynamic>> fetch(
    String endpoint, {
    Map<String, String>? queryParams,
  }) async {
    calls++;
    final page = int.tryParse(queryParams?['page'] ?? '1') ?? 1;
    final items = page <= pages.length ? pages[page - 1] : <Map<String, dynamic>>[];
    return {
      'success': true,
      'data': {
        'data': items,
        'current_page': page,
        'last_page': pages.length,
        'per_page': 2,
        'total': pages.expand((e) => e).length,
      },
    };
  }
}

Map<String, dynamic> _product({
  required int id,
  required String name,
  String? sku,
  String? barcode,
  int stock = 0,
  String? type,
  int? categoryId,
  bool isActive = true,
}) {
  return {
    'id': id,
    'name': name,
    'sku': sku,
    'barcode': barcode,
    'stock': stock,
    'type': type,
    'category_id': categoryId,
    'is_active': isActive,
  };
}

List<List<Map<String, dynamic>>> _defaultPages() => [
      [
        _product(
          id: 1,
          name: 'Kopi Susu',
          sku: 'SKU-KOPI',
          barcode: '8990001',
          stock: 10,
          categoryId: 1,
        ),
        _product(
          id: 2,
          name: 'Teh Manis',
          sku: 'SKU-TEH',
          barcode: '8990002',
          stock: 5,
          categoryId: 1,
        ),
      ],
      [
        _product(
          id: 3,
          name: 'Jasa Servis',
          sku: 'SKU-JASA',
          stock: 3,
          type: 'service',
          categoryId: 2,
        ),
        _product(
          id: 4,
          name: 'Roti Bakar',
          sku: 'SKU-ROTI',
          stock: 7,
          categoryId: 2,
          isActive: false,
        ),
      ],
    ];

Future<ProductProvider> _loadedProvider() async {
  final catalog = _FakeCatalog(_defaultPages());
  final provider = ProductProvider(fetcher: catalog.fetch);
  await provider.loadAllProductsForPos();
  return provider;
}

Product _byId(ProductProvider provider, int id) =>
    provider.products.firstWhere((p) => p.id == id);

void main() {
  group('applyStockUpdate', () {
    test('mengurangi stok lokal dan menjumlahkan item produk yang sama',
        () async {
      final provider = await _loadedProvider();

      provider.applyStockUpdate([
        {'product_id': 1, 'quantity': 2},
        {'product_id': 1, 'quantity': 3},
        {'product_id': 2, 'quantity': 2},
      ]);

      expect(_byId(provider, 1).stock, 5);
      expect(_byId(provider, 2).stock, 3);
    });

    test('stok tidak turun di bawah nol', () async {
      final provider = await _loadedProvider();

      provider.applyStockUpdate([
        {'product_id': 2, 'quantity': 9},
      ]);

      expect(_byId(provider, 2).stock, 0);
    });

    test('produk bertipe service tidak dikurangi stoknya', () async {
      final provider = await _loadedProvider();

      provider.applyStockUpdate([
        {'product_id': 3, 'quantity': 1},
      ]);

      expect(_byId(provider, 3).stock, 3);
    });

    test('item tanpa product_id atau quantity tidak valid diabaikan', () async {
      final provider = await _loadedProvider();
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.applyStockUpdate([]);
      provider.applyStockUpdate([
        {'quantity': 2},
        {'product_id': 1, 'quantity': 0},
        {'product_id': 1, 'quantity': -3},
        {'product_id': 99, 'quantity': 1},
      ]);

      expect(notifications, 0);
      expect(_byId(provider, 1).stock, 10);
    });

    test('perubahan stok tetap menghormati filter pencarian yang aktif',
        () async {
      final provider = await _loadedProvider();
      provider.search('roti');

      provider.applyStockUpdate([
        {'product_id': 1, 'quantity': 1},
      ]);

      // Roti Bakar nonaktif, jadi hasil filter tetap kosong meski stok berubah.
      expect(provider.products, isEmpty);

      provider.search('kopi');
      expect(_byId(provider, 1).stock, 9);
    });
  });

  group('filter pencarian produk', () {
    test('mencocokkan nama, SKU, dan barcode tanpa peduli huruf besar',
        () async {
      final provider = await _loadedProvider();

      provider.search('KOPI');
      expect(provider.products.map((p) => p.id), [1]);

      provider.search('sku-teh');
      expect(provider.products.map((p) => p.id), [2]);

      provider.search('8990001');
      expect(provider.products.map((p) => p.id), [1]);
    });

    test('produk nonaktif tidak pernah muncul di hasil pencarian', () async {
      final provider = await _loadedProvider();

      provider.search('roti');

      expect(provider.products, isEmpty);
    });

    test('query kosong menampilkan semua produk aktif', () async {
      final provider = await _loadedProvider();

      provider.search('kopi');
      provider.search('   ');

      expect(provider.products.map((p) => p.id), [1, 2, 3]);
    });

    test('filter kategori digabung dengan pencarian', () async {
      final provider = await _loadedProvider();

      provider.filterByCategory(2);
      expect(provider.products.map((p) => p.id), [3]);

      provider.search('jasa');
      expect(provider.products.map((p) => p.id), [3]);

      provider.search('kopi');
      expect(provider.products, isEmpty);

      provider.filterByCategory(null);
      expect(provider.products.map((p) => p.id), [1]);
    });

    test('query sama tidak memicu notify ulang', () async {
      final provider = await _loadedProvider();
      provider.search('kopi');

      var notifications = 0;
      provider.addListener(() => notifications++);
      provider.search('  KOPI ');

      expect(notifications, 0);
      expect(provider.products.map((p) => p.id), [1]);
    });

    test('katalog penuh dipakai ulang tanpa memuat ulang berkali-kali',
        () async {
      final catalog = _FakeCatalog(_defaultPages());
      final provider = ProductProvider(fetcher: catalog.fetch);

      await provider.loadAllProductsForPos();
      final callsAfterFirstLoad = catalog.calls;
      await provider.loadAllProductsForPos();

      expect(callsAfterFirstLoad, 2);
      expect(catalog.calls, callsAfterFirstLoad);
    });
  });
}
