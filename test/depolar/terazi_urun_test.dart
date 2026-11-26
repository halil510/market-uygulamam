// Terazi (etiketli tartım barkodu) — ürün kodu arama + birime göre miktar.
//
// Regresyon (terazi denetimi, 2026-11-26):
//  • Alım ekranı terazi ürün kodunu sıfırsız ("123") da deniyordu; satış ve
//    iade denemiyordu → ürün kartına "123" yazılmışsa kasada "Ürün Bulunamadı".
//    Artık üçü de UrunDeposu.teraziUrunuGetir kullanır.
//  • Birimi ADET olan ürüne terazi barkodu okutulunca "0,450 adet" sessizce
//    sepete giriyordu; GRAM birimli üründe miktar kg sayılıyordu.
//  • Aynı ürün iki kez tartılınca 0.35 + 0.425 = 0.7749999… kalıyordu.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/terazi_yardimci.dart';
import 'package:market_plus/depolar/urun_deposu.dart';
import 'package:market_plus/servisler/barkod_servisi.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../helper/test_initializer.dart';

/// 12 haneye EAN-13 kontrol hanesini ekler.
String ean13(String on12) {
  var t = 0;
  for (var i = 0; i < 12; i++) {
    t += int.parse(on12[i]) * (i.isEven ? 1 : 3);
  }
  return '$on12${(10 - t % 10) % 10}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('teraziUrunKodAdaylari', () {
    test('sıfırlı kod önce, sonra sıfırsız hali', () {
      expect(teraziUrunKodAdaylari('00123'), ['00123', '123']);
    });
    test('sıfır yoksa tek aday; tamamı sıfırsa boş kod üretilmez', () {
      expect(teraziUrunKodAdaylari('12345'), ['12345']);
      expect(teraziUrunKodAdaylari('00000'), ['00000']);
      expect(teraziUrunKodAdaylari(''), isEmpty);
    });
  });

  group('teraziMiktari — birime göre', () {
    test('KG birimli: gram → kg', () {
      expect(teraziMiktari('KG', 450), 0.45);
      expect(teraziMiktari('Kilogram', 1250), 1.25);
      expect(teraziMiktari('KİLOGRAM', 1000), 1.0);
      expect(teraziMiktari('kg', 99999), 99.999);
    });
    test('GRAM birimli: gram olduğu gibi', () {
      expect(teraziMiktari('GR', 450), 450.0);
      expect(teraziMiktari('Gram', 75), 75.0);
    });
    test('adet / litre / metre birimli: null (sormadan eklenmez)', () {
      expect(teraziMiktari('Adet', 450), isNull);
      expect(teraziMiktari('LT', 450), isNull);
      expect(teraziMiktari('Paket', 450), isNull);
      expect(teraziMiktari('', 450), isNull);
    });
  });

  test('miktarYuvarla: iki tartım toplamında kayan nokta artığı kalmaz', () {
    expect(0.35 + 0.425 == 0.775, isFalse); // sorun gerçekten var
    expect(miktarYuvarla(0.35 + 0.425), 0.775);
    expect(miktarYuvarla(0.1 + 0.2), 0.3);
    expect(miktarYuvarla(3), 3.0);
  });

  test('tartım barkodu çözümü + birim: 21 00123 00450 → KG üründe 0,450', () {
    final b = ean13('210012300450');
    final t = BarkodServisi.tartimBarkodCoz(b)!;
    expect(t.urunKodu, '00123');
    expect(t.miktarGram, 450);
    expect(teraziMiktari('KG', t.miktarGram), 0.45);
  });

  group('UrunDeposu.teraziUrunuGetir', () {
    late Database db;

    setUp(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (_) async => null,
          );
      SharedPreferences.setMockInitialValues({});
      db = await TestVeritabani.olustur();
      Veritabani.testVeritabani = db;
    });
    tearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      Veritabani.testVeritabani = null;
      await db.close();
    });

    Future<int> urun(
      String ad, {
      String? barkod,
      String? barkodlar,
      int aktif = 1,
    }) => db.insert('urunler', {
      'urun_adi': ad,
      'barkod': barkod,
      'barkodlar': barkodlar,
      'satis_fiyati': 100.0,
      'stok': 1.0,
      'birim_adi': 'KG',
      'kdv_oran': '1',
      'aktif': aktif,
      'is_deleted': 0,
    });

    test('ürün kartında sıfırlı "00123" kayıtlı → bulunur', () async {
      await urun('Beyaz Peynir', barkod: '00123');
      expect(
        (await UrunDeposu().teraziUrunuGetir('00123'))?.urunAdi,
        'Beyaz Peynir',
      );
    });

    test('ürün kartında sıfırsız "123" kayıtlı → terazinin "00123"ü ile de bulunur', () async {
      await urun('Kaşar', barkod: '123');
      expect((await UrunDeposu().teraziUrunuGetir('00123'))?.urunAdi, 'Kaşar');
    });

    test('ek barkodlar sütunundaki terazi kodu da bulunur', () async {
      await urun('Zeytin', barkod: '8690000000001', barkodlar: '00456');
      expect((await UrunDeposu().teraziUrunuGetir('00456'))?.urunAdi, 'Zeytin');
    });

    test('sıfırlı tam eşleşme her zaman önce gelir', () async {
      await urun('Sıfırsız', barkod: '123');
      await urun('Sıfırlı', barkod: '00123');
      expect(
        (await UrunDeposu().teraziUrunuGetir('00123'))?.urunAdi,
        'Sıfırlı',
      );
    });

    test('pasif ürün ve kayıtsız kod bulunmaz', () async {
      await urun('Pasif Sucuk', barkod: '00789', aktif: 0);
      expect(await UrunDeposu().teraziUrunuGetir('00789'), isNull);
      expect(await UrunDeposu().teraziUrunuGetir('00999'), isNull);
    });
  });
}
