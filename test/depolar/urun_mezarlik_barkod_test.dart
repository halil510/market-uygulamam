// test/depolar/urun_mezarlik_barkod_test.dart
//
// Mentos Stick Naneli hatası (2026-11-29): bulutta ürün barkodlu, masaüstünde
// ad geliyor ama kod + barkod boş. Kök neden: yerelde SİLİNMİŞ (is_deleted=1)
// eski bir kayıt aynı kod/barkodu tutuyordu (bulutta boşaltılmıştı ama yerel
// mezarlığa yansımamıştı); senkron çakışma koruması canlı gelen ürünün
// kod/barkodunu "çakışma" sayıp siliyordu.
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helper/test_initializer.dart';

const _barkod = '87108019';
final _zaman = DateTime(2026, 11, 28, 23, 27).toIso8601String();

Future<void> _yerel(Database db, String gid,
        {String? barkod, int silinmis = 0, String ad = 'Mentos Stick'}) =>
    db.insert('urunler', {
      'global_id': gid, 'urun_adi': ad, 'barkod': barkod, 'kod': barkod,
      'is_deleted': silinmis, 'aktif': silinmis == 1 ? 0 : 1, 'last_updated': _zaman,
    });

Map<String, dynamic> _gelen(String gid,
        {String? barkod = _barkod, int silinmis = 0, String ad = 'Mentos Stick Naneli'}) =>
    {
      'global_id': gid, 'urun_adi': ad, 'barkod': barkod, 'kod': barkod,
      'is_deleted': silinmis, 'aktif': silinmis == 1 ? 0 : 1, 'last_updated': _zaman,
    };

Future<Map<String, Object?>> _satir(Database db, String gid) async =>
    (await db.query('urunler', where: 'global_id = ?', whereArgs: [gid])).first;

void main() {
  late Database db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
  });
  tearDown(() async {
    Veritabani.testVeritabani = null;
    await db.close();
  });

  test('yerel mezarlık aynı kod/barkodu tutuyorsa canlı gelen ürünün kod+barkodu KORUNUR', () async {
    await _yerel(db, 'eski-mezar', barkod: _barkod, silinmis: 1, ad: 'Mentos Stick Nane');

    await Veritabani().supaKayitlariEkle('urunler', [_gelen('yeni-canli')]);

    final yeni = await _satir(db, 'yeni-canli');
    expect(yeni['barkod'], _barkod);
    expect(yeni['kod'], _barkod);
    final mezar = await _satir(db, 'eski-mezar');
    expect(mezar['barkod'], isNull, reason: 'mezarlığın barkodu serbest bırakılır');
    expect(mezar['kod'], isNull);
    expect(mezar['is_deleted'], 1, reason: 'mezarlık canlanmaz');
  });

  test('aynı çekimde eski sahip silinip yeni ürün aynı barkodu alıyorsa yeni ürün korunur', () async {
    // Yerelde A hâlâ CANLI ve barkodu tutuyor; çekimde A'nın mezarlık sürümü
    // (barkod boş) ile B (aynı barkod) birlikte geliyor — B önce yazılırsa
    // eskiden barkodu silinirdi.
    await _yerel(db, 'a-canli', barkod: _barkod);

    await Veritabani().supaKayitlariEkle('urunler', [
      _gelen('b-yeni'),
      _gelen('a-canli', barkod: null, silinmis: 1, ad: 'Mentos Stick'),
    ]);

    expect((await _satir(db, 'b-yeni'))['barkod'], _barkod);
    expect((await _satir(db, 'a-canli'))['is_deleted'], 1);
  });

  test('gerçek CANLI çakışma değişmedi: gelen (birleşemeyen) ürünün çakışan alanı boşaltılır', () async {
    // Kısa barkod + farklı ad → birleştirilemez; yerel canlı ürün korunur.
    await _yerel(db, 'yerel-canli', barkod: '12', ad: 'Elma');

    await Veritabani().supaKayitlariEkle(
        'urunler', [_gelen('gelen', barkod: '12', ad: 'Armut')]);

    expect((await _satir(db, 'yerel-canli'))['barkod'], '12');
    expect((await _satir(db, 'gelen'))['barkod'], isNull);
  });

  test('gelen kayıt SİLİNMİŞSE çakışan alanı eskisi gibi boşaltılır (mezarlık canlıyı ezmez)', () async {
    await _yerel(db, 'yerel-canli', barkod: _barkod);

    await Veritabani().supaKayitlariEkle(
        'urunler', [_gelen('gelen-mezar', silinmis: 1)]);

    expect((await _satir(db, 'yerel-canli'))['barkod'], _barkod);
    expect((await _satir(db, 'gelen-mezar'))['barkod'], isNull);
  });

  test('mezarlık güncellemesi (supaKayitlariGuncelle): canlı ürün yazılırken mezarlık barkodu serbest kalır', () async {
    await _yerel(db, 'eski-mezar', barkod: _barkod, silinmis: 1);
    await _yerel(db, 'canli-barkodsuz', barkod: null);

    await Veritabani().supaKayitlariGuncelle('urunler', [_gelen('canli-barkodsuz')]);

    expect((await _satir(db, 'canli-barkodsuz'))['barkod'], _barkod);
    expect((await _satir(db, 'eski-mezar'))['barkod'], isNull);
  });
}
