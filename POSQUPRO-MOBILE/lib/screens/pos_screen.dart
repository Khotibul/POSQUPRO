import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/printer/bluetooth_printer_service.dart';
import '../core/printer/receipt_builder.dart';
import '../core/theme.dart';
import '../providers/product_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/customer_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/transaction.dart';
import '../widgets/pressable.dart';
import '../widgets/product_image.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  int? _selectedCategoryId;
  bool _restoredPark = false;
  int? _restoredCustomerId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Muat seluruh katalog, bukan hanya 15 produk pertama, agar pencarian
      // dan barcode di kasir selalu menemukan produk yang tepat.
      context.read<ProductProvider>().loadAllProductsForPos();
      context.read<ProductProvider>().loadCategories();
      context.read<CustomerProvider>().loadAllCustomers();
      context.read<SettingsProvider>().loadPublicSettings();
      await _maybeRestoreParked();
    });
  }

  Future<void> _maybeRestoreParked() async {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is! Map || _restoredPark) return;
    _restoredPark = true;
    final items = (args['items'] as List?) ?? [];
    if (items.isEmpty) return;
    final products = context.read<ProductProvider>();
    final cart = context.read<CartProvider>();
    cart.clear();

    final rows = items.whereType<Map>().toList();
    // Ambil semua produk sekaligus, bukan satu per satu, agar keranjang
    // tertahan pulih dalam satu putaran jaringan.
    final api = ApiService();
    final resolved = await Future.wait(rows.map((raw) async {
      final productId = raw['product_id'];
      try {
        final pres = await api.get('/v1/products/$productId');
        if (pres['success'] == true && pres['data'] is Map) {
          return Product.fromJson(ApiService.unwrapResource(pres));
        }
      } catch (_) {}
      return products.products.where((p) => p.id == productId).firstOrNull;
    }));

    if (!mounted) return;
    var isFirst = true;
    for (var index = 0; index < rows.length; index++) {
      final raw = rows[index];
      final product = resolved[index];
      if (product == null) continue;
      cart.addItem(product);
      final qty = (raw['quantity'] as num?)?.toInt() ?? 1;
      final price = (raw['unit_price'] as num?)?.toDouble() ?? product.sellingPrice;
      cart.updateQuantity(product.id, qty);
      cart.updatePrice(product.id, price);
      var disc = (raw['discount'] as num?)?.toDouble() ?? 0;
      // Diskon transaksi level (dibuat web) dialihkan ke baris pertama
      // agar total tetap sama dan tidak terhitung ganda.
      if (isFirst) {
        disc += (args['discount'] as num?)?.toDouble() ?? 0;
      }
      isFirst = false;
      if (disc > 0) cart.updateDiscount(product.id, disc);
    }
    _restoredCustomerId = (args['customer_id'] as num?)?.toInt();
    // Park hanya dihapus jika minimal satu item berhasil dipulihkan, agar
    // transaksi tidak hilang saat produknya sudah tidak tersedia.
    final parkId = args['parkId'];
    if (parkId != null && cart.items.isNotEmpty) {
      try {
        await ApiService().delete('/v1/parked-transactions/$parkId');
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keranjang dipulihkan dari transaksi tertahan'), backgroundColor: AppColors.success),
      );
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = context.watch<ProductProvider>();
    final cart = context.watch<CartProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Kasir', style: TextStyle(fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 21),
            tooltip: 'Muat ulang produk',
            onPressed: _reloadProducts,
          ),
          if (cart.items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.pause_circle_outline_rounded, size: 22),
              tooltip: 'Tahan transaksi',
              onPressed: () => _parkCart(context),
            ),
          if (cart.items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 22),
              onPressed: () => _confirmClearCart(context, cart),
              tooltip: 'Kosongkan',
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            color: Colors.white,
            child: TextField(
              controller: _searchController,
              onChanged: (v) {
                setState(() {});
                // Tunda penyaringan sebentar: mengetik cepat tidak perlu
                // memfilter ribuan produk pada setiap karakter.
                _searchDebounce?.cancel();
                _searchDebounce =
                    Timer(const Duration(milliseconds: 250), () => products.search(v));
              },
              onSubmitted: _submitSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nama / SKU / barcode...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                prefixIconConstraints: const BoxConstraints(minWidth: 40),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          products.search('');
                          setState(() {});
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                filled: true,
                fillColor: AppColors.surface,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                _buildCategoryChip(null, 'Semua'),
                ...products.categories.map((c) => _buildCategoryChip(c.id, c.name)),
              ],
            ),
          ),
          Expanded(
            child: products.isLoading && products.products.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : products.error != null && products.products.isEmpty
                    ? _buildConnectionState(products)
                    : products.products.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: products.products.length,
                        itemBuilder: (context, index) {
                          final p = products.products[index];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySurface,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: ProductImage(photo: p.photo, image: p.image, size: 48, radius: 10),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      const SizedBox(height: 2),
                                      Text(formatCurrency(p.sellingPrice), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
                                      const SizedBox(height: 2),
                                      Text(p.type == 'service' ? 'Jasa' : 'Stok: ${p.stock}', style: TextStyle(fontSize: 11, color: p.isLowStock && p.type != 'service' ? AppColors.danger : AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                PressableScale(
                                  onTap: p.type == 'service' || p.stock > 0 ? () => _addToCart(context, p) : null,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      gradient: p.type == 'service' || p.stock > 0 ? AppGradients.gold : null,
                                      color: p.type == 'service' || p.stock > 0 ? null : AppColors.textMuted.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
          if (cart.items.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Text('Keranjang', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.primarySurface, borderRadius: BorderRadius.circular(999)),
                        child: Text('${cart.itemCount} item', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _openCartEditor(context),
                        child: const Text('Edit', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...cart.items.take(3).map((item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(item.product.name, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            Text('x${item.quantity}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            const SizedBox(width: 8),
                            Text(formatCurrency(item.total), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )),
                  if (cart.items.length > 3)
                    Text('+${cart.items.length - 3} item lainnya', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: cart.items.isEmpty
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${cart.itemCount} item', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          Text(formatCurrency(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                        ],
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppGradients.gold,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                        boxShadow: AppShadows.gold,
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () => _openCheckout(context),
                        icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 20),
                        label: const Text('Bayar'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  void _reloadProducts() {
    context.read<ProductProvider>().loadAllProductsForPos(force: true);
    context.read<ProductProvider>().loadCategories();
  }

  void _submitSearch(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    final products = context.read<ProductProvider>();
    final matches = products.products;
    Product? exact;
    for (final p in matches) {
      if (p.barcode == query || p.sku == query) {
        exact = p;
        break;
      }
    }
    exact ??= matches.length == 1 ? matches.first : null;
    if (exact != null) {
      _addToCart(context, exact);
      _searchController.clear();
      products.search('');
      setState(() {});
    } else if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Produk "$query" tidak ditemukan'), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _confirmClearCart(BuildContext context, CartProvider cart) async {
    if (cart.items.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Kosongkan Keranjang?'),
        content: const Text('Semua item di keranjang akan dihapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kosongkan', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) cart.clear();
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: AppColors.primarySurface, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.search_off_rounded, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 12),
            const Text('Produk tidak ditemukan', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
              'Coba kata kunci lain atau pilih kategori berbeda.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionState(ProductProvider products) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: AppColors.warningLight, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.cloud_off_rounded, color: AppColors.warning, size: 28),
            ),
            const SizedBox(height: 12),
            const Text('Gagal memuat produk', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              products.error ?? 'Periksa koneksi internet Anda.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _reloadProducts,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(int? categoryId, String label) {
    final isSelected = _selectedCategoryId == categoryId;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : AppColors.textSecondary)),
        selected: isSelected,
        onSelected: (_) {
          setState(() => _selectedCategoryId = categoryId);
          context.read<ProductProvider>().filterByCategory(categoryId);
        },
        selectedColor: AppColors.primary,
        backgroundColor: Colors.white,
        side: BorderSide(color: isSelected ? AppColors.primary : AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  void _addToCart(BuildContext context, Product product) {
    final cart = context.read<CartProvider>();
    if (product.type != 'service') {
      final existing = cart.items.where((i) => i.product.id == product.id).fold<int>(0, (s, i) => s + i.quantity);
      if (existing + 1 > product.stock) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stok ${product.name} tidak cukup'), backgroundColor: AppColors.danger),
        );
        return;
      }
    }
    cart.addItem(product);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${product.name} ditambahkan'), duration: const Duration(seconds: 1), behavior: SnackBarBehavior.floating),
    );
  }

  void _openCartEditor(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CartEditorSheet(),
    );
  }

  void _openCheckout(BuildContext context) {
    final cart = context.read<CartProvider>();
    final customers = context.read<CustomerProvider>().customers;
    if (_restoredCustomerId != null) cart.setCustomerId(_restoredCustomerId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CheckoutSheet(cart: cart, customers: customers),
    );
  }

  Future<void> _parkCart(BuildContext context) async {
    final cart = context.read<CartProvider>();
    if (cart.items.isEmpty) return;
    final customers = context.read<CustomerProvider>().customers;
    int? parkCustomerId;
    final labelCtrl = TextEditingController(text: 'Keranjang ${DateTime.now().ddMMHHmm()}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Simpan Keranjang'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Nama simpanan'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: parkCustomerId,
                decoration: const InputDecoration(labelText: 'Pelanggan'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Pelanggan Umum')),
                  ...customers.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
                ],
                onChanged: (v) => setDialogState(() => parkCustomerId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      final api = ApiService();
      final body = {
        'customer_id': parkCustomerId,
        'items': cart.items
            .map((i) => {
                  'product_id': i.product.id,
                  'quantity': i.quantity,
                  'unit_price': i.unitPrice,
                  'discount': i.discount.clamp(0, i.subtotal).toDouble(),
                })
            .toList(),
        // Diskon sudah per-item di items; level transaksi 0 agar tidak dobel
        'discount': 0,
        'tax_amount': 0,
        'notes': labelCtrl.text.trim(),
      };
      final res = await api.post('/v1/parked-transactions', body: body);
      if (!context.mounted) return;
      if (res['success'] == true) {
        cart.clear();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaksi ditahan. Buka menu Ditahan untuk melanjutkan.'), backgroundColor: AppColors.success),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message'] ?? 'Gagal menahan transaksi'), backgroundColor: AppColors.danger),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }
}

extension on DateTime {
  String ddMMHHmm() => '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')} ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class _CartEditorSheet extends StatefulWidget {
  const _CartEditorSheet();

  @override
  State<_CartEditorSheet> createState() => _CartEditorSheetState();
}

class _CartEditorSheetState extends State<_CartEditorSheet> {
  /// Setelah harga diedit dan berbeda dari harga master, admin ditawari
  /// update harga produk (paralel Java "Update Harga Produk" dialog).
  void _onPriceChanged(CartItem item, String raw) {
    final cart = context.read<CartProvider>();
    final newPrice = double.tryParse(raw) ?? item.unitPrice;
    cart.updatePrice(item.product.id, newPrice);
    if (newPrice <= 0 || newPrice == item.product.sellingPrice) return;

    final auth = context.read<AuthProvider>();
    final role = (auth.user?.role ?? '').toLowerCase();
    const adminRoles = ['admin', 'owner', 'super admin', 'superadmin', 'administrator'];
    if (!adminRoles.contains(role)) return;

    final settings = context.read<SettingsProvider>();
    if (settings.getSetting('pos.editPrice.autoUpdate.enabled', defaultValue: 'true') == 'false') return;

    _showUpdatePriceDialog(item.product, newPrice);
  }

  Future<void> _showUpdatePriceDialog(Product product, double typedPrice) async {
    var updateCost = false;
    var cost = product.costPrice;
    var updateRetail = true;
    var retail = typedPrice;
    var updateWholesale = false;
    var wholesale = product.wholesalePrice;
    var minWholesale = product.minWholesale;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Update Harga Produk'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  'Harga di keranjang: ${formatCurrency(typedPrice)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
                const SizedBox(height: 12),
                _priceSection(
                  ctx: ctx,
                  setDialogState: setDialogState,
                  label: 'Harga Modal',
                  checked: updateCost,
                  onChecked: (v) => setDialogState(() => updateCost = v),
                  value: cost,
                  onValue: (v) => setDialogState(() => cost = v),
                ),
                _priceSection(
                  ctx: ctx,
                  setDialogState: setDialogState,
                  label: 'Harga Ecer',
                  checked: updateRetail,
                  onChecked: (v) => setDialogState(() => updateRetail = v),
                  value: retail,
                  onValue: (v) => setDialogState(() => retail = v),
                ),
                _priceSection(
                  ctx: ctx,
                  setDialogState: setDialogState,
                  label: 'Harga Grosir',
                  checked: updateWholesale,
                  onChecked: (v) => setDialogState(() => updateWholesale = v),
                  value: wholesale,
                  onValue: (v) => setDialogState(() => wholesale = v),
                  extra: updateWholesale
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: TextFormField(
                            initialValue: minWholesale > 0 ? '$minWholesale' : '',
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Min. Qty Grosir', isDense: true),
                            onFieldSubmitted: (v) => setDialogState(() => minWholesale = int.tryParse(v) ?? 0),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            TextButton(
              onPressed: () {
                if (!updateCost && !updateRetail && !updateWholesale) return;
                if (updateCost && cost <= 0) return;
                if (updateRetail && retail <= 0) return;
                if (updateWholesale && wholesale <= 0) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Update Harga'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;

    try {
      final api = ApiService();
      final res = await api.put('/v1/products/${product.id}', body: {
        'update_cost': updateCost,
        'cost_price': cost,
        'update_retail': updateRetail,
        'selling_price': retail,
        'update_wholesale': updateWholesale,
        'wholesale_price': wholesale,
        'min_wholesale': minWholesale,
      });
      if (!mounted) return;
      if (res['success'] == true) {
        // Paksa muat ulang agar harga baru langsung dipakai di keranjang.
        context.read<ProductProvider>().loadAllProductsForPos(force: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Harga produk diupdate'), backgroundColor: AppColors.success),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message'] ?? 'Gagal update harga'), backgroundColor: AppColors.danger),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal update harga: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Widget _priceSection({
    required BuildContext ctx,
    required StateSetter setDialogState,
    required String label,
    required bool checked,
    required ValueChanged<bool> onChecked,
    required double value,
    required ValueChanged<double> onValue,
    Widget? extra,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Checkbox(
                value: checked,
                onChanged: (v) => onChecked(v ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                child: const Text('UPDATE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.blue)),
              ),
            ],
          ),
          if (checked)
            TextFormField(
              initialValue: value.toStringAsFixed(0),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(prefixText: 'Rp ', isDense: true),
              onFieldSubmitted: (v) => onValue(double.tryParse(v) ?? 0),
            ),
          if (extra != null && checked) extra,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text('Edit Keranjang', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close_rounded, size: 22), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: cart.items.length,
              itemBuilder: (context, index) {
                final item = cart.items[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(item.product.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
                            onPressed: () {
                              cart.removeItem(item.product.id);
                              if (cart.items.isEmpty && mounted) Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => cart.updateQuantity(item.product.id, item.quantity - 1),
                            icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                          ),
                          SizedBox(
                            width: 48,
                            child: TextFormField(
                              initialValue: '${item.quantity}',
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 8)),
                              onFieldSubmitted: (v) => cart.updateQuantity(item.product.id, int.tryParse(v) ?? 1),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              if (item.product.type != 'service' && item.quantity + 1 > item.product.stock) return;
                              cart.updateQuantity(item.product.id, item.quantity + 1);
                            },
                            icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                          ),
                          const Spacer(),
                          const Text('Harga', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 110,
                            child: TextFormField(
                              initialValue: item.unitPrice.toStringAsFixed(0),
                              textAlign: TextAlign.right,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                prefixText: 'Rp ',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              ),
                              onFieldSubmitted: (v) => _onPriceChanged(item, v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Diskon', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              initialValue: item.discount.toStringAsFixed(0),
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                prefixText: 'Rp ',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              ),
                              onFieldSubmitted: (v) => cart.updateDiscount(item.product.id, double.tryParse(v) ?? 0),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(formatCurrency(item.total), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.primary)),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                        Text(formatCurrency(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Selesai'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutSheet extends StatefulWidget {
  final CartProvider cart;
  final List<Customer> customers;

  const _CheckoutSheet({required this.cart, required this.customers});

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  String _paymentMethod = 'cash';
  int? _selectedCustomerId;
  final _noteController = TextEditingController();
  final _paidController = TextEditingController();
  double _paid = 0;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomerId = widget.cart.customerId;
    _paid = widget.cart.total;
    _paidController.text = widget.cart.total.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _noteController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  double get _change => (_paid - widget.cart.total).clamp(0, double.infinity);
  bool get _isCredit => _paymentMethod == 'credit';

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text('Checkout', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 22),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pelanggan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButton<int?>(
                      value: _selectedCustomerId,
                      hint: const Text('Umum', style: TextStyle(fontSize: 13)),
                      isExpanded: true,
                      underline: const SizedBox(),
                      dropdownColor: Colors.white,
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Pelanggan Umum', style: TextStyle(fontSize: 13))),
                        ...widget.customers.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name, style: const TextStyle(fontSize: 13)))),
                      ],
                      onChanged: (v) => setState(() => _selectedCustomerId = v),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Metode Pembayaran', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildPaymentChip('cash', 'Tunai', Icons.money_rounded),
                      const SizedBox(width: 8),
                      _buildPaymentChip('card', 'Kartu', Icons.credit_card_rounded),
                      const SizedBox(width: 8),
                      _buildPaymentChip('qris', 'QRIS', Icons.qr_code_rounded),
                      const SizedBox(width: 8),
                      _buildPaymentChip('transfer', 'Transfer', Icons.account_balance_rounded),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _noteController,
                    decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  if (!_isCredit) ...[
                    const Text('Uang Diterima', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _paidController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(prefixText: 'Rp ', hintText: 'Jumlah uang'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      onChanged: (v) => setState(() => _paid = double.tryParse(v) ?? 0),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _quickCash('Uang Pas', widget.cart.total),
                        _quickCash('10rb', 10000),
                        _quickCash('20rb', 20000),
                        _quickCash('50rb', 50000),
                        _quickCash('100rb', 100000),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Kembalian', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                        Text(formatCurrency(_change), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.success)),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  _buildSummaryRow('Subtotal', formatCurrency(widget.cart.subtotal)),
                  _buildSummaryRow('Diskon', '-${formatCurrency(widget.cart.totalDiscount)}'),
                  const Divider(),
                  _buildSummaryRow('Total', formatCurrency(widget.cart.total), isBold: true),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: AppGradients.hero,
                  borderRadius: BorderRadius.circular(AppRadius.field),
                  boxShadow: AppShadows.soft,
                ),
                child: ElevatedButton.icon(
                  onPressed: _processing ? null : () => _processPayment(context),
                  icon: _processing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 20),
                  label: Text(_processing
                      ? 'Memproses...'
                      : 'Bayar ${formatCurrency(widget.cart.total)}'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickCash(String label, double amount) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () {
        setState(() {
          _paid = amount;
          _paidController.text = amount.toStringAsFixed(0);
        });
      },
    );
  }

  Widget _buildPaymentChip(String value, String label, IconData icon) {
    final isSelected = _paymentMethod == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _paymentMethod = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: isSelected ? Colors.white : AppColors.textMuted),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: isSelected ? Colors.white : AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: isBold ? FontWeight.w700 : FontWeight.w500, color: isBold ? AppColors.textPrimary : AppColors.textSecondary)),
          Text(value, style: TextStyle(fontSize: isBold ? 16 : 13, fontWeight: isBold ? FontWeight.w700 : FontWeight.w600, color: isBold ? AppColors.primary : AppColors.textPrimary)),
        ],
      ),
    );
  }

  Future<void> _processPayment(BuildContext context) async {
    // Tekan ganda tidak boleh membuat dua transaksi.
    if (_processing) return;

    final cart = context.read<CartProvider>();
    final txProvider = context.read<TransactionProvider>();
    final products = context.read<ProductProvider>();

    if (!_isCredit && _paid < widget.cart.total) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jumlah bayar kurang dari total'), backgroundColor: AppColors.danger),
      );
      return;
    }

    // Validasi cepat di perangkat; server tetap menjadi penentu akhir stok.
    for (final item in cart.items) {
      if (item.product.type != 'service' && item.quantity > item.product.stock) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Stok ${item.product.name} tidak cukup (tersedia ${item.product.stock})'),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }
    }

    final items = cart.items.map((item) => ({
      'product_id': item.product.id,
      'quantity': item.quantity,
      'unit_price': item.unitPrice,
      'discount': item.discount.clamp(0, item.subtotal).toDouble(),
    })).toList();

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final dialogContext = navigator.context;
    final soldItems = cart.items
        .map((item) => <String, dynamic>{
              'product_id': item.product.id,
              'quantity': item.quantity,
            })
        .toList();

    setState(() => _processing = true);

    final tx = await txProvider.createTransaction(
      type: 'sell',
      customerId: _selectedCustomerId,
      items: items,
      // Diskon sudah per-item di items; level transaksi 0 agar tidak dobel hitung
      discount: 0,
      notes: _noteController.text.isNotEmpty ? _noteController.text : null,
      payment: {
        'method': _paymentMethod,
        'amount': _isCredit ? widget.cart.total : _paid,
      },
    );

    if (!context.mounted) return;

    if (tx == null) {
      // Biarkan sheet tetap terbuka agar kasir bisa memperbaiki pembayaran
      // atau mencoba lagi tanpa kehilangan keranjang.
      if (mounted) setState(() => _processing = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(txProvider.error ?? 'Gagal memproses transaksi. Periksa koneksi server.'),
          backgroundColor: AppColors.danger,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    final change = _isCredit ? 0.0 : _change;
    // Snapshot struk sebelum keranjang dikosongkan (auto-print).
    final receiptText = _buildReceiptText(tx, change: change);
    cart.clear();
    // Cukup kurangi stok lokal; katalog penuh tidak perlu diunduh ulang.
    products.applyStockUpdate(soldItems);
    if (mounted) setState(() => _processing = false);
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Transaksi ${tx.invoiceNumber ?? "#${tx.id}"} berhasil'),
        backgroundColor: AppColors.success,
      ),
    );
    if (receiptText != null) {
      _sendAutoPrint(receiptText);
    }
    await showDialog(
      context: dialogContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Transaksi Berhasil'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Invoice: ${tx.invoiceNumber ?? '#${tx.id}'}', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Total: ${formatCurrency(tx.total)}'),
            if (change > 0)
              Text(
                'Kembalian: ${formatCurrency(change)}',
                style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  /// Susun teks struk dari keranjang saat ini. Null bila auto-print nonaktif
  /// atau koneksi printer bukan Bluetooth.
  String? _buildReceiptText(Transaction tx, {required double change}) {
    if (!mounted) return null;
    final settings = context.read<SettingsProvider>();
    if (settings.getSetting('printer.auto.print', defaultValue: 'false') != 'true') return null;
    if (settings.getSetting('printer.connection.type', defaultValue: 'bluetooth') != 'bluetooth') return null;

    final cart = context.read<CartProvider>();
    // Judul struk = nama toko; alamat + telepon sebagai sub-header (seperti web).
    final storeName = settings.getSetting('store.name', defaultValue: 'POSQUPRO');
    final storeAddress = settings.getSetting('store.address', defaultValue: '');
    final storePhone = settings.getSetting('store.phone', defaultValue: '');
    final subtitle = [
      if (storeAddress.isNotEmpty) storeAddress,
      if (storePhone.isNotEmpty) 'Telp: $storePhone',
    ].join('\n');

    return ReceiptBuilder.build(
      receipt: ReceiptData(
        invoiceNo: tx.invoiceNumber ?? '#${tx.id}',
        createdAt: tx.createdAt ?? DateTime.now(),
        status: _isCredit ? 'credit' : 'completed',
        subtotal: cart.subtotal,
        discount: cart.totalDiscount,
        tax: tx.taxAmount,
        total: cart.total,
        paid: _isCredit ? 0.0 : _paid,
        change: change,
        paymentMethod: _paymentMethod,
        items: cart.items
            .map((item) => ReceiptLine(
                  name: item.product.name,
                  quantity: item.quantity,
                  unitPrice: item.unitPrice,
                  discount: item.discount,
                  sku: item.product.sku,
                ))
            .toList(),
      ),
      headerTitle: storeName,
      headerSubtitle: subtitle,
      footerNote: settings.getSetting('receipt.footer', defaultValue: ''),
      paperWidth: settings.getSetting('printer.paper.width', defaultValue: '80'),
      showSku: settings.getSetting('printer.show.sku', defaultValue: 'true') != 'false',
      showDiscount: settings.getSetting('printer.show.discount', defaultValue: 'true') != 'false',
      showTax: settings.getSetting('printer.show.tax', defaultValue: 'true') != 'false',
      showUnitPrice: settings.getSetting('printer.show.unitPrice', defaultValue: 'true') != 'false',
    );
  }

  /// Fire-and-forget: jangan blokir UI kasir bila printer bermasalah.
  Future<void> _sendAutoPrint(String receiptText) async {
    if (!mounted) return;
    final settings = context.read<SettingsProvider>();
    try {
      await BluetoothPrinterService.printText(
        receiptText,
        deviceName: settings.getSetting('printer.name', defaultValue: ''),
        deviceAddress: settings.getSetting('printer.bluetooth.mac', defaultValue: ''),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Struk terkirim ke printer'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }
}
