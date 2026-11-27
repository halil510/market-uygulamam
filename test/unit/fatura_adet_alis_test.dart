// Faturadan ürün eklerken ADET başına alış (KDV hariç + KDV dahil) hesabı.
// Kullanıcı isteği 2026-11-27: "faturayı okutunca içindeki adede göre alış ve
// alış KDV'liyi hesaplayarak yazsın". Gerçek satırlar: hatalar/fatura.html.pdf
// (BİZİMYAKI e-Fatura, 24-11-2026).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/urun_oneri.dart';
import 'package:market_plus/modeller/ocr_urun_model.dart';
import 'package:market_plus/servisler/ai/ai_urun_ekle_servisi.dart';
import 'package:market_plus/servisler/ai/ai_vision_servisi.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
  });

  group('Gerçek fatura (BİZİMYAKI, %1 KDV, koli + iskonto)', () {
    test('SUCUK 180G (12): 2.155,92 −%7 = 2.005,01 ÷ 12 → 167,08 / KDV dahil 168,75', () {
      final f = faturaFiyatiCoz(
        ad: 'ANADOLU LEZZETİ SUCUK IİG 180G (12)',
        birim: 'Koli',
        birimFiyat: 2155.92,
        iskontoOrani: 7,
        miktar: 1,
        toplamTutar: 2005.01,
        kdvOrani: 1,
        koliIciAdet: 12,
      );
      expect(f.koliMi, isTrue);
      expect(f.koliIci, 12);
      expect(f.koliIciKaynak, 'fatura');
      expect(f.adetFiyati, 167.08);
      expect(f.adetFiyatiKdvDahil, 168.75);
      expect(f.kdvOrani, 1);
      expect(f.ad, 'ANADOLU LEZZETİ SUCUK IİG 180G');
      expect(f.hesap, contains('÷ 12 adet'));
      expect(f.uyari, isNull);
    });

    test(
      'KASAP SUCUK 300G (12): 3.401,52 −%10 ÷ 12 → 255,11 / KDV dahil 257,67',
      () {
        final f = faturaFiyatiCoz(
          ad: 'ANADOLU LEZZETİ KASAP SUCUK. IİG 300G (12)',
          birim: 'Koli',
          birimFiyat: 3401.52,
          iskontoOrani: 10,
          miktar: 1,
          toplamTutar: 3061.37,
          kdvOrani: 1,
        );
        expect(f.koliIci, 12);
        expect(f.koliIciKaynak, 'ad'); // AI koli içi vermese de addan
        expect(f.adetFiyati, 255.11);
        expect(f.adetFiyatiKdvDahil, 257.67);
      },
    );

    test('satır haritasından (AI servisi çıktısı) aynı sonuç', () {
      final f = faturaFiyatiSatirdan({
        'urun_adi': 'ANADOLU LEZZETİ SUCUK IİG 180G (12)',
        'birim_adi': 'KOLİ',
        'alis_fiyat': 2155.92,
        'iskonto_orani': 7.0,
        'miktar': 1.0,
        'toplam_tutar': 2005.01,
        'kdv_orani': 1.0,
        'koli_ici_adet': 12.0,
        'toplam_adet': 0.0, // okunamadı
        'fiyat_kdv_dahil': false,
      });
      expect(f.adetFiyati, 167.08);
      expect(f.adetFiyatiKdvDahil, 168.75);
    });
  });

  group('Koli içi adet kaynakları', () {
    test(
      'faturadaki Toplam Adet ÷ miktar en sağlam kaynak (birim Paket yazsa da)',
      () {
        final f = faturaFiyatiCoz(
          ad: 'Bisküvi 80 G',
          birim: 'Paket',
          birimFiyat: 120,
          miktar: 5,
          toplamAdet: 60,
          kdvOrani: 10,
        );
        expect(f.koliIci, 12);
        expect(f.koliIciKaynak, 'toplam adet');
        expect(f.adetFiyati, 10.0);
        expect(f.adetFiyatiKdvDahil, 11.0);
      },
    );

    test('AI koli içi adet: adda işaret yoksa kullanılır', () {
      final f = faturaFiyatiCoz(
        ad: 'Kola 330 ML',
        birim: 'Koli',
        birimFiyat: 240,
        koliIciAdet: 24,
      );
      expect(f.koliIci, 24);
      expect(f.adetFiyati, 10.0);
      expect(f.ad, 'Kola 330 ML');
    });

    test('toplam adet miktara tam bölünmüyorsa koli içi sayılmaz', () {
      final f = faturaFiyatiCoz(
        ad: 'Peynir',
        birim: 'Adet',
        birimFiyat: 50,
        miktar: 4,
        toplamAdet: 10,
      );
      expect(f.koliMi, isFalse);
      expect(f.adetFiyati, 50.0);
    });

    test('birim Adet iken AI koli içi verse de fiyat bölünmez', () {
      final f = faturaFiyatiCoz(
        ad: 'Deterjan (3)',
        birim: 'Adet',
        birimFiyat: 100,
        koliIciAdet: 3,
      );
      expect(f.koliMi, isFalse);
      expect(f.adetFiyati, 100.0);
      expect(f.ad, 'Deterjan (3)');
    });

    test(
      'gramaj koli içi değildir: koli içi yoksa fiyat YAZILMAZ, uyarı verilir',
      () {
        final f = faturaFiyatiCoz(
          ad: 'SUCUK 180G',
          birim: 'Koli',
          birimFiyat: 2000,
          kdvOrani: 1,
        );
        expect(f.koliMi, isTrue);
        expect(f.adetFiyati, isNull);
        expect(f.adetFiyatiKdvDahil, isNull);
        expect(f.uyari, contains('koli içi adet okunamadı'));
      },
    );
  });

  group('Satır tutarı çapraz kontrolü', () {
    test('iskonto sütunu okunamadı: satır tutarı ÷ miktar net fiyattır', () {
      final f = faturaFiyatiCoz(
        ad: 'Un 5 KG',
        birim: 'Adet',
        birimFiyat: 100,
        miktar: 2,
        toplamTutar: 180,
      );
      expect(f.adetFiyati, 90.0);
      expect(f.hesap, contains('satır tutarı'));
    });

    test(
      'satır tutarı birim fiyattan yüksekse (KDV dahil yazılmış) dokunulmaz',
      () {
        final f = faturaFiyatiCoz(
          ad: 'Un 5 KG',
          birim: 'Adet',
          birimFiyat: 100,
          miktar: 2,
          toplamTutar: 240,
        );
        expect(f.adetFiyati, 100.0);
      },
    );

    test(
      'iskonto oranı okunmuşsa satır tutarına bakılmaz (çift düşme yok)',
      () {
        final f = faturaFiyatiCoz(
          ad: 'Un',
          birim: 'Adet',
          birimFiyat: 100,
          iskontoOrani: 10,
          miktar: 2,
          toplamTutar: 180,
        );
        expect(f.adetFiyati, 90.0);
      },
    );

    test('birim fiyat yoksa satır tutarı ÷ miktar', () {
      final f = faturaFiyatiCoz(
        ad: 'Un',
        birim: 'Adet',
        birimFiyat: null,
        miktar: 4,
        toplamTutar: 200,
      );
      expect(f.adetFiyati, 50.0);
    });
  });

  group('KDV', () {
    test('KDV hariç fiyat + KDV → KDV dahil alış', () {
      final f = faturaFiyatiCoz(
        ad: 'Süt',
        birim: 'Adet',
        birimFiyat: 25,
        kdvOrani: 10,
      );
      expect(f.adetFiyati, 25.0);
      expect(f.adetFiyatiKdvDahil, 27.5);
    });

    test('fiş: fiyat KDV dahil yazılmış → KDV hariç geri hesaplanır', () {
      final f = faturaFiyatiCoz(
        ad: 'Süt',
        birim: 'Adet',
        birimFiyat: 120,
        kdvOrani: 20,
        fiyatKdvDahil: true,
      );
      expect(f.adetFiyati, 100.0);
      expect(f.adetFiyatiKdvDahil, 120.0);
    });

    test('KDV dahil fiyat, KDV okunamadı → yalnız KDV dahil, uyarı', () {
      final f = faturaFiyatiCoz(
        ad: 'Süt',
        birim: 'Adet',
        birimFiyat: 120,
        fiyatKdvDahil: true,
      );
      expect(f.adetFiyati, isNull);
      expect(f.adetFiyatiKdvDahil, 120.0);
      expect(f.uyari, contains('KDV oranı okunamadı'));
    });

    test('KDV 0 "okunamadı" sayılır (satır haritası)', () {
      final f = faturaFiyatiSatirdan({
        'urun_adi': 'Süt',
        'birim_adi': 'ADET',
        'alis_fiyat': 25.0,
        'kdv_orani': 0.0,
      });
      expect(f.kdvOrani, isNull);
      expect(f.adetFiyatiKdvDahil, isNull);
      expect(f.adetFiyati, 25.0);
    });
  });

  group('AI yanıtı → model → form haritası', () {
    test(
      '"2.155,92" metin olarak gelse de çözülür (önceden null oluyordu)',
      () {
        final m = OcrUrunModel.fromJson({
          'urun_adi': 'SUCUK (12)',
          'birim_fiyat': '2.155,92',
          'iskonto_orani': '%7,00',
          'koli_ici_adet': '12',
          'fiyat_kdv_dahil': 'false',
        });
        expect(m.birimFiyat, 2155.92);
        expect(m.iskontoOrani, 7.0);
        expect(m.koliIciAdet, 12.0);
        expect(m.fiyatKdvDahil, isFalse);
        expect(
          m.copyWith(guven: 0.5).koliIciAdet,
          12.0,
        ); // copyWith alan kaybı yok
      },
    );

    test('koli_ici_adet / toplam_adet MİKTAR\'ı ezmez, fiyat_kdv_dahil fiyatı ezmez', () {
      final m = AiUrunEkleServisi().ocrSatiriniCevir(
        OcrUrunModel(
          urunAdi: 'SUCUK (12)',
          miktar: 1,
          birimAdi: 'Koli',
          birimFiyat: 2155.92,
          koliIciAdet: 12,
          toplamAdet: 12,
          fiyatKdvDahil: false,
        ),
      );
      expect(m['miktar'], 1.0);
      expect(m['alis_fiyat'], 2155.92);
      expect(m['koli_ici_adet'], 12.0);
      expect(m['toplam_adet'], 12.0);
      expect(m['fiyat_kdv_dahil'], isFalse);
    });

    test('AI istemi yeni alanları ve kuralları içerir', () {
      const s = AiVisionServisi.faturaSatirSemasi;
      expect(s, contains('koli_ici_adet'));
      expect(s, contains('toplam_adet'));
      expect(s, contains('fiyat_kdv_dahil'));
      expect(s, contains('koli içi adet DEĞİLDİR'));
    });
  });
}
