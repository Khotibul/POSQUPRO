import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../models/user.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _api = ApiService();
  User? _user;
  bool _isLoading = false;
  String? _error;

  User? get user => _user;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _user != null;
  String? get error => _error;

  Future<bool> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(AppConstants.tokenKey);
    if (token == null || token.isEmpty) return false;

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
      final res = await _api.get(ApiConstants.userUrl);
      if (res['success'] == true) {
        final userData = res['data'];
        _user = User.fromJson(userData);
        await prefs.setString(AppConstants.userKey, jsonEncode(_user!.toJson()));
        notifyListeners();
        return true;
      }

      // Token hanya dihapus jika server benar-benar menolaknya (401).
      // Saat jaringan putus, sesi disimpan agar pengguna tidak perlu
      // login ulang ketika koneksi kembali.
      if (res['unauthorized'] == true) {
        await prefs.remove(AppConstants.tokenKey);
        await prefs.remove(AppConstants.userKey);
        _api.setToken(null);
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
        final token = data['token'];
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.tokenKey, token);
        _api.setToken(token);
        _user = User.fromJson(data['user']);
        await prefs.setString(AppConstants.userKey, jsonEncode(_user!.toJson()));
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
        final token = data['token'];
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.tokenKey, token);
        _api.setToken(token);
        _user = User.fromJson(data['user']);
        await prefs.setString(AppConstants.userKey, jsonEncode(_user!.toJson()));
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

  Future<void> logout() async {
    try {
      await _api.post(ApiConstants.logoutUrl);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.tokenKey);
    await prefs.remove(AppConstants.userKey);
    _api.setToken(null);
    _user = null;
    notifyListeners();
  }
}
