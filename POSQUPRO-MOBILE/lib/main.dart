import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/api_service.dart';
import 'core/database_config_service.dart';
import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/product_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/transaction_provider.dart';
import 'providers/customer_provider.dart';
import 'providers/supplier_provider.dart';
import 'providers/report_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/register_provider.dart';
import 'providers/local_database_provider.dart';
import 'providers/subscription_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/pos_screen.dart';
import 'screens/products_screen.dart';
import 'screens/customers_screen.dart';
import 'screens/suppliers_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/stock_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/db_setup_screen.dart';
import 'screens/register_screen.dart';
import 'screens/parked_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/purchase_orders_screen.dart';
import 'screens/stock_counts_screen.dart';
import 'screens/users_screen.dart';
import 'screens/master_data_screen.dart';
import 'screens/activity_logs_screen.dart';
import 'screens/saas_dashboard_screen.dart';
import 'screens/tenants_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/inventory_history_screen.dart';
import 'screens/plans_screen.dart';
import 'screens/payments_screen.dart';
import 'screens/printer_settings_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/email_verification_screen.dart';
import 'screens/subscription_screen.dart';

final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

void _handleSessionExpired() {
  final context = _navigatorKey.currentContext;
  if (context != null && context.mounted) {
    context.read<SettingsProvider>().clear();
    context.read<SubscriptionProvider>().clear();
  }
  _navigatorKey.currentState
      ?.pushNamedAndRemoveUntil('/login', (route) => false);
}

Future<void> _bootstrapConfig() async {
  final cfg = await DatabaseConfigService().getConfig();
  if (cfg == null) return;
  final url = cfg.apiBaseUrl;
  if (url.isEmpty || _isDevUrl(url)) return;
  if (cfg.mode == 'hosting' || cfg.mode == 'wifi') {
    ApiService().initFromConfig(url);
  }
}

bool _isDevUrl(String url) {
  final lower = url.toLowerCase();
  return lower.contains('127.0.0.1') ||
      lower.contains('localhost') ||
      lower.contains('10.0.2.2');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrapConfig();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const PosquproApp());
}

class PosquproApp extends StatelessWidget {
  const PosquproApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) =>
                AuthProvider(onSessionExpired: _handleSessionExpired)),
        ChangeNotifierProvider(create: (_) => ProductProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
        ChangeNotifierProvider(create: (_) => CustomerProvider()),
        ChangeNotifierProvider(create: (_) => SupplierProvider()),
        ChangeNotifierProvider(create: (_) => ReportProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => RegisterProvider()),
        ChangeNotifierProvider(create: (_) => LocalDatabaseProvider()),
        ChangeNotifierProvider(create: (_) => SubscriptionProvider()),
      ],
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'POSQUPRO',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const SplashOrLoginWrapper(),
        onGenerateRoute: (settings) {
          final page = _pageForRoute(settings.name);
          if (page == null) {
            return MaterialPageRoute(builder: (_) => const LoginScreen());
          }

          // Transisi ringan 170 ms: perpindahan menu terasa instan tanpa
          // menghilangkan konteks halaman asal.
          return PageRouteBuilder(
            settings: settings,
            transitionDuration: const Duration(milliseconds: 170),
            reverseTransitionDuration: const Duration(milliseconds: 130),
            pageBuilder: (_, __, ___) => page,
            transitionsBuilder: (_, animation, __, child) {
              final curved = CurvedAnimation(
                  parent: animation, curve: Curves.easeOutCubic);
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.015),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

Widget? _pageForRoute(String? name) => switch (name) {
      '/db-setup' => DbSetupScreen(onConfigured: () {}),
      '/login' => const LoginScreen(),
      '/daftar' => const SignupScreen(),
      '/email-verification' => const EmailVerificationScreen(),
      '/home' => const HomeScreen(),
      '/pos' => const PosScreen(),
      '/register' => const RegisterScreen(),
      '/parked' => const ParkedScreen(),
      '/expenses' => const ExpensesScreen(),
      '/purchase-orders' => const PurchaseOrdersScreen(),
      '/stock-counts' => const StockCountsScreen(),
      '/users' => const UsersScreen(),
      '/master-data' => const MasterDataScreen(),
      '/activity-logs' => const ActivityLogsScreen(),
      '/saas' => const SaasDashboardScreen(),
      '/tenants' => const TenantsScreen(),
      '/plans' => const PlansScreen(),
      '/invoices' => const InvoicesScreen(),
      '/inventory-histories' => const InventoryHistoryScreen(),
      '/payments' => const PaymentsScreen(),
      '/products' => const ProductsScreen(),
      '/customers' => const CustomersScreen(),
      '/suppliers' => const SuppliersScreen(),
      '/transactions' => const TransactionsScreen(),
      '/reports' => const ReportsScreen(),
      '/stock' => const StockScreen(),
      '/settings' => const SettingsScreen(),
      '/printer-settings' => const PrinterSettingsScreen(),
      '/subscription' => const SubscriptionScreen(),
      _ => null,
    };

class SplashOrLoginWrapper extends StatefulWidget {
  const SplashOrLoginWrapper({super.key});

  @override
  State<SplashOrLoginWrapper> createState() => _SplashOrLoginWrapperState();
}

class _SplashOrLoginWrapperState extends State<SplashOrLoginWrapper> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final started = DateTime.now();
    final auth = context.read<AuthProvider>();
    final db = context.read<LocalDatabaseProvider>();

    // Baca konfigurasi lokal dan validasi sesi paralel, bukan berurutan.
    final results = await Future.wait<Object>([
      db.initFromSaved().then((_) => false),
      auth.tryAutoLogin(),
    ]);
    final isLoggedIn = results.last == true;

    // Splash singkat saja; sisa waktu tidak menahan pengguna yang sudah siap.
    final elapsed = DateTime.now().difference(started);
    if (elapsed < const Duration(milliseconds: 650)) {
      await Future.delayed(const Duration(milliseconds: 650) - elapsed);
    }

    if (!mounted) return;
    setState(() => _showSplash = false);

    if (isLoggedIn) {
      // Akun yang belum memverifikasi email tetap masuk ke beranda; pengingat
      // verifikasi tampil sebagai banner di sana.
      Navigator.of(context).pushReplacementNamed('/home');
    } else {
      Navigator.of(context).pushReplacementNamed('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return const SplashScreen(autoNavigate: false);
    }
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
