import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../models/setting.dart';

class SettingsProvider extends ChangeNotifier {
  static const String _cachePrefix = 'public_settings_cache_v2_';

  final ApiService _api = ApiService();

  List<Setting> _settings = [];
  Map<String, String> _publicSettings = {};
  bool _isLoading = false;
  bool _cacheLoaded = false;
  Future<void>? _publicLoad;
  String? _error;

  List<Setting> get settings => _settings;
  Map<String, String> get publicSettings => _publicSettings;
  bool get isLoading => _isLoading;
  String? get error => _error;

  String getSetting(String key, {String defaultValue = ''}) {
    final v = _publicSettings[key];
    if (v == null) return defaultValue;
    // Anggap string kosong = belum diisi supaya default tampil.
    return v.isEmpty ? defaultValue : v;
  }

  /// Nilai mentah (kosong = kosong), untuk field edit.
  String getRawSetting(String key, {String defaultValue = ''}) {
    return _publicSettings[key] ?? defaultValue;
  }

  Future<void> loadSettings() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.get(ApiConstants.settings);
      if (res['success'] == true) {
        final items = res['data']['data'];
        if (items is List) {
          _settings = items.map((e) => Setting.fromJson(e)).toList();
        }
      } else {
        _error = res['message'];
      }
    } catch (e) {
      _error = 'Gagal memuat pengaturan';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadPublicSettings({bool force = false}) {
    // Beberapa layar memanggil ini hampir bersamaan saat dibuka. Bagikan satu
    // request agar tidak terjadi tarikan berulang ke server.
    final inFlight = _publicLoad;
    if (inFlight != null) return inFlight;

    final future = _loadPublicSettings(force: force)
        .whenComplete(() => _publicLoad = null);
    _publicLoad = future;
    return future;
  }

  Future<void> _loadPublicSettings({required bool force}) async {
    await _restoreCache();

    // Sudah terisi dan tidak force → lewati request. Nilai berasal dari cache
    // perangkat sehingga tetap ada setelah aplikasi ditutup.
    if (!force && _publicSettings.isNotEmpty) return;

    try {
      final res = await _api.get(ApiConstants.settingsPublic);
      if (res['success'] == true) {
        final data = res['data'];
        if (data is Map) {
          final remote =
              data.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
          _publicSettings = {..._publicSettings, ...remote};
          await _persistCache();
          notifyListeners();
        }
      }
    } catch (_) {
      // Offline: cache lokal tetap dipakai.
    }
  }

  Future<bool> updateSetting(String key, String value) {
    return saveSettings({key: value});
  }

  Future<bool> updateSettingsGroup(
      String group, Map<String, String> data) async {
    if (group == 'store') {
      final map = {
        'store.name': 'store_name',
        'store.phone': 'store_phone',
        'store.address': 'store_address',
        'receipt.footer': 'receipt_footer',
      };
      for (final e in map.entries) {
        if (data.containsKey(e.key)) _publicSettings[e.value] = data[e.key]!;
      }
    }
    return saveSettings(data);
  }

  Future<bool> saveSettingPair(String key, String value) {
    return saveSettings({key: value});
  }

  /// Simpan beberapa key sekaligus: cache perangkat ditulis sekali dan server
  /// menerima seluruh key dalam satu request. Menyimpan profil printer (12 key)
  /// jadi satu putaran jaringan alih-alih dua belas.
  Future<bool> saveSettings(Map<String, String> data) async {
    if (data.isEmpty) return true;

    _publicSettings.addAll(data);
    _error = null;
    await _persistCache();
    notifyListeners();

    try {
      final res = await _api.post(ApiConstants.settingsClient, body: {
        'settings': [
          for (final entry in data.entries)
            {'key': entry.key, 'value': entry.value, 'type': 'string'},
        ],
      });
      if (res['success'] == true) return true;
      _error = res['message'];
    } catch (_) {
      _error = 'Tersimpan di perangkat, gagal sinkron ke server';
    }
    notifyListeners();
    return false;
  }

  /// Reset state di memori saja. Cache per perangkat sengaja dipertahankan
  /// agar pengaturan pengguna tetap ada setelah logout lalu login kembali.
  Future<void> clear() async {
    _publicSettings = {};
    _settings = [];
    _cacheLoaded = false;
    _publicLoad = null;
    _error = null;
    notifyListeners();
  }

  /// Cache dipisah per tenant/user supaya akun berbeda di satu perangkat tidak
  /// saling menimpa pengaturan.
  Future<String> _cacheKey() async {
    var key = '${_cachePrefix}g';
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AppConstants.userKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final userId = decoded['id'];
          final tenantId = decoded['tenant_id'];
          if (userId != null) {
            key = '${_cachePrefix}u$userId';
          } else if (tenantId != null) {
            key = '${_cachePrefix}t$tenantId';
          }
        }
      }
    } catch (_) {}
    return key;
  }

  Future<void> _restoreCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _cacheKey();
      var raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) {
        // Pindahkan cache versi lama (global, satu perangkat) ke cache milik
        // akun aktif agar pengaturan yang sudah ada tidak hilang.
        raw = prefs.getString('public_settings_cache_v1');
        if (raw != null && raw.isNotEmpty) {
          await prefs.setString(key, raw);
        }
      }
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _publicSettings =
            decoded.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
        notifyListeners();
      }
    } catch (_) {
      // Cache rusak: abaikan, data server akan menggantikannya.
    }
  }

  Future<void> _persistCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(await _cacheKey(), jsonEncode(_publicSettings));
    } catch (_) {}
  }
}
