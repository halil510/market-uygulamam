// UrunDeposu.barkodlaGetir — eşdeğer barkodlar (UPC-A ↔ EAN-13, GTIN-14).
//
// Regresyon: iOS kamerası UPC-A'yı başına 0 ekleyip 13 hane, Android 12 hane
// döndürür. Eşdeğerleri yalnız Hızlı Satış deniyordu; Alım, Bayi sipariş,
// Etiket, QR menü, Stok sayım, İade… aynı ürünü "bulunamadı" diyebiliyordu.
// Artık depo kendisi dener; tam eşleşme HER ZAMAN önce gelir.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/barkod_esdeger.dart';
import 'package:market_plus/depolar/urun_deposu.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../helper/test_initializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
  });
  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Veritabani.testVeritabani = null;
    await db.close();
  });

  Future<int> urun(String ad, {String? barkod, String? barkodlar, int aktif = 1}) => db.insert('urunler', {
        'urun_adi': ad,
        'barkod': barkod,
        'barkodlar': barkodlar,
        'satis_fiyati': 10.0,
        'stok': 1.0,
        'birim_adi': 'Adet',
        'kdv_oran': '20',
        'aktif': aktif,
        'is_deleted': 0,
      });

  test('12 haneli kayıtlı UPC-A, iOS\'un 13 haneli okumasıyla bulunur', () async {
    await urun('Kola', barkod: '036000291452');
    final u = await UrunDeposu().barkodlaGetir('0036000291452');
    expect(u?.urunAdi, 'Kola');
  });

  test('13 haneli kayıtlı (0 ile), Android\'in 12 haneli okumasıyla bulunur', () async {
    await urun('Kola', barkod: '0036000291452');
    final u = await UrunDeposu().barkodlaGetir('036000291452');
    expect(u?.urunAdi, 'Kola');
  });

  test('eşdeğer, ek barkodlar (barkodlar sütunu) içinde de aranır', () async {
    await urun('Kola', barkod: '1111111111116', barkodlar: '036000291452,2222');
    final u = await UrunDeposu().barkodlaGetir('0036000291452');
    expect(u?.urunAdi, 'Kola');
  });

  test('0 ile başlayan GTIN-14 (koli), EAN-13 karşılığıyla bulunur', () async {
    await urun('Su', barkod: '8690504000013');
    final u = await UrunDeposu().barkodlaGetir('08690504000013');
    expect(u?.urunAdi, 'Su');
  });

  test('TAM eşleşme her zaman önce: iki ayrı ürün varsa okunan değerin kendisi seçilir', () async {
    await urun('UPC kayıtlı', barkod: '036000291452');
    await urun('EAN kayıtlı', barkod: '0036000291452');
    expect((await UrunDeposu().barkodlaGetir('0036000291452'))?.urunAdi, 'EAN kayıtlı');
    expect((await UrunDeposu().barkodlaGetir('036000291452'))?.urunAdi, 'UPC kayıtlı');
  });

  test('tam eşleşme ek barkodlarda ise, ana barkoddaki eşdeğerden önce gelir', () async {
    await urun('Eşdeğer ana barkodda', barkod: '036000291452');
    await urun('Tam ek barkodda', barkod: '9999999999994', barkodlar: '0036000291452');
    expect((await UrunDeposu().barkodlaGetir('0036000291452'))?.urunAdi, 'Tam ek barkodda');
  });

  test('pasif ürün eşdeğerle de bulunmaz; kısa kodlara (PLU) eşdeğer üretilmez', () async {
    await urun('Pasif', barkod: '036000291452', aktif: 0);
    expect(await UrunDeposu().barkodlaGetir('0036000291452'), isNull);
    expect(barkodAramaKodlari('12345'), ['12345']);
    expect(barkodAramaKodlari('ABC123'), ['ABC123']);
    expect(barkodAramaKodlari('1036000291452'), ['1036000291452']); // 0 ile başlamıyor
  });

  test('barkodAramaKodlari: okuyucu sonekleri temizlenir, sıra korunur, tekrar yok', () {
    expect(barkodAramaKodlari('036000291452\r\n'), ['036000291452', '0036000291452']);
    expect(barkodAramaKodlari('0036000291452'), ['0036000291452', '036000291452']);
    expect(barkodAramaKodlari('08690504000013'), ['08690504000013', '8690504000013']);
    expect(barkodAramaKodlari('  '), isEmpty);
  });
}
