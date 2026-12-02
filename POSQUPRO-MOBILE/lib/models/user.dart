class User {
  final int id;
  final String name;
  final String email;
  final String? role;
  final String? avatar;
  final int? tenantId;
  final bool emailVerified;
  final List<String> roles;
  final List<String> permissions;

  User({
    required this.id,
    required this.name,
    required this.email,
    this.role,
    this.avatar,
    this.tenantId,
    this.emailVerified = true,
    this.roles = const [],
    this.permissions = const [],
  });

  bool get isSuperAdmin => roles.contains('Super Admin');

  /// Pemilik toko (tenant) maupun admin memiliki akses penuh ke data tenant.
  bool get isTenantAdmin =>
      isSuperAdmin || roles.contains('Owner') || roles.contains('Admin');

  bool hasRole(String name) => roles.contains(name);

  bool hasPermission(String permission) => permissions.contains(permission);

  bool canAny(List<String> required) =>
      required.isEmpty || required.any(permissions.contains);

  static List<String> _names(dynamic value) {
    if (value is List) {
      return value
          .map((item) {
            if (item is Map) {
              return item['name']?.toString();
            }
            return item?.toString();
          })
          .whereType<String>()
          .where((name) => name.isNotEmpty)
          .toList();
    }
    return const [];
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] ?? 0,
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      role: json['role'],
      avatar: json['avatar'],
      tenantId: json['tenant_id'] is int
          ? json['tenant_id']
          : int.tryParse('${json['tenant_id'] ?? ''}'),
      // Data sesi lama tanpa penanda verifikasi dianggap sudah terverifikasi
      // agar pengguna lama tidak terlempar ke layar verifikasi.
      emailVerified: json['email_verified'] != false,
      roles: _names(json['roles']),
      permissions: _names(json['permissions']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'avatar': avatar,
        'tenant_id': tenantId,
        'email_verified': emailVerified,
        'roles': roles,
        'permissions': permissions,
      };
}
