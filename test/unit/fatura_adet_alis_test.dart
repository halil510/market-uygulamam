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
      'KASAP SUCUK 300G (12): 3.401,52 −%10 ÷ 12 → 255,11 / KDV dahil 257,66',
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
        expect(f.adetFiyatiKdvDahil, 257.66); // 255,11 × 1,01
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

  // hatalar/fatura kokakola.jpeg — e-İrsaliye, satır altında zincir iskonto
  // ("** TUR PROM İSK"), KDV yalnız altta (%10), sütun "Adet Fiyatı" ama
  // değer KASA fiyatı. Beklenen değerler elle: brüt 7.515,36, iskonto
  // 2.292,76 (Ür.Düz. 2.156,56 + Prom 136,20), ara toplam 5.222,60.
  group('Coca-Cola irsaliyesi (zincir iskonto, kasa, alt KDV %10)', () {
    test('CC PET 1L 1x12: 5 kasa, 4.639,80 − 201,83 − 1.443,23 = 2.994,74 ÷ 60 → 49,91', () {
      // AI iki iskontoyu tek orana yuvarladı (%35,46); satır tutarı esas alınır.
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12 12xDSI DYS',
        birim: 'KASA',
        birimFiyat: 927.96,
        iskontoOrani: 35.46,
        miktar: 5,
        toplamTutar: 2994.74,
        kdvOrani: 10,
        koliIciAdet: 12,
      );
      expect(f.koliIci, 12);
      expect(f.adetFiyati, 49.91);
      expect(f.adetFiyatiKdvDahil, 54.9);
      expect(f.hesap, contains('%35,46')); // Türkçe virgül
    });

    test(
      '6 satırın hepsi: adet alışları ve satır toplamları faturayla tutar',
      () {
        // (ad, kasa fiyatı, iskonto %, miktar, net satır, koli içi, beklenen adet)
        final satirlar = [
          ('CC PET 1L 1x12 12xDSI DYS', 927.96, 35.46, 5.0, 2994.74, 12, 49.91),
          (
            'FAN POR. PET 1L PRO. C+ (ROS) DYS',
            927.96,
            32.52,
            1.0,
            626.19,
            12,
            52.18,
          ),
          (
            'FANTA PORTAKAL PET2L 1X6DYS PXE',
            447.60,
            13.67,
            1.0,
            386.41,
            6,
            64.40,
          ),
          (
            'FT MANGO ANNS P1.5 NBFREMIX DYS',
            457.80,
            24.89,
            1.0,
            343.85,
            6,
            57.31,
          ),
          (
            'FAN OR P2,5L1X6UB DHDE UTC26PXE',
            493.68,
            17.13,
            1.0,
            409.11,
            6,
            68.19,
          ),
          (
            'CC LS P2,5L 1X6UB DHDE UTC26PXE',
            548.52,
            15.72,
            1.0,
            462.29,
            6,
            77.05,
          ),
        ];
        var araToplam = 0.0;
        for (final s in satirlar) {
          final f = faturaFiyatiCoz(
            ad: s.$1,
            birim: 'KASA',
            birimFiyat: s.$2,
            iskontoOrani: s.$3,
            miktar: s.$4,
            toplamTutar: s.$5,
            kdvOrani: 10,
            koliIciAdet: s.$6,
          );
          expect(f.adetFiyati, s.$7, reason: s.$1);
          araToplam += s.$5;
        }
        // Satır netleri toplamı 5.222,59; faturadaki Ara Toplam 5.222,60 —
        // fark faturanın kendi kuruş yuvarlaması (iskonto toplamı 2.292,76).
        expect(
          (araToplam - 5222.60).abs(),
          lessThanOrEqualTo(0.011),
        ); // faturadaki Ara Toplam
      },
    );

    test('AI koli içi vermezse addaki "1X6" / "P2,5L1X6UB" okunur', () {
      expect(
        faturaFiyatiCoz(
          ad: 'FANTA PORTAKAL PET2L 1X6DYS PXE',
          birim: 'Kasa',
          birimFiyat: 447.60,
        ).koliIci,
        6,
      );
      expect(
        faturaFiyatiCoz(
          ad: 'FAN OR P2,5L1X6UB DHDE',
          birim: 'Kasa',
          birimFiyat: 493.68,
        ).koliIci,
        6,
      );
      expect(
        faturaFiyatiCoz(
          ad: 'CC PET 1L 1x12 12xDSI',
          birim: 'Kasa',
          birimFiyat: 927.96,
        ).koliIci,
        12,
      );
      // 11X... ya da 1X1 koli içi değildir.
      expect(
        faturaFiyatiCoz(
          ad: 'Kağıt 11X20',
          birim: 'Koli',
          birimFiyat: 100,
        ).koliIci,
        isNull,
      );
    });

    test(
      'fiyat gerçekten ADET başına yazılmışsa ("Adet Fiyatı") yeniden bölünmez',
      () {
        // 1 kasa × 12 adet × 77,33 = 927,96 satır tutarı.
        final f = faturaFiyatiCoz(
          ad: 'Kola 1L',
          birim: 'Kasa',
          birimFiyat: 77.33,
          miktar: 1,
          toplamTutar: 927.96,
          koliIciAdet: 12,
          kdvOrani: 10,
        );
        expect(f.koliIci, 12);
        expect(f.adetFiyati, 77.33);
        expect(f.hesap, contains('adet başına'));
      },
    );

    test(
      'satır tutarı orandan çok farklıysa (yanlış okunmuş) orana güvenilir',
      () {
        final f = faturaFiyatiCoz(
          ad: 'Su (12)',
          birim: 'Koli',
          birimFiyat: 120,
          iskontoOrani: 10,
          miktar: 1,
          toplamTutar: 300, // anlamsız
        );
        expect(f.adetFiyati, 9.0); // 120 × 0,9 ÷ 12
      },
    );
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

  group('Belge sağlaması (satırlar ↔ faturanın ara toplamı)', () {
    Map<String, dynamic> satir(double tutar) => {'toplam_tutar': tutar};
    final coke = [2994.74, 626.19, 386.41, 343.85, 409.11, 462.29];

    test(
      'doğru okunan Coca-Cola: 5.222,59 ↔ 5.222,60 kuruş farkı uyarı DEĞİL',
      () {
        expect(faturaToplamUyarisi(coke.map(satir).toList(), 5222.60), isNull);
      },
    );

    test('canlıda yanlış okunan satır (409,11 → 408,11) yakalanır', () {
      final yanlis = [...coke]..[4] = 408.11;
      final u = faturaToplamUyarisi(yanlis.map(satir).toList(), 5222.60);
      expect(u, isNotNull);
      expect(u, contains('yanlış okunmuş olabilir'));
      expect(u, contains('₺1,01'));
    });

    test('BİZİMYAKI: 2.005,01 + 3.061,37 = 5.066,38 (Vergiler dahil 5.117,04 − KDV 50,66)', () {
      expect(
        faturaToplamUyarisi([satir(2005.01), satir(3061.37)], 5066.38),
        isNull,
      );
    });

    test('satır tutarı yoksa fiyat × miktar × (1 − iskonto) kullanılır', () {
      final satirlar = [
        {'alis_fiyat': 100.0, 'miktar': 2.0, 'iskonto_orani': 10.0},
        {'alis_fiyat': 50.0, 'miktar': 1.0},
      ];
      expect(faturaToplamUyarisi(satirlar, 230), isNull);
      expect(faturaToplamUyarisi(satirlar, 250), isNotNull);
    });

    test('ara toplam okunamadı / satır eksik → sağlama yapılmaz (null)', () {
      expect(faturaToplamUyarisi(coke.map(satir).toList(), null), isNull);
      expect(
        faturaToplamUyarisi([
          {'urun_adi': 'X'},
        ], 100),
        isNull,
      );
    });

    test('Gemini cevabından ara toplam okunur', () {
      expect(
        AiVisionServisi.araToplamCoz(
          '```json\n{"ara_toplam": 5222.6, "urunler": []}\n```',
        ),
        5222.6,
      );
      expect(
        AiVisionServisi.araToplamCoz(
          '{"ara_toplam": "5.222,60", "urunler": []}',
        ),
        5222.6,
      );
      expect(AiVisionServisi.araToplamCoz('{"urunler": []}'), isNull);
      expect(AiVisionServisi.araToplamCoz('[{"urun_adi": "X"}]'), isNull);
      expect(AiVisionServisi.araToplamCoz('bozuk'), isNull);
      expect(AiVisionServisi.faturaSatirSemasi, contains('ara_toplam'));
    });
  });

  // Canlı masaüstü 2026-11-27, 2. okuma: AI 1. satıra "%17,65", 2. satıra
  // "%3,25" dedi ama satır TUTARLARI doğruydu (2.994,74 / 626,19). Oran
  // kullanılınca 1 adet 63,68 ve 74,82 çıkıyordu (doğrusu 49,91 ve 52,18).
  group('Oran ↔ satır tutarı çelişkisi', () {
    FaturaFiyati satir1({String? kaynak}) => faturaFiyatiCoz(
      ad: 'CC PET 1L 1x12',
      birim: 'Kasa',
      birimFiyat: 927.96,
      iskontoOrani: 17.65,
      miktar: 5,
      toplamTutar: 2994.74,
      kdvOrani: 10,
      koliIciAdet: 12,
      netKaynagi: kaynak,
    );

    test(
      'belge kaynağı söylenmezse basılı tutar esas alınır, satır uyarılır',
      () {
        final f = satir1();
        expect(f.adetFiyati, 49.91);
        expect(f.uyari, contains('uyuşmuyor'));
        expect(f.uyari, contains('CC PET 1L'));
      },
    );

    test("belge 'tutar' diyorsa tutar esas, uyarı yok", () {
      final f = satir1(kaynak: 'tutar');
      expect(f.adetFiyati, 49.91);
      expect(f.uyari, isNull);
    });

    test("belge 'oran' diyorsa oran esas (satır tutarı yanlış okunmuş)", () {
      // Fanta 2L: AI tutarı 385,81 okudu, doğrusu 447,60 × (1 − %13,67) = 386,41.
      final f = faturaFiyatiCoz(
        ad: 'FANTA PORTAKAL PET2L 1X6DYS',
        birim: 'Kasa',
        birimFiyat: 447.60,
        iskontoOrani: 13.67,
        miktar: 1,
        toplamTutar: 385.81,
        kdvOrani: 10,
        koliIciAdet: 6,
        netKaynagi: 'oran',
      );
      expect(f.adetFiyati, 64.40);
    });

    test('faturaNetKaynagiSec: tutarlar tutuyorsa "tutar"', () {
      final satirlar = [
        {
          'alis_fiyat': 927.96,
          'miktar': 5.0,
          'iskonto_orani': 17.65,
          'toplam_tutar': 2994.74,
        },
        {'alis_fiyat': 2227.85, 'miktar': 1.0, 'toplam_tutar': 2227.85},
      ];
      expect(faturaNetKaynagiSec(satirlar, 5222.60), 'tutar');
      expect(faturaToplamUyarisi(satirlar, 5222.60), isNull);
    });

    test('faturaNetKaynagiSec: tutar yanlış, oranlar tutuyorsa "oran"', () {
      final satirlar = [
        {
          'alis_fiyat': 100.0,
          'miktar': 2.0,
          'iskonto_orani': 10.0,
          'toplam_tutar': 170.0,
        },
        {'alis_fiyat': 50.0, 'miktar': 1.0, 'toplam_tutar': 50.0},
      ];
      expect(faturaNetKaynagiSec(satirlar, 230), 'oran');
      expect(faturaToplamUyarisi(satirlar, 230), isNull); // oranla tutuyor
    });

    test('ikisi de tutmuyorsa null + uyarı', () {
      final satirlar = [
        {
          'alis_fiyat': 100.0,
          'miktar': 2.0,
          'iskonto_orani': 10.0,
          'toplam_tutar': 170.0,
        },
      ];
      expect(faturaNetKaynagiSec(satirlar, 500), isNull);
      expect(faturaToplamUyarisi(satirlar, 500), isNotNull);
    });

    test('satır haritasındaki net_kaynagi faturaFiyatiSatirdan\'a geçer', () {
      final f = faturaFiyatiSatirdan({
        'urun_adi': 'CC PET 1L 1x12',
        'birim_adi': 'KASA',
        'alis_fiyat': 927.96,
        'iskonto_orani': 17.65,
        'miktar': 5.0,
        'toplam_tutar': 2994.74,
        'kdv_orani': 10.0,
        'koli_ici_adet': 12.0,
        'net_kaynagi': 'tutar',
      });
      expect(f.adetFiyati, 49.91);
      expect(f.uyari, isNull);
    });
  });

  // Canlı 2026-11-27, 3. okuma: AI Fanta 2L satır tutarını 386,41 yerine
  // 385,81 okudu (adet 64,30); tutarlar toplamı 5.221,99, ara toplam 5.222,60.
  group('Tek satır düzeltmesi (faturaSatirKaynaklari)', () {
    Map<String, dynamic> st(double fiyat, double isk, double m, double tutar) =>
        {
          'alis_fiyat': fiyat,
          'iskonto_orani': isk,
          'miktar': m,
          'toplam_tutar': tutar,
        };
    final okuma = [
      st(927.96, 35.46, 5, 2994.74),
      st(927.96, 32.52, 1, 626.19),
      st(447.60, 13.67, 1, 385.81), // yanlış okunan tutar
      st(457.80, 24.89, 1, 343.85),
      st(493.68, 17.13, 1, 409.11),
      st(548.52, 15.72, 1, 462.29),
    ];

    test('yanlış okunan TEK satır bulunur, o satır orandan alınır', () {
      final k = faturaSatirKaynaklari(okuma, 5222.60);
      expect(k, ['tutar', 'tutar', 'oran', 'tutar', 'tutar', 'tutar']);
      expect(
        faturaToplamUyarisi(okuma, 5222.60),
        isNull,
      ); // düzeltilince tutuyor
    });

    test('düzeltilen satırın adet fiyatı doğru: Fanta 2L → 64,40', () {
      final k = faturaSatirKaynaklari(okuma, 5222.60)!;
      final f = faturaFiyatiSatirdan({
        ...okuma[2],
        'urun_adi': 'FANTA PORTAKAL PET2L 1X6DYS',
        'birim_adi': 'KASA',
        'koli_ici_adet': 6.0,
        'kdv_orani': 10.0,
        'net_kaynagi': k[2],
      });
      expect(f.adetFiyati, 64.40);
      expect(f.adetFiyatiKdvDahil, 70.84);
    });

    test('hepsi tutuyorsa tek tip liste', () {
      final dogru = [...okuma]..[2] = st(447.60, 13.67, 1, 386.41);
      expect(faturaSatirKaynaklari(dogru, 5222.60), everyElement('tutar'));
    });

    test('iki satır birden yanlışsa düzeltme UYDURULMAZ (null + uyarı)', () {
      // 5. satırda hem tutar hem oran yanlış okunmuş.
      final iki = [...okuma]..[4] = st(493.68, 19.00, 1, 400.00);
      expect(faturaSatirKaynaklari(iki, 5222.60), isNull);
      expect(faturaToplamUyarisi(iki, 5222.60), isNotNull);
    });
  });

  // Canlı 2026-11-27, 4. okuma: AI 5 kasayı "1" okudu → 2.994,74 ÷ 1 ÷ 12 =
  // 249,56 (doğrusu 49,91); satır tutarları toplamı tuttuğu için belge
  // sağlaması bunu göremiyordu.
  group('Miktar sağlaması (net tutar brütü aşamaz)', () {
    test('miktar yanlış okundu (1), tutar 5 kasaya denk → 5 alınır, satır uyarılır', () {
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12',
        birim: 'Kasa',
        birimFiyat: 927.96,
        iskontoOrani: 35.46,
        miktar: 1,
        toplamTutar: 2994.74,
        kdvOrani: 10,
        koliIciAdet: 12,
        netKaynagi: 'tutar',
      );
      expect(f.adetFiyati, 49.91);
      expect(f.uyari, contains('miktar 1 okundu'));
      expect(f.supheli, isTrue);
    });

    test('miktar da oran da tutmuyorsa tutara güvenilmez, şüpheli', () {
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12',
        birim: 'Kasa',
        birimFiyat: 927.96,
        iskontoOrani: 17.65, // yanlış oran: ima miktar 3,92
        miktar: 1,
        toplamTutar: 2994.74,
        koliIciAdet: 12,
        netKaynagi: 'tutar', // belge toplamı tutarları doğruluyor (canlı)
      );
      expect(f.supheli, isTrue);
      expect(f.uyari, contains('uyuşmuyor'));
      expect(f.adetFiyati, isNull); // yanlış fiyat yazmaktansa boş
      expect(f.adetFiyatiKdvDahil, isNull);
      expect(f.ad, 'CC PET 1L 1x12');
    });

    test(
      'fiyat ADET başınaysa miktar düzeltilmez (tutar = fiyat × koli içi)',
      () {
        final f = faturaFiyatiCoz(
          ad: 'Kola 1L',
          birim: 'Kasa',
          birimFiyat: 77.33,
          miktar: 1,
          toplamTutar: 927.96,
          koliIciAdet: 12,
        );
        expect(f.adetFiyati, 77.33);
        expect(f.supheli, isFalse);
      },
    );

    test('tutarlı satır şüpheli sayılmaz', () {
      final f = faturaFiyatiCoz(
        ad: 'Su (12)',
        birim: 'Koli',
        birimFiyat: 120,
        iskontoOrani: 10,
        miktar: 2,
        toplamTutar: 216,
      );
      expect(f.supheli, isFalse);
      expect(f.adetFiyati, 9.0);
    });
  });

  // Canlı 2026-11-27, 19:12 derlemesi: AI iskonto ORANI vermedi, Fanta 2L
  // satır tutarını 386,41 yerine 385,41 okudu (1 adet 64,24, doğrusu 64,40).
  // Faturada basılı iskonto TUTARI (−61,19) bağımsız ikinci kaynak.
  group('Basılı iskonto tutarı', () {
    test('brüt − iskonto tutarı: 447,60 − 61,19 = 386,41 ÷ 6 → 64,40', () {
      final f = faturaFiyatiCoz(
        ad: 'FANTA PORTAKAL PET2L 1X6DYS',
        birim: 'Kasa',
        birimFiyat: 447.60,
        iskontoTutari: 61.19,
        miktar: 1,
        koliIciAdet: 6,
        kdvOrani: 10,
      );
      expect(f.adetFiyati, 64.40);
      expect(f.hesap, contains('61,19'));
    });

    test('zincir iskonto tutarları toplamı (201,83 + 1.443,23), 5 kasa', () {
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12',
        birim: 'Kasa',
        birimFiyat: 927.96,
        iskontoTutari: 1645.06,
        miktar: 5,
        koliIciAdet: 12,
        kdvOrani: 10,
      );
      expect(f.adetFiyati, 49.91);
    });

    test('basılı tutar ile satır tutarı çelişirse satır şüpheli', () {
      final f = faturaFiyatiCoz(
        ad: 'FANTA PORTAKAL PET2L 1X6DYS',
        birim: 'Kasa',
        birimFiyat: 447.60,
        iskontoTutari: 61.19,
        miktar: 1,
        toplamTutar: 385.41,
        koliIciAdet: 6,
      );
      expect(f.supheli, isTrue);
      expect(f.adetFiyati, 64.40); // brüt − iskonto kalır
    });

    test(
      'belge düzeyi: yanlış okunan satır tutarı iskonto tutarıyla düzeltilir',
      () {
        Map<String, dynamic> st(
          double fiyat,
          double it,
          double m,
          double tutar,
        ) => {
          'alis_fiyat': fiyat,
          'iskonto_tutari': it,
          'miktar': m,
          'toplam_tutar': tutar,
        };
        final okuma = [
          st(927.96, 1645.06, 5, 2994.74),
          st(927.96, 301.77, 1, 626.19),
          st(447.60, 61.19, 1, 385.41), // yanlış okunan tutar
          st(457.80, 113.95, 1, 343.85),
          st(493.68, 84.57, 1, 409.11),
          st(548.52, 86.23, 1, 462.29),
        ];
        final k = faturaSatirKaynaklari(okuma, 5222.60);
        expect(k, isNotNull);
        expect(k![2], 'oran');
        expect(faturaToplamUyarisi(okuma, 5222.60), isNull);
      },
    );

    test('AI yanıtı: iskonto_tutari TOPLAM_TUTAR\'ı ezmez', () {
      final m = AiUrunEkleServisi().ocrSatiriniCevir(
        OcrUrunModel.fromJson({
          'urun_adi': 'FANTA',
          'birim_fiyat': 447.60,
          'iskonto_tutari': '61,19',
          'toplam_tutar': 386.41,
          'miktar': 1,
        }),
      );
      expect(m['iskonto_tutari'], 61.19);
      expect(m['toplam_tutar'], 386.41);
      expect(AiVisionServisi.faturaSatirSemasi, contains('iskonto_tutari'));
    });
  });

  group('Miktar: basılı iskonto tutarından', () {
    test('miktar 1 okundu, iskonto oranı yok ama iskonto tutarı var → (2.994,74 + 1.645,06) ÷ 927,96 = 5', () {
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12',
        birim: 'Kasa',
        birimFiyat: 927.96,
        iskontoTutari: 1645.06,
        miktar: 1,
        toplamTutar: 2994.74,
        koliIciAdet: 12,
        kdvOrani: 10,
      );
      expect(f.adetFiyati, 49.91);
      expect(f.uyari, contains('5 alındı'));
    });

    test('canlıdaki durum: miktar 1, iskonto bilgisi yok → fiyat YAZILMAZ (77,33 değil)', () {
      final f = faturaFiyatiCoz(
        ad: 'CC PET 1L 1x12 (12)',
        birim: 'Kasa',
        birimFiyat: 927.96,
        miktar: 1,
        toplamTutar: 2994.74,
        koliIciAdet: 12,
        kdvOrani: 10,
        netKaynagi: 'tutar', // belge toplamı tutarları doğruluyor (canlı)
      );
      expect(f.adetFiyati, isNull);
      expect(f.supheli, isTrue);
      expect(f.uyari, contains('elle girin'));
      expect(f.ad, 'CC PET 1L 1x12'); // "(12)" atıldı
      expect(f.kdvOrani, 10);
    });
  });

  group('Tutar doğrulanamıyorsa', () {
    test('belge doğrulamıyor: fiyat oran/iskontodan, satır şüpheli', () {
      final f = faturaFiyatiCoz(
        ad: 'Su (12)',
        birim: 'Koli',
        birimFiyat: 120,
        iskontoOrani: 10,
        miktar: 1,
        toplamTutar: 300,
      );
      expect(f.adetFiyati, 9.0);
      expect(f.supheli, isTrue);
    });

    test('KDV dahil yazılmış tutar şüpheli DEĞİL', () {
      final f = faturaFiyatiCoz(
        ad: 'Un',
        birim: 'Adet',
        birimFiyat: 100,
        miktar: 2,
        toplamTutar: 240,
        kdvOrani: 20,
      );
      expect(f.adetFiyati, 100.0);
      expect(f.supheli, isFalse);
    });
  });

  // Canlı 2026-11-27, 19:12 derlemesi sonrası: AI 1. satırın tutarını hiç
  // vermedi + miktarı 1 okudu → 77,33 yazılıyordu (doğrusu 49,91).
  group('Eksik satır tutarı ara toplamdan', () {
    List<Map<String, dynamic>> okuma(double m) => [
      {
        'urun_adi': 'CC PET 1L 1x12',
        'birim_adi': 'KASA',
        'alis_fiyat': 927.96,
        'miktar': m,
        'koli_ici_adet': 12.0,
        'kdv_orani': 10.0,
      },
      {'alis_fiyat': 927.96, 'miktar': 1.0, 'toplam_tutar': 626.19},
      {'alis_fiyat': 447.60, 'miktar': 1.0, 'toplam_tutar': 386.41},
      {'alis_fiyat': 457.80, 'miktar': 1.0, 'toplam_tutar': 343.85},
      {'alis_fiyat': 493.68, 'miktar': 1.0, 'toplam_tutar': 409.11},
      {'alis_fiyat': 548.52, 'miktar': 1.0, 'toplam_tutar': 462.29},
    ];

    test('tek eksik tutar ara toplamdan tamamlanır, miktar doğruysa 49,91', () {
      final s = okuma(5);
      faturaEksikTutariTamamla(s, 5222.60);
      expect(s.first['toplam_tutar'], 2994.75);
      expect(s.first['toplam_tutar_tahmini'], isTrue);
      final k = faturaSatirKaynaklari(s, 5222.60)!;
      final f = faturaFiyatiSatirdan({...s.first, 'net_kaynagi': k.first});
      expect(f.adetFiyati, 49.91);
    });

    test(
      'miktar da yanlışsa (1) fiyat YAZILMAZ, satır şüpheli — 77,33 değil',
      () {
        final s = okuma(1);
        faturaEksikTutariTamamla(s, 5222.60);
        final k = faturaSatirKaynaklari(s, 5222.60)!;
        final f = faturaFiyatiSatirdan({...s.first, 'net_kaynagi': k.first});
        expect(f.adetFiyati, isNull);
        expect(f.supheli, isTrue);
      },
    );

    test('iki satır eksikse tahmin edilmez', () {
      final s = okuma(5)..[1].remove('toplam_tutar');
      faturaEksikTutariTamamla(s, 5222.60);
      expect(s.first.containsKey('toplam_tutar'), isFalse);
    });
  });
}
