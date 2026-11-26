// Ürün kartı doldurma — AI'lı (fatura/OCR haritası) ve AI'sız (benzer ürün
// önerisi) yollar. Derin denetim 2026-11-26.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/urun_oneri.dart';
import 'package:market_plus/modeller/ocr_urun_model.dart';
import 'package:market_plus/modeller/urun_model.dart';
import 'package:market_plus/servisler/ai/ai_urun_ekle_servisi.dart';
import 'package:shared_preferences/shared_preferences.dart';

UrunModel u(
  int id,
  String ad, {
  String? grup,
  String? alt,
  String? marka,
  String birim = 'ADET',
  String kdv = '20',
}) =>
    UrunModel(
      id: id,
      urunAdi: ad,
      anaGrup: grup,
      altGrup: alt,
      marka: marka,
      birimAdi: birim,
      kdvOran: kdv,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Güvenli depo boş → Gemini anahtarı yok (AI'sız yol).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
  });

  group('Fatura satırı → form haritası (AI yolu)', () {
    final s = AiUrunEkleServisi();

    test('birim fiyat ALIŞ fiyatına gider, birim alanı bozulmaz', () {
      final m = s.ocrSatiriniCevir(OcrUrunModel(
        urunAdi: 'Ülker Çikolatalı Gofret',
        miktar: 24,
        birimAdi: 'AD',
        birimFiyat: 12.5,
        kdvOrani: 1,
        kod: '8690504012345',
      ));
      // ÖNCEDEN: birim_fiyat "birim" içerdiği için birim_adi'na eşleniyor,
      // birim "12.5" oluyor ve fiyat hiç gelmiyordu.
      expect(m['birim_adi'], 'ADET');
      expect(m['alis_fiyat'], 12.5);
      // ÖNCEDEN satış fiyatına yazılıyordu (ürün maliyetine satılırdı).
      expect(m.containsKey('satis_fiyati'), isFalse);
      expect(m['kdv_orani'], 1.0);
      expect(m['urun_adi'], 'Ülker Çikolatalı Gofret');
    });

    test('adı okunamayan satırda barkod ÜRÜN ADI yapılmaz', () {
      final m = s.ocrSatiriniCevir(OcrUrunModel(kod: '8690504012345', birimFiyat: 5));
      expect((m['urun_adi'] ?? '').toString(), isEmpty);
    });

    test('kategori: bilinmeyen grup "Diğer" olmaz, AI\'nin dediği kalır', () {
      expect(s.kategoriNormalizeTest('Süt Ürünleri'), 'Süt Ürünleri');
      expect(s.kategoriNormalizeTest('Atıştırmalık'), 'Atıştırmalık');
      expect(s.kategoriNormalizeTest('temizlik ürünleri'), 'Temizlik');
    });

    test('AI yokken kategori yedeği "Diğer" yazmaz', () async {
      final r = await s.urunKategoriOner('Ülker Çikolatalı Gofret');
      expect(r.containsKey('ana_grup'), isFalse);
      expect(r['alan1'], 'Ülker');
    });
  });

  group('Benzer ürün önerisi (AI\'sız)', () {
    final urunler = [
      u(1, 'Ülker Çikolatalı Gofret 36g', grup: 'ATIŞTIRMALIK', alt: 'Gofret', marka: 'Ülker', kdv: '1'),
      u(2, 'Eti Fındıklı Gofret', grup: 'ATIŞTIRMALIK', alt: 'Gofret', marka: 'Eti', kdv: '1'),
      u(3, 'Ülker Süt 1 Lt', grup: 'SÜT ÜRÜNLERİ', marka: 'Ülker', birim: 'ADET', kdv: '1'),
      u(4, 'Beyaz Peynir Tam Yağlı', grup: 'ŞARKÜTERİ', birim: 'KG', kdv: '1'),
      u(5, 'Beyaz Peynir Az Tuzlu', grup: 'ŞARKÜTERİ', birim: 'KG', kdv: '1'),
      u(6, 'Bulaşık Deterjanı Limon', grup: 'TEMİZLİK', kdv: '20'),
    ];

    test('kelimeler: ölçü ve sayılar atılır, Türkçe harf normalize', () {
      expect(UrunOneriMotoru.kelimeler('Ülker Çikolatalı Gofret 36g'),
          ['ulker', 'cikolatali', 'gofret']);
      expect(UrunOneriMotoru.kelimeler('Süt 1 Lt'), ['sut']);
    });

    test('grup / alt grup / KDV benzerlerden, marka addan', () {
      final o = UrunOneriMotoru.oner('Ülker Hindistan Cevizli Gofret', urunler);
      expect(o.anaGrup, 'ATIŞTIRMALIK');
      expect(o.altGrup, 'Gofret');
      expect(o.marka, 'Ülker');
      expect(o.kdv, '1');
      expect(o.ornekler, isNotEmpty);
    });

    test('marka grubu belirlemez (Ülker süt satıyor diye gofret süt olmaz)', () {
      final o = UrunOneriMotoru.oner('Ülker Gofret', urunler);
      expect(o.anaGrup, 'ATIŞTIRMALIK');
    });

    test('kg ürün: birim KG önerilir', () {
      final o = UrunOneriMotoru.oner('Beyaz Peynir Keçi', urunler);
      expect(o.anaGrup, 'ŞARKÜTERİ');
      expect(o.birim, 'KG');
    });

    test('marka adda geçmiyorsa uydurulmaz', () {
      expect(UrunOneriMotoru.oner('Fındıklı Gofret', urunler).marka, isNull);
    });

    test('benzeri olmayan ürün: öneri yok', () {
      expect(UrunOneriMotoru.oner('Oto Silecek Lastiği', urunler).bosMu, isTrue);
    });

    test('kararsız çoğunluk: grup önerilmez', () {
      final karisik = [
        u(1, 'Limon Kolonya', grup: 'KOZMETİK'),
        u(2, 'Limon Deterjan', grup: 'TEMİZLİK'),
      ];
      expect(UrunOneriMotoru.oner('Limon Sabun', karisik).anaGrup, isNull);
    });

    test('düzenlenen ürün kendine benzetilmez', () {
      final tek = [u(9, 'Kaşar Peyniri', grup: 'ŞARKÜTERİ')];
      expect(UrunOneriMotoru.oner('Kaşar Peyniri', tek, haricId: 9).anaGrup, isNull);
    });

    test('aynı adlı ürün (harf/boşluk farkıyla) bulunur', () {
      expect(UrunOneriMotoru.ayniAdli('  beyaz peynir   tam yağlı ', urunler)?.id, 4);
      expect(UrunOneriMotoru.ayniAdli('Beyaz Peynir', urunler), isNull);
    });
  });

  group('Doğrulayıcılar', () {
    test('GTIN: gerçek barkod geçer, stok kodu / bozuk sağlama geçmez', () {
      expect(gtinGecerli('8690504012345'), isFalse); // sağlama hatalı
      expect(gtinGecerli('8690504012344'), isTrue);
      expect(gtinGecerli('4006381333931'), isTrue); // EAN-13
      expect(gtinGecerli('96385074'), isTrue); // EAN-8
      expect(gtinGecerli('036000291452'), isTrue); // UPC-A
      expect(gtinGecerli('STK-0042'), isFalse);
      expect(gtinGecerli('12345'), isFalse);
      expect(gtinGecerli('0000000000000'), isFalse);
    });

    test('KDV: yalnız geçerli oranlar, "18.0" değil "18"', () {
      expect(kdvMetni(18.0), '18');
      expect(kdvMetni(1), '1');
      expect(kdvMetni(10.004), '10');
      expect(kdvMetni(17), isNull);
      expect(kdvMetni(10.5), isNull);
      expect(kdvMetni(null), isNull);
    });

    test('birim tanımlı birimlere eşlenir', () {
      const tanimli = ['ADET', 'KG', 'LİTRE', 'PAKET'];
      expect(birimEsle('Adet', tanimli), 'ADET');
      expect(birimEsle('AD', tanimli), 'ADET');
      expect(birimEsle('kilo', tanimli), 'KG');
      expect(birimEsle('Lt.', tanimli), 'LİTRE');
      expect(birimEsle('litre', tanimli), 'LİTRE');
      expect(birimEsle('Koli', tanimli), isNull); // tanımlı değil
      expect(birimEsle('', tanimli), isNull);
    });
  });

  // Canlı denemedeki gerçek fatura satırları (hatalar/fatura.html.pdf).
  group('Fatura fiyatı: koli + iskonto → adet başına net', () {
    test('SUCUK 180G (12), koli 2.155,92 ₺, %7 iskonto → adet 167,08', () {
      final f = faturaFiyatiCoz(
        ad: 'ANADOLU LEZZETİ SUCUK IİG 180G (12)',
        birim: 'Koli',
        birimFiyat: 2155.92,
        iskontoOrani: 7,
      );
      expect(f.koliMi, isTrue);
      expect(f.koliIci, 12);
      expect(f.adetFiyati, 167.08); // 2155,92 × 0,93 = 2005,01 ÷ 12
      expect(f.ad, 'ANADOLU LEZZETİ SUCUK IİG 180G'); // "(12)" ad değil
      expect(f.uyari, isNull);
    });

    test('koli içi okunamazsa fiyat YAZILMAZ, uyarı verilir', () {
      final f = faturaFiyatiCoz(ad: 'KASAP SUCUK 300G', birim: 'KOLİ', birimFiyat: 3401.52, iskontoOrani: 10);
      expect(f.koliMi, isTrue);
      expect(f.adetFiyati, isNull);
      expect(f.uyari, contains('koli içi adet okunamadı'));
    });

    test("12'li / x24 yazımı da koli içi sayılır", () {
      expect(faturaFiyatiCoz(ad: "Çay Bardağı 12'li", birim: 'Koli', birimFiyat: 120).koliIci, 12);
      expect(faturaFiyatiCoz(ad: 'Su 0,5 L x24', birim: 'Kasa', birimFiyat: 96).adetFiyati, 4.0);
    });

    test('adet birimli satır: yalnız iskonto düşülür, ad aynen kalır', () {
      final f = faturaFiyatiCoz(ad: 'Deterjan (3)', birim: 'Adet', birimFiyat: 100, iskontoOrani: 10);
      expect(f.koliMi, isFalse);
      expect(f.adetFiyati, 90.0);
      expect(f.ad, 'Deterjan (3)');
    });

    test('fiyatsız satır', () {
      expect(faturaFiyatiCoz(ad: 'X', birim: 'Adet', birimFiyat: 0).adetFiyati, isNull);
    });
  });
}
