import '../providers/subscription_provider.dart';

/// Fitur paket yang menjaga akses menu di klien. Server tetap menjadi
/// penentu akhir lewat middleware plan.feature pada setiap endpoint.
String? featureForRoute(String route) => switch (route) {
      '/pos' || '/payments' || '/register' || '/parked' => 'pos',
      '/products' || '/stock' || '/master-data' => 'products',
      '/customers' => 'customers',
      '/suppliers' => 'suppliers',
      '/inventory-histories' => 'inventory',
      '/stock-counts' => 'stock_counts',
      '/purchase-orders' => 'purchase_orders',
      '/expenses' => 'expenses',
      '/reports' || '/activity-logs' => 'reports',
      '/users' => 'users',
      _ => null,
    };

/// Rute tanpa fitur (mis. dashboard, langganan, pengaturan toko) selalu bisa
/// dibuka selama pengguna punya permission-nya.
bool canOpenRoute(SubscriptionProvider subscription, String route) {
  final feature = featureForRoute(route);
  return feature == null || subscription.hasFeature(feature);
}
