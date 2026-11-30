import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_navigator.dart';
import '../core/api_service.dart';
import '../core/database_config_service.dart';
import '../core/theme.dart';
import '../models/db_config.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/subscription_provider.dart';

class SettingsScreen extends StatefulWidget {
  final bool embedded;
  const SettingsScreen({super.key, this.embedded = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Force reload agar nama/telepon/alamat toko selalu terbaru.
      context.read<SettingsProvider>().loadPublicSettings(force: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final settings = context.watch<SettingsProvider>();
    final user = auth.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pengaturan', style: TextStyle(fontSize: 18)),
        leading: widget.embedded
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded, size: 22),
                onPressed: () => Navigator.pop(context)),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded, size: 20),
            tooltip: 'Edit pengaturan toko',
            onPressed: () => _editStoreSettings(context, settings),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border)),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primarySurface,
                    child: Text(
                        user != null && user.name.isNotEmpty
                            ? user.name[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user?.name ?? 'User',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        Text(user?.email ?? '-',
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: AppColors.primarySurface,
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(user?.role ?? '-',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const _ConnectionCard(),
            const SizedBox(height: 20),
            _Section(
              title: 'Toko',
              children: [
                _Tile(
                    icon: Icons.store_rounded,
                    title: 'Nama Toko',
                    value:
                        settings.getSetting('store.name', defaultValue: '-')),
                _Tile(
                    icon: Icons.location_on_rounded,
                    title: 'Alamat',
                    value: settings.getSetting('store.address',
                        defaultValue: '-')),
                _Tile(
                    icon: Icons.phone_rounded,
                    title: 'Telepon',
                    value:
                        settings.getSetting('store.phone', defaultValue: '-')),
                _Tile(
                    icon: Icons.receipt_rounded,
                    title: 'Footer Struk',
                    value: settings.getSetting('receipt.footer',
                        defaultValue: '-')),
              ],
            ),
            const SizedBox(height: 16),
            _Section(
              title: 'Pajak',
              children: [
                _Tile(
                    icon: Icons.receipt_rounded,
                    title: 'Pajak Aktif',
                    value: settings.getSetting('store.tax.enabled',
                        defaultValue: 'false')),
                _Tile(
                    icon: Icons.percent_rounded,
                    title: 'Tarif Pajak',
                    value:
                        '${settings.getSetting('store.tax.rate', defaultValue: '0')}%'),
              ],
            ),
            const SizedBox(height: 16),
            _Section(
              title: 'Printer',
              children: [
                _NavTile(
                  icon: Icons.print_rounded,
                  title: 'Pengaturan Printer',
                  onTap: () => AppNavigator.open(context, '/printer-settings'),
                ),
                _Tile(
                    icon: Icons.print_rounded,
                    title: 'Tipe Koneksi',
                    value: settings.getSetting('printer.connection.type',
                        defaultValue: '-')),
                _Tile(
                    icon: Icons.bluetooth_rounded,
                    title: 'Nama Printer',
                    value:
                        settings.getSetting('printer.name', defaultValue: '-')),
                _Tile(
                    icon: Icons.description_rounded,
                    title: 'Ukuran Kertas',
                    value: settings.getSetting('printer.paper.width',
                        defaultValue: '-')),
                _Tile(
                    icon: Icons.text_fields_rounded,
                    title: 'Ukuran Font',
                    value: settings.getSetting('printer.font.size',
                        defaultValue: '-')),
                _Tile(
                  icon: Icons.print_outlined,
                  title: 'Auto Print',
                  value: settings.getSetting('printer.auto.print',
                              defaultValue: 'false') ==
                          'true'
                      ? 'Aktif'
                      : 'Nonaktif',
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Section(
              title: 'Navigasi',
              children: [
                _NavTile(
                    icon: Icons.shopping_cart_rounded,
                    title: 'Kasir',
                    onTap: () => AppNavigator.open(context, '/pos')),
                _NavTile(
                    icon: Icons.inventory_2_rounded,
                    title: 'Produk',
                    onTap: () => AppNavigator.open(context, '/products')),
                _NavTile(
                    icon: Icons.people_rounded,
                    title: 'Pelanggan',
                    onTap: () => AppNavigator.open(context, '/customers')),
                _NavTile(
                    icon: Icons.local_shipping_rounded,
                    title: 'Supplier',
                    onTap: () => AppNavigator.open(context, '/suppliers')),
                _NavTile(
                    icon: Icons.assessment_rounded,
                    title: 'Laporan',
                    onTap: () => AppNavigator.open(context, '/reports')),
                _NavTile(
                    icon: Icons.warehouse_rounded,
                    title: 'Stok',
                    onTap: () => AppNavigator.open(context, '/stock')),
                _NavTile(
                    icon: Icons.receipt_long_rounded,
                    title: 'Riwayat',
                    onTap: () => AppNavigator.open(context, '/transactions')),
                _NavTile(
                    icon: Icons.point_of_sale_rounded,
                    title: 'Kas / Register',
                    onTap: () => AppNavigator.open(context, '/register')),
                _NavTile(
                    icon: Icons.pause_circle_outline,
                    title: 'Transaksi Ditahan',
                    onTap: () => AppNavigator.open(context, '/parked')),
                _NavTile(
                    icon: Icons.money_off_rounded,
                    title: 'Pengeluaran',
                    onTap: () => AppNavigator.open(context, '/expenses')),
                _NavTile(
                    icon: Icons.shopping_bag_rounded,
                    title: 'Purchase Order',
                    onTap: () =>
                        AppNavigator.open(context, '/purchase-orders')),
                _NavTile(
                    icon: Icons.fact_check_rounded,
                    title: 'Stock Count',
                    onTap: () => AppNavigator.open(context, '/stock-counts')),
                _NavTile(
                    icon: Icons.inventory_rounded,
                    title: 'Riwayat Inventori',
                    onTap: () =>
                        AppNavigator.open(context, '/inventory-histories')),
                _NavTile(
                    icon: Icons.payments_rounded,
                    title: 'Pembayaran',
                    onTap: () => AppNavigator.open(context, '/payments')),
                _NavTile(
                    icon: Icons.people_alt_rounded,
                    title: 'Pengguna',
                    onTap: () => AppNavigator.open(context, '/users')),
                _NavTile(
                    icon: Icons.category_rounded,
                    title: 'Master Data',
                    onTap: () => AppNavigator.open(context, '/master-data')),
                _NavTile(
                    icon: Icons.history_rounded,
                    title: 'Log Aktivitas',
                    onTap: () => AppNavigator.open(context, '/activity-logs')),
                _NavTile(
                    icon: Icons.cloud_rounded,
                    title: 'SaaS Dashboard',
                    onTap: () => AppNavigator.open(context, '/saas')),
                _NavTile(
                    icon: Icons.business_rounded,
                    title: 'Tenant',
                    onTap: () => AppNavigator.open(context, '/tenants')),
                _NavTile(
                    icon: Icons.card_membership_rounded,
                    title: 'Paket Langganan',
                    onTap: () => AppNavigator.open(context, '/plans')),
                _NavTile(
                    icon: Icons.receipt_long_rounded,
                    title: 'Invoice Langganan',
                    onTap: () => AppNavigator.open(context, '/invoices')),
                _NavTile(
                    icon: Icons.workspace_premium_rounded,
                    title: 'Langganan Saya',
                    onTap: () => AppNavigator.open(context, '/subscription')),
                _NavTile(
                    icon: Icons.storage_rounded,
                    title: 'Koneksi Database',
                    onTap: () => AppNavigator.open(context, '/db-setup')),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Keluar'),
                      content: const Text('Yakin ingin keluar?'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Batal')),
                        TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Keluar',
                                style: TextStyle(color: AppColors.danger))),
                      ],
                    ),
                  );
                  if (confirm == true && context.mounted) {
                    final auth = context.read<AuthProvider>();
                    final settingsProvider = context.read<SettingsProvider>();
                    final subscription = context.read<SubscriptionProvider>();
                    final navigator = Navigator.of(context);
                    await auth.logout();
                    await settingsProvider.clear();
                    subscription.clear();
                    if (mounted) navigator.pushReplacementNamed('/login');
                  }
                },
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Keluar'),
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editStoreSettings(
      BuildContext context, SettingsProvider settings) async {
    final nameCtrl =
        TextEditingController(text: settings.getRawSetting('store.name'));
    final addressCtrl =
        TextEditingController(text: settings.getRawSetting('store.address'));
    final phoneCtrl =
        TextEditingController(text: settings.getRawSetting('store.phone'));
    final footerCtrl =
        TextEditingController(text: settings.getRawSetting('receipt.footer'));

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit Pengaturan Toko'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Toko')),
              const SizedBox(height: 8),
              TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat'),
                  maxLines: 2),
              const SizedBox(height: 8),
              TextField(
                  controller: phoneCtrl,
                  decoration: const InputDecoration(labelText: 'Telepon')),
              const SizedBox(height: 8),
              TextField(
                  controller: footerCtrl,
                  decoration: const InputDecoration(labelText: 'Footer Struk'),
                  maxLines: 2),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    final provider = context.read<SettingsProvider>();
    final previousName = provider.getRawSetting('store.name');
    final newName = nameCtrl.text.trim();
    final currentHeader = provider.getRawSetting('receipt.header');
    final data = <String, String>{
      'store.name': newName,
      'store.address': addressCtrl.text.trim(),
      'store.phone': phoneCtrl.text.trim(),
      'receipt.footer': footerCtrl.text.trim(),
    };
    // Judul struk mengikuti nama toko selama belum diubah manual.
    if (currentHeader.isEmpty || currentHeader == previousName) {
      data['receipt.header'] = newName;
    }
    var success = true;
    for (final entry in data.entries) {
      final saved = await provider.saveSettingPair(entry.key, entry.value);
      if (!saved) success = false;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success
            ? 'Pengaturan toko disimpan'
            : (provider.error ?? 'Gagal menyimpan')),
        backgroundColor: success ? AppColors.success : AppColors.danger,
      ),
    );
    if (success) await provider.loadPublicSettings(force: true);
  }
}

class _ConnectionCard extends StatefulWidget {
  const _ConnectionCard();

  @override
  State<_ConnectionCard> createState() => _ConnectionCardState();
}

class _ConnectionCardState extends State<_ConnectionCard> {
  bool _testing = false;
  bool? _healthy;

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _healthy = null;
    });
    try {
      final res = await ApiService().get('/health');
      if (!mounted) return;
      setState(() => _healthy = res['success'] == true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['success'] == true
                ? 'Server terhubung dengan baik.'
                : (res['message'] ?? 'Server tidak merespons.'),
          ),
          backgroundColor:
              res['success'] == true ? AppColors.success : AppColors.danger,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _healthy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal terhubung: $e'),
            backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _editUrl() async {
    final controller = TextEditingController(text: ApiService().baseUrl);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Alamat Server API'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'URL API',
                hintText: 'https://posqupro.co-id.id/api',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Gunakan https://posqupro.co-id.id/api untuk server produksi.',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) return;

    final url = ApiService.normalizeBaseUrl(controller.text);
    ApiService().setBaseUrl(url);
    final uri = Uri.tryParse(url);
    await DatabaseConfigService().saveConfig(DbConfig(
      mode: 'hosting',
      name: 'Online Hosting',
      host: uri?.host ?? '',
      port: 0,
      user: '',
      password: '',
      database: '',
      apiBaseUrl: url,
      apiBasePath: '/api',
    ));
    if (!mounted) return;
    setState(() => _healthy = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Alamat server disimpan.'),
          backgroundColor: AppColors.success),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = ApiService().baseUrl;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: AppGradients.hero,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.dns_rounded,
                    color: Colors.white, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Koneksi Server',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      url.replaceFirst(RegExp(r'^https?://'), ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (_healthy != null)
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _healthy! ? AppColors.success : AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wifi_tethering_rounded, size: 16),
                  label: Text(_testing ? 'Menguji...' : 'Tes Koneksi'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextButton.icon(
                  onPressed: _editUrl,
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('Ubah URL', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.secondaryDark,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Text(title,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _Tile({required this.icon, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textSecondary))),
          Text(value,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _NavTile(
      {required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary))),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
