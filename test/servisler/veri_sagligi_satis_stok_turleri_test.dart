// test/servisler/veri_sagligi_satis_stok_turleri_test.dart
//
// Regresyon: "Satış-Stok Tutarlılığı" kontrolü yalnız referans_turu='satis'
// arıyordu. Toptan satış ('toptan_satis'), fiş güncellemesi
// ('fis_guncelleme') ve bekleyen sipariş onayı ('toptan_siparis') meşru stok
// düşümü yazar; bunlar telefonda "6 satış kaleminin stok hareketi bulunamadı"
// KRİTİK uyarısı üretiyordu. Sorgu üretim sabitinden gelir (kopya değil).
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/servisler/veri_sagligi_servisi.dart';
import '../helper/test_initializer.dart';

int _fis = 0;

Future<int> _satisKalemli(Database db, {int urunId = 1}) async {
  final satisId = await db.insert('satislar', {
    'fis_no': 'S-${_fis++}',
    'genel_toplam': 10,
    'odenen_tutar': 0,
    'odeme_yontemi': 'Cari',
    'is_deleted': 0,
  });
  await db.insert('satis_kalem', {
    'satis_id': satisId,
    'urun_id': urunId,
    'urun_adi': 'u',
    'miktar': 1,
    'birim_fiyat': 10,
    'toplam_tutar': 10,
  });
  return satisId;
}

Future<void> _hareket(Database db,
    {required int urunId, int? referansId, required String tur}) {
  return db.insert('stok_hareket', {
    'urun_id': urunId,
    'hareket_turu': 'Çıkış',
    'miktar': 1,
    'onceki_stok': 5,
    'sonraki_stok': 4,
    'tarih': DateTime.now().toIso8601String(),
    'referans_id': referansId,
    'referans_turu': tur,
  });
}

Future<int> _eksik(Database db) async =>
    (await db.rawQuery(VeriSagligiServisi.satisStokEksikSorgusu)).length;

void main() {
  late Database db;
  setUp(() async => db = await TestVeritabani.olustur());
  tearDown(() => db.close());

  test('hareketi hiç olmayan satış kalemi YAKALANIR', () async {
    await _satisKalemli(db);
    expect(await _eksik(db), 1);
  });

  for (final tur in ['satis', 'fis_guncelleme', 'toptan_satis', 'toptan_siparis']) {
    test("'$tur' türü stok hareketi olan satış eksik sayılmaz", () async {
      final id = await _satisKalemli(db);
      await _hareket(db, urunId: 1, referansId: id, tur: tur);
      expect(await _eksik(db), 0);
    });
  }

  test("eski buluta referans_id BOŞ gitmiş 'toptan_siparis' hareketi eksik sayılmaz",
      () async {
    await _satisKalemli(db);
    await _hareket(db, urunId: 1, referansId: null, tur: 'toptan_siparis');
    expect(await _eksik(db), 0);
  });

  test('başka ürünün hareketi bu kalemi KURTARMAZ', () async {
    final id = await _satisKalemli(db, urunId: 1);
    await _hareket(db, urunId: 2, referansId: id, tur: 'satis');
    expect(await _eksik(db), 1);
  });

  test("tanınmayan tür ('iade') satışın stok düşümü sayılmaz", () async {
    final id = await _satisKalemli(db);
    await _hareket(db, urunId: 1, referansId: id, tur: 'iade');
    expect(await _eksik(db), 1);
  });
}
