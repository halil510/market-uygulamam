// Regresyon: buluttan çekilirken satış yerelde çözülemeyince kasa hareketinin
// referans_id'si BOŞ eklenmişti (Veri Sağlığı "Satış-Kasa" uyarısı,
// MKP2026220000006). KasaDeposu.satisReferansOnar bu satırı fiş numarasından
// satışına yeniden bağlar; sync kuyruğuna AYNI transaction'da yazar.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/depolar/kasa_deposu.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import '../helper/test_initializer.dart';

Future<int> _satis(Database db, String fisNo,
        {String odeme = 'Nakit', double odenen = 20}) =>
    db.insert('satislar', {
      'fis_no': fisNo,
      'genel_toplam': odenen,
      'odenen_tutar': odenen,
      'odeme_yontemi': odeme,
      'is_deleted': 0,
    });

Future<int> _kasa(Database db,
        {int? referansId, String tur = 'satis', required String aciklama}) =>
    db.insert('kasa_hareketleri', {
      'global_id': 'g-${DateTime.now().microsecondsSinceEpoch}-$aciklama',
      'sube_id': 1,
      'hareket_tipi': 'Satış',
      'tutar': 20,
      'referans_id': referansId,
      'referans_turu': tur,
      'aciklama': aciklama,
      'tarih': DateTime.now().toIso8601String(),
      'last_updated': '2026-12-01T08:00:00.000',
    });

Future<int?> _referans(Database db, int kasaId) async =>
    (await db.query('kasa_hareketleri', where: 'id = ?', whereArgs: [kasaId]))
        .first['referans_id'] as int?;

void main() {
  late Database db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
    if ((await db.query('subeler', where: 'id = 1')).isEmpty) {
      await db.insert('subeler', {'id': 1, 'sube_kodu': 'MRK', 'sube_adi': 'Merkez'});
    }
  });
  tearDown(() async {
    Veritabani.testVeritabani = null;
    await db.close();
  });

  test('referansı boş kasa hareketi fiş numarasından satışına bağlanır', () async {
    final satisId = await _satis(db, 'MKP2026220000006');
    final kasaId = await _kasa(db, aciklama: 'Satış: MKP2026220000006');

    expect(await KasaDeposu().satisReferansOnar(), 1);
    expect(await _referans(db, kasaId), satisId);
  });

  test('onarım sync kuyruğuna yazar ve last_updated ilerler', () async {
    await _satis(db, 'F-1');
    final kasaId = await _kasa(db, aciklama: 'Satış: F-1');
    await KasaDeposu().satisReferansOnar();

    final satir =
        (await db.query('kasa_hareketleri', where: 'id = ?', whereArgs: [kasaId])).first;
    expect(satir['last_updated'].toString().compareTo('2026-12-01T08:00:00.000') > 0, isTrue);
    final kuyruk = await db.query('sync_queue', where: "tablo_adi = 'kasa_hareketleri'");
    expect(kuyruk, isNotEmpty);
  });

  test('zaten bağlı kasa hareketi olan satışa dokunmaz (idempotent)', () async {
    final satisId = await _satis(db, 'F-2');
    await _kasa(db, referansId: satisId, aciklama: 'Satış: F-2');
    final yetim = await _kasa(db, aciklama: 'Satış: F-2 (ikinci)');

    expect(await KasaDeposu().satisReferansOnar(), 0);
    expect(await _referans(db, yetim), isNull);
    expect(await KasaDeposu().satisReferansOnar(), 0);
  });

  test('fiş numarası eşleşmeyen ya da Cari satışa bağlanmaz', () async {
    await _satis(db, 'F-3');
    final baska = await _kasa(db, aciklama: 'Satış: BASKA-9');
    final cariSatis = await _satis(db, 'F-4', odeme: 'Cari', odenen: 0);
    final cariKasa = await _kasa(db, aciklama: 'Satış: F-4');

    expect(await KasaDeposu().satisReferansOnar(), 0);
    expect(await _referans(db, baska), isNull);
    expect(await _referans(db, cariKasa), isNull);
    expect(cariSatis, isPositive);
  });
}
