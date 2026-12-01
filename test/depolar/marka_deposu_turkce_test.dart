// MarkaDeposu: ürün sayısı ve yeniden adlandırma Türkçe-duyarlı eşleşir.
//
// Regresyon (telefon, 2026-12-01): ürünlerde 'ülker', marka tablosunda 'ÜLKER'
// olunca SQL '=' eşleşmiyor → Markalar ekranı "0 ürün" gösteriyor, silme
// uyarısı ("X üründe kullanılıyor") çıkmıyor, yeniden adlandırma ürünlere
// yansımıyordu.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/depolar/marka_deposu.dart';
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

  Future<int> urun(String ad, String? marka, {int silindi = 0}) => db.insert('urunler', {
        'urun_adi': ad,
        'marka': marka,
        'satis_fiyati': 10.0,
        'stok': 1.0,
        'birim_adi': 'Adet',
        'kdv_oran': '20',
        'aktif': 1,
        'is_deleted': silindi,
      });

  Future<int> marka(String ad) =>
      db.insert('markalar', {'ad': ad, 'aktif': 1, 'last_updated': DateTime.now().toIso8601String()});

  test("'ülker' yazımlı ürünler 'ÜLKER' markasında sayılır", () async {
    await marka('ÜLKER');
    await urun('Gofret', 'ülker');
    await urun('Bisküvi', 'ÜLKER');
    await urun('Silinmiş', 'Ülker', silindi: 1);
    final liste = await MarkaDeposu().listele();
    expect(liste.single['urun_sayisi'], 2, reason: 'büyük/küçük ü farkı ve silinmiş ürün hesaba katılmalı');
  });

  test('farklı marka karışmaz, ürünü olmayan marka 0 gösterir', () async {
    await marka('ÜLKER');
    await marka('ETI');
    await urun('Gofret', 'ülker');
    final liste = await MarkaDeposu().listele();
    final sayi = {for (final m in liste) m['ad']: m['urun_sayisi']};
    expect(sayi, {'ÜLKER': 1, 'ETI': 0});
  });

  test('yeniden adlandırma, farklı yazımlı ürünlere de yansır', () async {
    final id = await marka('ÜLKER');
    final u1 = await urun('Gofret', 'ülker');
    final u2 = await urun('Kola', 'Coca');
    await MarkaDeposu().duzenle(id: id, eskiAd: 'ÜLKER', yeniAd: 'Ülker Gıda');
    final m1 = await db.query('urunler', where: 'id = ?', whereArgs: [u1]);
    final m2 = await db.query('urunler', where: 'id = ?', whereArgs: [u2]);
    expect(m1.single['marka'], 'Ülker Gıda');
    expect(m2.single['marka'], 'Coca', reason: 'başka marka değişmemeli');
  });
}
