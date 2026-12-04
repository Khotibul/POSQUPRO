import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../models/user.dart';

class AuthProvider extends ChangeNotifier with WidgetsBindingObserver {
  AuthProvider({this.onSessionExpired}) {
    WidgetsBinding.instance.addObserver(this);
  }

  final ApiService _api = ApiService();
  final VoidCallback? onSessionExpired;
  User? _user;
  bool _isLoading = false;
  bool _expiring = false;
  String? _error;
  Timer? _sessionTimer;

  User? get user => _user;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _user != null;
  String? get error => _error;

  /// Akun hasil daftar mandiri yang belum mengklik tautan verifikasi email.
  bool get needsEmailVerification => _user != null && !_user!.emailVerified;

  Future<bool> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(AppConstants.tokenKey);
    if (token == null || token.isEmpty) return false;

    final expiresAt = await _ensureExpiry(prefs);
    if (_isExpired(expiresAt)) {
      await _clearSession(prefs);
      _error = 'Sesi login telah berakhir. Silakan masuk kembali.';
      notifyListeners();
      return false;
    }
    _scheduleSessionExpiry(expiresAt);

    User? cachedUser;
    final cachedRaw = prefs.getString(AppConstants.userKey);
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map) {
          cachedUser = User.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        // Data cache rusak: abaikan dan andalkan respons server.
      }
    }

    _api.setToken(token);
    try {
      // Jangan biarkan pembukaan aplikasi menunggu timeout penuh: bila server
      // lambat/tidak terjangkau, sesi cache dipakai agar kasir cepat masuk.
      final res = await _api.get(ApiConstants.userUrl).timeout(
            const Duration(seconds: 8),
            onTimeout: () => <String, dynamic>{'success': false},
          );
      if (res['success'] == true) {
        final userData = res['data'];
        _user = User.fromJson(userData);
        await prefs.setString(
            AppConstants.userKey, jsonEncode(_user!.toJson()));
        notifyListeners();
        return true;
      }

      // Token hanya dihapus jika server benar-benar menolaknya (401).
      // Saat jaringan putus, sesi disimpan agar pengguna tidak perlu
      // login ulang ketika koneksi kembali.
      if (res['unauthorized'] == true) {
        await _clearSession(prefs);
        _error = 'Sesi login telah berakhir. Silakan masuk kembali.';
        notifyListeners();
        return false;
      }
    } catch (_) {
      // Jaringan bermasalah; lanjut memakai sesi cache di bawah.
    }

    // Mode offline / server sementara tidak terjangkau: buka aplikasi dengan
    // identitas terakhir agar kasir tetap bisa bekerja dan tidak terlempar
    // ke halaman login.
    if (cachedUser != null) {
      _user = cachedUser;
      notifyListeners();
      return true;
    }

    return false;
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.post(ApiConstants.loginUrl, body: {
        'email': email,
        'password': password,
      });

      if (res['success'] == true) {
        final data = res['data'];
        final token = data['token']?.toString();
        if (token == null || token.isEmpty) {
          _error = 'Token login tidak diterima dari server';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        final prefs = await SharedPreferences.getInstance();
        await _saveSession(prefs, token, User.fromJson(data['user']));
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _error = res['message'] ?? 'Login gagal';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'Tidak dapat terhubung ke server';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Registrasi tenant + owner baru (pos-next-js register-tenant style).
  /// Berhasil = token langsung disimpan, user login otomatis.
  Future<bool> register({
    required String name,
    required String tenantName,
    required String email,
    String? phone,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.post(ApiConstants.registerUrl, body: {
        'name': name,
        'tenant_name': tenantName,
        'email': email,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        'password': password,
      });

      if (res['success'] == true) {
        final data = res['data'];
        final token = data['token']?.toString();
        if (token == null || token.isEmpty) {
          _error = 'Token pendaftaran tidak diterima dari server';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        final prefs = await SharedPreferences.getInstance();
        await _saveSession(prefs, token, User.fromJson(data['user']));
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _error = res['message'] ?? 'Pendaftaran gagal';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'Tidak dapat terhubung ke server';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Kirim ulang tautan verifikasi email ke alamat akun yang sedang login.
  Future<Map<String, dynamic>> resendVerificationEmail() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.post(ApiConstants.emailVerificationUrl);
      _isLoading = false;
      notifyListeners();
      return res;
    } catch (e) {
      _error = 'Tidak dapat terhubung ke server';
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': _error};
    }
  }

  /// Ambil status terbaru dari server setelah pengguna membuka tautan di email.
  Future<bool> refreshVerificationStatus() async {
    final res = await _api.get(ApiConstants.userUrl);
    if (res['success'] != true || res['data'] is! Map) return false;

    final user = User.fromJson(Map<String, dynamic>.from(res['data'] as Map));
    _user = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.userKey, jsonEncode(user.toJson()));
    notifyListeners();
    return user.emailVerified;
  }

  Future<void> logout() async {
    try {
      await _api.post(ApiConstants.logoutUrl);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await _clearSession(prefs);
    _error = null;
    notifyListeners();
  }

  Future<int> _ensureExpiry(SharedPreferences prefs) async {
    final stored = prefs.getInt(AppConstants.sessionExpiresAtKey);
    if (stored != null) return stored;

    // Sesi lama dari versi aplikasi sebelumnya diberi satu masa berlaku penuh
    // agar pengguna tidak langsung terlempar saat pertama membuka pembaruan.
    final expiresAt =
        DateTime.now().add(AppConstants.sessionDuration).millisecondsSinceEpoch;
    await prefs.setInt(AppConstants.sessionExpiresAtKey, expiresAt);
    return expiresAt;
  }

  bool _isExpired(int expiresAt) {
    return DateTime.now().millisecondsSinceEpoch >= expiresAt;
  }

  Future<void> _saveSession(
      SharedPreferences prefs, String token, User user) async {
    final expiresAt =
        DateTime.now().add(AppConstants.sessionDuration).millisecondsSinceEpoch;
    _api.setToken(token);
    _user = user;
    _error = null;
    // Tulis sesi secara paralel agar login tidak menunggu tiga operasi disk
    // berurutan.
    await Future.wait([
      prefs.setString(AppConstants.tokenKey, token),
      prefs.setString(AppConstants.userKey, jsonEncode(user.toJson())),
      prefs.setInt(AppConstants.sessionExpiresAtKey, expiresAt),
    ]);
    _scheduleSessionExpiry(expiresAt);
  }

  void _scheduleSessionExpiry(int expiresAt) {
    _sessionTimer?.cancel();
    final remaining = expiresAt - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0) {
      unawaited(_expireSession());
      return;
    }
    _sessionTimer = Timer(Duration(milliseconds: remaining), _expireSession);
  }

  Future<void> _expireSession() async {
    if (_expiring || _user == null) return;
    _expiring = true;
    final prefs = await SharedPreferences.getInstance();
    await _clearSession(prefs, notify: false);
    _error = 'Sesi login 1 jam telah berakhir. Silakan masuk kembali.';
    notifyListeners();
    _expiring = false;
    onSessionExpired?.call();
  }

  Future<void> _clearSession(SharedPreferences prefs,
      {bool notify = true}) async {
    _sessionTimer?.cancel();
    _sessionTimer = null;
    await prefs.remove(AppConstants.tokenKey);
    await prefs.remove(AppConstants.userKey);
    await prefs.remove(AppConstants.sessionExpiresAtKey);
    _api.setToken(null);
    _user = null;
    if (notify) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_checkExpiryOnResume());
  }

  Future<void> _checkExpiryOnResume() async {
    final prefs = await SharedPreferences.getInstance();
    final expiresAt = prefs.getInt(AppConstants.sessionExpiresAtKey);
    if (expiresAt == null) return;
    if (_isExpired(expiresAt)) {
      await _expireSession();
    } else {
      _scheduleSessionExpiry(expiresAt);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionTimer?.cancel();
    super.dispose();
  }
}
