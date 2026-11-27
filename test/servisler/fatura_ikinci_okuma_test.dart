// Faturadan ürün: satırların toplamı faturanın ara toplamıyla tutmazsa
// fatura BİR KEZ daha okunur, ara toplama yakın okuma seçilir.
// Canlı masaüstü test 2026-11-27 (hatalar/fatura kokakola.jpeg): hafif model
// 1. satırın ilk iskontosunu (%4,35) atladı — 1 adet 53,28 (doğrusu 49,91),
// fark 201,82 ₺.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/ai/ai_model_secici.dart';
import 'package:market_plus/servisler/ai/ai_urun_ekle_servisi.dart';
import 'package:shared_preferences/shared_preferences.dart';

String cevap(double satir1, {double ara = 5222.60}) => jsonEncode({
  'ara_toplam': ara,
  'urunler': [
    {
      'urun_adi': 'CC PET 1L 1x12',
      'miktar': 5,
      'birim_adi': 'Kasa',
      'birim_fiyat': 927.96,
      'toplam_tutar': satir1,
      'kdv_orani': 10,
      'koli_ici_adet': 12,
    },
    // Diğer 5 satırın net toplamı: 5.222,59 − 2.994,74 = 2.227,85
    {
      'urun_adi': 'Diğer',
      'miktar': 1,
      'birim_adi': 'Adet',
      'birim_fiyat': 2227.85,
      'toplam_tutar': 2227.85,
      'kdv_orani': 10,
    },
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late File gorsel;

  setUpAll(() {
    gorsel = File(
      '${Directory.systemTemp.createTempSync('fatura_').path}/fatura.jpg',
    )..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (c) async => c.method == 'read' ? 'test-anahtar' : null,
        );
    await AiModelSecici.modelKaydet('');
  });
  tearDown(() => AiModelSecici.testCagrisi = null);

  test(
    'ilk okuma tutmadı (1. satır 3.196,57), ikinci tuttu → ikinci kullanılır',
    () async {
      final cevaplar = [cevap(3196.57), cevap(2994.74)];
      var cagri = 0;
      AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
      final s = AiUrunEkleServisi();
      final satirlar = await s.faturaUrunleriCikar(gorsel);
      expect(cagri, 2);
      expect(s.sonOkumaTekrarlandi, isTrue);
      expect(satirlar.first['toplam_tutar'], 2994.74);
      expect(s.sonAraToplam, 5222.60);
    },
  );

  test('ilk okuma tuttu → ikinci kez okunmaz', () async {
    var cagri = 0;
    AiModelSecici.testCagrisi = (_) async {
      cagri++;
      return cevap(2994.74);
    };
    final s = AiUrunEkleServisi();
    final satirlar = await s.faturaUrunleriCikar(gorsel);
    expect(cagri, 1);
    expect(s.sonOkumaTekrarlandi, isFalse);
    expect(satirlar, hasLength(2));
  });

  test('iki okuma da tutmadı → ara toplama YAKIN olan seçilir', () async {
    // Üç okuma da tutmadı (en çok 1 + 2 okuma) → en yakın olan.
    final cevaplar = [cevap(3196.57), cevap(3000.00), cevap(3100.00)];
    var cagri = 0;
    AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
    final s = AiUrunEkleServisi();
    final satirlar = await s.faturaUrunleriCikar(gorsel);
    expect(cagri, 3);
    expect(satirlar.first['toplam_tutar'], 3000.00);
  });

  test('ikinci okuma daha kötüyse ilk okuma korunur', () async {
    final cevaplar = [cevap(3000.00), cevap(3500.00), cevap(3600.00)];
    var cagri = 0;
    AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
    final s = AiUrunEkleServisi();
    final satirlar = await s.faturaUrunleriCikar(gorsel);
    expect(satirlar.first['toplam_tutar'], 3000.00);
  });

  test('toplam tuttu ama satırda miktar ↔ tutar çelişkisi → ikinci okuma, çelişkisiz olan seçilir', () async {
    String miktarli(double m) => jsonEncode({
      'ara_toplam': 5222.60,
      'urunler': [
        {
          'urun_adi': 'CC PET 1L 1x12',
          'miktar': m,
          'birim_adi': 'Kasa',
          'birim_fiyat': 927.96,
          'iskonto_orani': 17.65, // AI'nın yanlış birleşik oranı
          'toplam_tutar': 2994.74,
          'kdv_orani': 10,
          'koli_ici_adet': 12,
        },
        {
          'urun_adi': 'Diğer',
          'miktar': 1,
          'birim_adi': 'Adet',
          'birim_fiyat': 2227.85,
          'toplam_tutar': 2227.85,
          'kdv_orani': 10,
        },
      ],
    });
    final cevaplar = [miktarli(1), miktarli(5)];
    var cagri = 0;
    AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
    final s = AiUrunEkleServisi();
    final satirlar = await s.faturaUrunleriCikar(gorsel);
    expect(cagri, 2);
    expect(satirlar.first['miktar'], 5.0);
  });

  test(
    'iki okuma üst üste yanlış, üçüncü doğru → üçüncü kullanılır, sonra durur',
    () async {
      final cevaplar = [cevap(3196.57), cevap(3100.00), cevap(2994.74)];
      var cagri = 0;
      AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
      final s = AiUrunEkleServisi();
      final satirlar = await s.faturaUrunleriCikar(gorsel);
      expect(cagri, 3);
      expect(satirlar.first['toplam_tutar'], 2994.74);
    },
  );

  test('ikinci okuma doğruysa üçüncüye geçilmez', () async {
    final cevaplar = [cevap(3196.57), cevap(2994.74)];
    var cagri = 0;
    AiModelSecici.testCagrisi = (_) async => cevaplar[cagri++];
    await AiUrunEkleServisi().faturaUrunleriCikar(gorsel);
    expect(cagri, 2);
  });
}
