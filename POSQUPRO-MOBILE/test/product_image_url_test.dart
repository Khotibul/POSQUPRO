import 'package:flutter_test/flutter_test.dart';
import 'package:posqupro_mobile/core/api_service.dart';
import 'package:posqupro_mobile/core/product_image_url.dart';

void main() {
  setUp(() {
    ApiService().setBaseUrl('https://posqupro.co-id.id/api');
  });

  test('path relatif memakai origin API tanpa garis miring ganda', () {
    expect(
      resolveProductImageUrl('/storage/products/a.jpg'),
      'https://posqupro.co-id.id/storage/products/a.jpg',
    );
    expect(
      resolveProductImageUrl('storage/products/a.jpg'),
      'https://posqupro.co-id.id/storage/products/a.jpg',
    );
  });

  test('URL localhost diarahkan ke host API aktif', () {
    expect(
      resolveProductImageUrl('http://127.0.0.1:8000/storage/products/a.jpg'),
      'https://posqupro.co-id.id/storage/products/a.jpg',
    );
  });

  test('URL gambar eksternal dibiarkan apa adanya', () {
    const url = 'https://cdn.example.com/products/a.jpg';
    expect(resolveProductImageUrl(url), url);
  });
}
