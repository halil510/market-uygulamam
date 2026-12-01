// onayTutarMetni: fiyat değişimi onay kartında tutar YÜZDE olarak gösterilir.
//
// Regresyon (telefon turu, 2026-12-01): ₺50 → ₺49.000,99 fiyat değişimi kartı
// "₺97.903,94" yazıyordu (değer aslında %97.904).
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/ekranlar/onay/onay_merkezi_ekrani.dart';

void main() {
  test('fiyat değişimi yüzde olarak gösterilir', () {
    expect(onayTutarMetni('fiyat_degisimi', 97903.94), '%97.904');
    expect(onayTutarMetni('fiyat_degisimi', 66.67), '%67');
  });

  test('yüksek gider para olarak gösterilir', () {
    expect(onayTutarMetni('yuksek_gider', 2200), '₺2.200,00');
  });
}
