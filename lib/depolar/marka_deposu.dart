// lib/depolar/marka_deposu.dart
//
// MASTER ERP DEEP AUDIT — Madde 2 (Mimari) sertleştirmesi:
// marka_ekrani.dart için hiç repository sınıfı yoktu, ekranın kendisi
// doğrudan Veritabani().db üzerinden SQL çalıştırıyordu. Bu dosya o
// erişimi kapsar — davranış BİREBİR korunmuştur, sadece sorumluluk UI
// katmanından buraya taşınmıştır.
import 'package:sqflite/sqflite.dart';
import '../cekirdek/utils/metin_arama.dart';
import '../servisler/bulut/bulut_manager.dart';
import '../veri/database/veritabani.dart';

class MarkaDeposu {
  final Veritabani _db = Veritabani();
  Future<Database> get _d async => _db.db;

  /// 'markalar' tablosundan (ürün sayısıyla birlikte) listeler; tablo
  /// henüz yoksa/hata olursa 'urunler.marka' sütunundan distinct alarak
  /// geriye dönük uyumlu bir liste üretir.
  /// İki marka yazımının (büyük/küçük harf, Türkçe harfler, boşluk) aynı olup
  /// olmadığını belirleyen anahtar.
  static String markaAnahtari(String ad) => aramaNormalize(ad.trim());

  Future<List<Map<String, dynamic>>> listele() async {
    final db = await _d;
    try {
      // Ürün sayısı Dart'ta, Türkçe-duyarlı eşleşmeyle sayılır: SQL '=' / LOWER()
      // yalnız ASCII katlar → ürünlerde 'ülker', marka tablosunda 'ÜLKER' ise
      // 0 ürün görünüyor ve silme uyarısı çıkmıyordu (telefon, 2026-12-01).
      final markalar = await db.query('markalar',
          columns: ['id', 'ad', 'aktif'], where: 'aktif = 1', orderBy: 'ad ASC');
      final sayilar = await db.rawQuery(
        "SELECT marka, COUNT(*) AS n FROM urunler "
        "WHERE marka IS NOT NULL AND marka != '' AND is_deleted = 0 GROUP BY marka",
      );
      final toplam = <String, int>{};
      for (final r in sayilar) {
        final k = markaAnahtari(r['marka'] as String);
        toplam[k] = (toplam[k] ?? 0) + ((r['n'] as num?)?.toInt() ?? 0);
      }
      return [
        for (final m in markalar)
          {...m, 'urun_sayisi': toplam[markaAnahtari(m['ad'] as String? ?? '')] ?? 0},
      ];
    } catch (_) {
      return await db.rawQuery(
        "SELECT marka as ad, COUNT(*) as urun_sayisi FROM urunler "
        "WHERE marka IS NOT NULL AND marka != '' AND is_deleted = 0 "
        "GROUP BY marka ORDER BY marka ASC",
      );
    }
  }

  Future<Map<String, dynamic>> ekle(String ad) async {
    final db = await _d;
    final now = DateTime.now().toIso8601String();
    final id = await db.insert('markalar', {'ad': ad, 'aktif': 1, 'last_updated': now});
    final satir = await db.query('markalar', where: 'id = ?', whereArgs: [id], limit: 1);
    final row = Map<String, dynamic>.from(satir.first);
    BulutManager().upsert('markalar', row);
    return row;
  }

  /// Marka adını değiştirir ve bu markayı kullanan tüm ürünlerin
  /// 'urunler.marka' sütununu da (eski ada göre) yeni adla günceller.
  Future<void> duzenle({
    required int id,
    required String eskiAd,
    required String yeniAd,
  }) async {
    final db = await _d;
    final now = DateTime.now().toIso8601String();
    await db.update('markalar', {'ad': yeniAd, 'last_updated': now},
        where: 'id = ?', whereArgs: [id]);
    // Etkilenen ürünler: marka adı + last_updated (aksi halde diğer cihazlar
    // ürünlerde ESKİ marka adını görmeye devam ederdi) ve buluta bildirilir.
    // Eşleşme Türkçe-duyarlı (bkz. listele): 'ülker' yazımlı ürünler de
    // 'ÜLKER' markasıyla birlikte yeniden adlandırılır.
    final adaylar = await db.query('urunler',
        columns: ['id', 'marka'], where: "marka IS NOT NULL AND marka != '' AND is_deleted = 0");
    final eskiAnahtar = markaAnahtari(eskiAd);
    final etkilenenler = [
      for (final u in adaylar)
        if (markaAnahtari(u['marka'] as String) == eskiAnahtar) u,
    ];
    if (etkilenenler.isNotEmpty) {
      await db.transaction((txn) async {
        for (final e in etkilenenler) {
          await txn.update('urunler', {'marka': yeniAd, 'last_updated': now},
              where: 'id = ?', whereArgs: [e['id']]);
        }
      });
    }
    await BulutManager().satiriBildir(db, 'markalar', id);
    for (final e in etkilenenler) {
      await BulutManager().satiriBildir(db, 'urunler', e['id']);
    }
  }

  /// Soft-delete — 'aktif' bayrağı 0 yapılır (hard-delete, silmenin
  /// buluta bildirilememesine yol açardı, bkz. çağıran ekrandaki not).
  Future<void> sil(int id) async {
    final db = await _d;
    final now = DateTime.now().toIso8601String();
    await db.update('markalar', {'aktif': 0, 'last_updated': now},
        where: 'id = ?', whereArgs: [id]);
    await BulutManager().satiriBildir(db, 'markalar', id);
  }
}
