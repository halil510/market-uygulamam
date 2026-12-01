// Regresyon: bekleyen sipariş onayında stok hareketinin referans_id'si SATIŞ
// id'sidir (bekleyen_siparis_deposu.dart). Harita bunu 'bekleyen_siparisler'e
// bağlıyordu → buluta referans_id BOŞ gidiyordu (Veri Sağlığı "Satış-Stok"
// kritik uyarısının nedeni).
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/kolon_haritalama.dart';

void main() {
  test("stok_hareket 'toptan_siparis' referans_id satislar tablosuna eşlenir", () {
    expect(
        KolonHaritalama.satirFkHaritasi(
            'stok_hareket', {'referans_turu': 'toptan_siparis'})!['referans_id'],
        'satislar');
  });

  test("'toptan_satis' da satislar'a eşlenmeye devam eder", () {
    expect(
        KolonHaritalama.satirFkHaritasi(
            'stok_hareket', {'referans_turu': 'toptan_satis'})!['referans_id'],
        'satislar');
  });
}
