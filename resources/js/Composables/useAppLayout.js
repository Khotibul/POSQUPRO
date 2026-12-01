import { ref, computed } from 'vue'
import { router } from '@inertiajs/vue3'

const sidebarCollapsed = ref(false)
const mobileSidebarOpen = ref(false)

const isMobile = ref(typeof window !== 'undefined' ? window.innerWidth < 1024 : false)

function checkMobile() {
  isMobile.value = window.innerWidth < 1024
  if (isMobile.value) {
    sidebarCollapsed.value = false
    mobileSidebarOpen.value = false
  }
}

if (typeof window !== 'undefined') {
  window.addEventListener('resize', checkMobile)
  checkMobile()
}

const shortcuts = ref([
  { key: 'F1', label: 'Dashboard', route: '/dashboard' },
  { key: 'F2', label: 'POS', route: '/pos' },
  { key: 'F3', label: 'Produk', route: '/products' },
  { key: 'F4', label: 'Transaksi', route: '/transactions' },
  { key: 'F5', label: 'Inventory', route: '/inventory' },
  { key: 'F6', label: 'Laporan', route: '/reports' },
  { key: 'F7', label: 'PO', route: '/purchase-orders' },
  { key: 'F8', label: 'Stock Opname', route: '/stock-counts' },
  { key: 'F9', label: 'Register', route: '/register' },
  { key: 'F10', label: 'Pengaturan', route: '/settings' },
])

function toggleSidebar() {
  if (window.innerWidth < 1024) {
    mobileSidebarOpen.value = !mobileSidebarOpen.value
  } else {
    sidebarCollapsed.value = !sidebarCollapsed.value
  }
}

function openMobileSidebar() {
  mobileSidebarOpen.value = true
}

function closeMobileSidebar() {
  mobileSidebarOpen.value = false
}

function navigateShortcut(route) {
  router.visit(route)
  closeMobileSidebar()
}

const navItems = [
  { name: 'dashboard', label: 'Dashboard', icon: 'HomeIcon', route: '/dashboard', shortcut: 'F1', roles: ['Super Admin', 'Owner', 'Admin', 'Warehouse Manager', 'Cashier', 'Finance'] },
  { name: 'billing', label: 'Langganan & Billing', icon: 'CreditCardIcon', route: '/billing', roles: ['Owner', 'Admin'] },
  { name: 'saas', label: 'SaaS Dashboard', icon: 'ChartBarIcon', route: '/saas', roles: ['Super Admin'] },
  { name: 'tenants', label: 'Tenant', icon: 'BuildingOffice2Icon', route: '/tenants', roles: ['Super Admin'] },
  { name: 'plans', label: 'Paket & Billing', icon: 'CurrencyDollarIcon', route: '/billing/plans', roles: ['Super Admin'] },
  { name: 'invoices', label: 'Invoice', icon: 'DocumentTextIcon', route: '/billing/invoices', roles: ['Super Admin'] },
  { name: 'pos', label: 'POS / Kasir', icon: 'CreditCardIcon', route: '/pos', shortcut: 'F2', roles: ['Owner', 'Admin', 'Cashier'], feature: 'pos' },
  { name: 'parked', label: 'Transaksi Tertunda', icon: 'PauseCircleIcon', route: '/parked-transactions', roles: ['Owner', 'Admin', 'Cashier'], feature: 'pos' },
  { name: 'transactions', label: 'Riwayat Transaksi', icon: 'ClipboardDocumentListIcon', route: '/transactions', shortcut: 'F4', roles: ['Owner', 'Admin', 'Cashier', 'Finance'], feature: 'pos' },
  { name: 'register', label: 'Kas & Shift', icon: 'BanknotesIcon', route: '/register', shortcut: 'F9', roles: ['Owner', 'Admin', 'Cashier'], feature: 'pos' },
  { name: 'products', label: 'Produk', icon: 'CubeIcon', route: '/products', roles: ['Owner', 'Admin', 'Warehouse Manager', 'Cashier'], feature: 'products' },
  { name: 'categories', label: 'Kategori', icon: 'TagIcon', route: '/categories', roles: ['Owner', 'Admin', 'Warehouse Manager', 'Cashier'], feature: 'products' },
  { name: 'units', label: 'Satuan', icon: 'ScaleIcon', route: '/units', roles: ['Owner', 'Admin', 'Warehouse Manager', 'Cashier'], feature: 'products' },
  { name: 'customers', label: 'Pelanggan', icon: 'UsersIcon', route: '/customers', roles: ['Owner', 'Admin', 'Cashier', 'Finance'], feature: 'customers' },
  { name: 'suppliers', label: 'Supplier', icon: 'TruckIcon', route: '/suppliers', roles: ['Owner', 'Admin', 'Warehouse Manager', 'Finance'], feature: 'suppliers' },
  { name: 'inventory', label: 'Inventory', icon: 'ArchiveBoxIcon', route: '/inventory', shortcut: 'F5', roles: ['Owner', 'Admin', 'Warehouse Manager'], feature: 'inventory' },
  { name: 'warehouses', label: 'Gudang', icon: 'BuildingStorefrontIcon', route: '/warehouses', roles: ['Owner', 'Admin', 'Warehouse Manager'], feature: 'multi_branch' },
  { name: 'branches', label: 'Cabang', icon: 'BuildingOffice2Icon', route: '/branches', roles: ['Owner', 'Admin'], feature: 'multi_branch' },
  { name: 'purchaseOrders', label: 'Purchase Order', icon: 'ShoppingBagIcon', route: '/purchase-orders', shortcut: 'F7', roles: ['Owner', 'Admin', 'Warehouse Manager'], feature: 'purchase_orders' },
  { name: 'stockCounts', label: 'Stock Opname', icon: 'ClipboardDocumentListIcon', route: '/stock-counts', shortcut: 'F8', roles: ['Owner', 'Admin', 'Warehouse Manager'], feature: 'stock_counts' },
  { name: 'reports', label: 'Laporan & Analitik', icon: 'ChartBarIcon', route: '/reports', shortcut: 'F6', roles: ['Owner', 'Admin', 'Finance'], feature: 'reports' },
  { name: 'expenses', label: 'Pengeluaran', icon: 'BanknotesIcon', route: '/expenses', roles: ['Owner', 'Admin', 'Finance'], feature: 'expenses' },
  { name: 'taxes', label: 'Pajak', icon: 'ReceiptPercentIcon', route: '/taxes', roles: ['Owner', 'Admin'], feature: 'products' },
  { name: 'users', label: 'Pengguna & RBAC', icon: 'UserGroupIcon', route: '/users', roles: ['Owner', 'Admin'], feature: 'users' },
  { name: 'settings', label: 'Pengaturan', icon: 'Cog6ToothIcon', route: '/settings', shortcut: 'F10', roles: ['Owner', 'Admin'] },
]

export function useAppLayout() {
  return {
    sidebarCollapsed,
    mobileSidebarOpen,
    isMobile,
    shortcuts,
    navItems,
    toggleSidebar,
    openMobileSidebar,
    closeMobileSidebar,
    navigateShortcut,
  }
}
