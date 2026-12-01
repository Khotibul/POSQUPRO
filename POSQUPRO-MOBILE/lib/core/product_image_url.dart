import '../core/api_service.dart';

/// Normalisasi path foto produk menjadi URL absolut yang bisa dipakai
/// Image.network (API online, mode offline/local, atau path relatif /storage).
String? resolveProductImageUrl(dynamic value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty || raw == 'null') return null;

  final baseUri = Uri.tryParse(ApiService().baseUrl);
  final origin = (baseUri == null
          ? ApiService().baseUrl.replaceFirst(RegExp(r'/api$'), '')
          : baseUri.replace(path: '', query: null, fragment: null).toString())
      .replaceAll(RegExp(r'/+$'), '');

  // URL protocol-relative (//host/path) mengikuti skema API.
  if (raw.startsWith('//')) {
    return '${baseUri?.scheme ?? 'https'}:$raw';
  }

  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    final uri = Uri.tryParse(raw);

    // Beberapa data lama menyimpan URL localhost/emulator. Di perangkat Android
    // alamat itu tidak bisa dijangkau, jadi arahkan ke host API yang aktif.
    if (uri != null &&
        baseUri != null &&
        _isLoopback(uri.host) &&
        !_isLoopback(baseUri.host)) {
      // Uri.replace mempertahankan port lama saat port bernilai null, jadi
      // bangun URI baru agar port localhost (mis. :8000) ikut dibuang.
      return Uri(
        scheme: baseUri.scheme,
        userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
        host: baseUri.host,
        port: baseUri.hasPort ? baseUri.port : null,
        path: uri.path,
        query: uri.hasQuery ? uri.query : null,
        fragment: uri.hasFragment ? uri.fragment : null,
      ).toString();
    }
    return raw;
  }

  final path = raw.startsWith('/') ? raw : '/$raw';
  return '$origin$path';
}

bool _isLoopback(String host) {
  final lower = host.toLowerCase();
  return lower == 'localhost' ||
      lower == '127.0.0.1' ||
      lower == '10.0.2.2' ||
      lower == '::1';
}

/// Ambil nilai foto pertama yang tidak kosong (photo asli lebih diprioritaskan
/// daripada image yang mungkin sudah diberi banner teks).
String? firstNonEmpty(List<dynamic> values) {
  for (final v in values) {
    if (v == null) continue;
    final s = v.toString().trim();
    if (s.isNotEmpty && s != 'null') return s;
  }
  return null;
}
