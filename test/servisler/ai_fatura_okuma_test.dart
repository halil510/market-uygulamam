// Kamera / dosyadan fatura okuma — "hiçbir şey bulamadı" yerine gerçek neden.
// Kullanıcı bulgusu (2026-11-26): kamera ile fatura okutunca hep "bulunamadı".
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/ai/ai_vision_servisi.dart';

void main() {
  group('Hata nedeni kullanıcıya anlaşılır yazılır', () {
    String n(Object e) => AiVisionServisi.hataNedeni(e);

    test('geçersiz anahtar', () {
      expect(n(Exception('API key not valid. Please pass a valid API key.')),
          contains('anahtarı geçersiz'));
    });
    test('kota (429)', () {
      expect(n(Exception('429 RESOURCE_EXHAUSTED: Quota exceeded')), contains('kullanım sınırı'));
    });
    test('internet yok', () {
      expect(n(const SocketException('Failed host lookup')), contains('İnternet'));
    });
    test('zaman aşımı', () {
      expect(n(TimeoutException('t')), contains('zamanında cevap vermedi'));
    });
    test('Google yoğun (503) — canlı denemede görülen gerçek hata', () {
      final e = Exception('GenerativeAIException: Server Error [503]: This model is '
          'currently experiencing high demand.');
      expect(AiVisionServisi.yogunlukHatasi(e), isTrue);
      expect(n(e), contains('çok yoğun'));
    });
    test('model yok', () {
      expect(n(Exception('models/x is not found for API version v1beta')), contains('Gemini modeline'));
    });
    test('bilinmeyen hata ilk satırıyla gösterilir', () {
      expect(n(Exception('garip bir şey\nyığın')), startsWith('AI hatası: Exception: garip bir şey'));
    });
  });

  group('Gemini cevabı çözülür', () {
    test('{"urunler":[…]}', () {
      final l = AiVisionServisi.urunListesiCoz('{"urunler":[{"urun_adi":"Gofret","birim_fiyat":5}]}');
      expect(l, hasLength(1));
      expect(l!.first['urun_adi'], 'Gofret');
    });
    test('düz liste de kabul edilir (önceden "bulunamadı" sayılıyordu)', () {
      expect(AiVisionServisi.urunListesiCoz('[{"urun_adi":"Çay"}]'), hasLength(1));
    });
    test('markdown çitli cevap', () {
      expect(AiVisionServisi.urunListesiCoz('```json\n{"urunler":[{"urun_adi":"Su"}]}\n```'),
          hasLength(1));
    });
    test('ürün yok → boş liste; anlamsız → null', () {
      expect(AiVisionServisi.urunListesiCoz('{"urunler":[]}'), isEmpty);
      expect(AiVisionServisi.urunListesiCoz('{"urunler":null}'), isEmpty);
      expect(AiVisionServisi.urunListesiCoz(''), isNull);
      expect(AiVisionServisi.urunListesiCoz('"metin"'), isNull);
    });
  });
}
