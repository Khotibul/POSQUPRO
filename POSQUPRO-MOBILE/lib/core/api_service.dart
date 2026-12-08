import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'constants.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Decode JSON di isolate terpisah untuk payload besar (mis. katalog produk)
/// agar frame UI kasir tidak tersendat.
dynamic _decodeJson(String source) => jsonDecode(source);

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static const Duration _timeout = Duration(seconds: 20);
  static const Duration _uploadTimeout = Duration(seconds: 60);
  static const int _isolateDecodeThreshold = 100 * 1024;

  String? _token;
  bool _tokenLoaded = false;
  String _baseUrl = AppConstants.defaultBaseUrl;

  /// Satu koneksi dipakai ulang untuk semua request (HTTP keep-alive).
  /// Sebelumnya setiap panggilan membuka koneksi + TLS baru, sehingga rangkaian
  /// request setelah login terasa lambat di jaringan seluler.
  final http.Client _client = http.Client();

  String get baseUrl => _baseUrl;

  /// Menormalkan URL server: selalu memakai skema http/https dan berakhiran
  /// `/api`. Ini mencegah kesalahan umum seperti `posqupro.co-id.id` tanpa
  /// skema atau `https://host/api/` dengan garis miring ganda.
  static String normalizeBaseUrl(String url) {
    var value = url.trim();
    if (value.isEmpty) return AppConstants.defaultBaseUrl;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }
    value = value.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(value);
    if (uri == null) return AppConstants.defaultBaseUrl;
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (path.isEmpty) return '$value/api';
    return value;
  }

  void setToken(String? token) {
    _token = token;
    _tokenLoaded = true;
  }

  void setBaseUrl(String url) {
    final normalized = normalizeBaseUrl(url);
    _baseUrl = normalized;
    ApiConstants.baseUrl = normalized;
  }

  void initFromConfig(String baseUrl) {
    setBaseUrl(baseUrl);
  }

  Future<Map<String, String>> _headers() async {
    // Token disimpan di memori setelah login/auto-login; hindari membaca
    // SharedPreferences pada setiap request agar respons menu lebih cepat.
    if (!_tokenLoaded) {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(AppConstants.tokenKey);
      _tokenLoaded = true;
    }
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request, {
    bool retry = false,
    Duration timeout = _timeout,
  }) async {
    var attempts = retry ? 2 : 1;
    Object? lastError;
    while (attempts > 0) {
      attempts--;
      try {
        final response = await request().timeout(timeout);
        return await _handleResponse(response);
      } on TimeoutException {
        // Timeout tidak diulang: menunggu dua kali lipat hanya membuat kasir
        // menunggu lebih lama pada jaringan yang memang lambat.
        return {
          'success': false,
          'message': 'Koneksi timeout. Periksa jaringan internet Anda.',
        };
      } on SocketException {
        // Koneksi putus sesaat (perpindahan sinyal) sering pulih jika dicoba
        // sekali lagi. Hanya request idempoten (GET) yang mengaktifkan retry.
        lastError = 'socket';
        if (attempts == 0) {
          return {
            'success': false,
            'message':
                'Tidak ada koneksi internet atau server tidak terjangkau.',
          };
        }
        await Future.delayed(const Duration(milliseconds: 250));
      } on http.ClientException {
        lastError = 'client';
        if (attempts == 0) {
          return {
            'success': false,
            'message': 'Gagal terhubung ke server. Periksa alamat server Anda.',
          };
        }
      } catch (e) {
        return {'success': false, 'message': 'Terjadi kesalahan: $e'};
      }
    }
    return {
      'success': false,
      'message': lastError == 'timeout'
          ? 'Koneksi timeout. Periksa jaringan internet Anda.'
          : 'Gagal terhubung ke server.',
    };
  }

  Future<Map<String, dynamic>> get(String endpoint,
      {Map<String, String>? queryParams}) {
    return _send(
      () async {
        final uri = Uri.parse('$_baseUrl$endpoint')
            .replace(queryParameters: queryParams);
        return _client.get(uri, headers: await _headers()).timeout(_timeout);
      },
      retry: true,
    );
  }

  /// Panggil endpoint ringan lebih awal untuk membangunkan backend dan
  /// membuka koneksi TLS, supaya tombol Masuk tidak menunggu server dingin.
  /// Kegagalan diabaikan karena ini hanya pemanasan.
  Future<void> warmUp() async {
    try {
      await _client
          .get(
            Uri.parse('$_baseUrl/v1/user'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Pemanasan bersifat opsional.
    }
  }

  Future<Map<String, dynamic>> post(String endpoint,
      {Map<String, dynamic>? body}) {
    return _send(() async {
      return _client
          .post(
            Uri.parse('$_baseUrl$endpoint'),
            headers: await _headers(),
            body: jsonEncode(body ?? {}),
          )
          .timeout(_timeout);
    });
  }

  Future<Map<String, dynamic>> put(String endpoint,
      {Map<String, dynamic>? body}) {
    return _send(() async {
      return _client
          .put(
            Uri.parse('$_baseUrl$endpoint'),
            headers: await _headers(),
            body: jsonEncode(body ?? {}),
          )
          .timeout(_timeout);
    });
  }

  Future<Map<String, dynamic>> delete(String endpoint) {
    return _send(() async {
      return _client
          .delete(Uri.parse('$_baseUrl$endpoint'), headers: await _headers())
          .timeout(_timeout);
    });
  }

  Future<Map<String, dynamic>> postMultipart(
    String endpoint, {
    required String fileField,
    required String filePath,
    Map<String, String>? fields,
  }) {
    return _send(() async {
      final headers = await _headers();
      headers.remove('Content-Type'); // http menambahkan boundary sendiri
      final request =
          http.MultipartRequest('POST', Uri.parse('$_baseUrl$endpoint'))
            ..headers.addAll(headers);
      if (fields != null) request.fields.addAll(fields);
      request.files.add(await http.MultipartFile.fromPath(fileField, filePath));
      final streamed = await _client.send(request).timeout(_uploadTimeout);
      return http.Response.fromStream(streamed);
    }, timeout: _uploadTimeout);
  }

  /// Upload hasil generate lokal (byte) tanpa menulis file sementara.
  Future<Map<String, dynamic>> postMultipartBytes(
    String endpoint, {
    required String fileField,
    required Uint8List bytes,
    required String filename,
    Map<String, String>? fields,
  }) {
    return _send(() async {
      final headers = await _headers();
      headers.remove('Content-Type'); // http menambahkan boundary sendiri
      final request =
          http.MultipartRequest('POST', Uri.parse('$_baseUrl$endpoint'))
            ..headers.addAll(headers);
      if (fields != null) request.fields.addAll(fields);
      request.files.add(
        http.MultipartFile.fromBytes(fileField, bytes, filename: filename),
      );
      final streamed = await _client.send(request).timeout(_uploadTimeout);
      return http.Response.fromStream(streamed);
    }, timeout: _uploadTimeout);
  }

  /// Endpoint sumber tunggal (GET/POST/PUT resource) membungkus objek dengan
  /// `{"data": {...}}`. Buka satu lapis bungkusan agar model menerima objek
  /// yang benar, bukan map wrapper-nya (yang menghasilkan id=0 / name='').
  static Map<String, dynamic> unwrapResource(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is! Map) return <String, dynamic>{};
    final inner = data['data'];
    if (inner is Map) {
      return Map<String, dynamic>.from(inner);
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> _handleResponse(http.Response response) async {
    dynamic body;
    final text = response.body;
    try {
      if (text.isEmpty) {
        body = <String, dynamic>{};
      } else if (text.length > _isolateDecodeThreshold) {
        body = await compute(_decodeJson, text);
      } else {
        body = jsonDecode(text);
      }
    } catch (_) {
      body = <String, dynamic>{};
    }
    if (body is! Map) body = <String, dynamic>{};

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return {'success': true, 'data': body};
    }

    if (response.statusCode == 401) {
      return {
        'success': false,
        'message': body['message'] ?? 'Unauthorized',
        'unauthorized': true,
      };
    }

    // Laravel mengirim pesan validasi spesifik di `errors`. Tampilkan pesan
    // pertama (mis. stok tidak cukup) agar kasir tahu penyebab kegagalan.
    String? validationMessage;
    final errors = body['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) {
        validationMessage = first.first?.toString();
      } else if (first != null) {
        validationMessage = first.toString();
      }
    }

    return {
      'success': false,
      'status': response.statusCode,
      'message': validationMessage ?? body['message'] ?? 'Terjadi kesalahan',
      'errors': errors,
      'subscription_required':
          response.statusCode == 402 || body['code'] == 'subscription_inactive',
      'feature_not_in_plan': body['code'] == 'feature_not_in_plan',
    };
  }
}
