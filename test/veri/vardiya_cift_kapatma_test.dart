// GERÇEK VardiyaDeposu.kapat(): ikinci kapatma, ilk kapanışın sayım/fark
// değerlerini ezmemeli (market denetimi 2026-11-28).
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/depolar/vardiya_deposu.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import '../helper/test_initializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  setUp(() async {
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
  });
  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Veritabani.testVeritabani = null;
    await db.close();
  });

  test('ikinci kapat() hata verir ve ilk sayım/fark ezilmez', () async {
    final kid = await db.insert('kullanicilar', {
      'kullanici_adi': 'ayse', 'sifre_hash': 'x', 'ad_soyad': 'Ayşe',
      'rol': 'kasiyer', 'aktif': 1,
    });
    final vid = await db.insert('vardiyalar', {
      'kullanici_id': kid,
      'acilis_tarihi': DateTime(2026, 11, 28, 9).toIso8601String(),
      'acilis_kasasi': 0, 'baslangic_bakiye': 0, 'durum': 'acik',
    });

    final depo = VardiyaDeposu();
    await depo.kapat(vardiyaId: vid, sayim: 100, fark: 0);

    await expectLater(
        depo.kapat(vardiyaId: vid, sayim: 5, fark: -95), throwsException);

    final s = (await db.query('vardiyalar', where: 'id = ?', whereArgs: [vid]))
        .first;
    expect(s['nakit_sayim'], 100);
    expect(s['fark'], 0);
    expect(s['durum'], 'kapali');
  });
}
