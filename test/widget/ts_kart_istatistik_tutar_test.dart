// TsKart.istatistik: dar kartta büyük tutar ortadan bölünüp alt satıra düşmez.
//
// Regresyon (telefon, 2026-12-01): Finans Merkezi'nde "Banka Bakiyesi
// ₺11.000,00" iki satıra ("₺11.000,0" / "0") bölünüyordu.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/tasarim_sistemi/tasarim_sistemi.dart';

void main() {
  testWidgets('dar istatistik kartında tutar tek satırda kalır', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 150,
            child: const TsKart.istatistik(baslik: 'Banka Bakiyesi', deger: '₺11.000,00'),
          ),
        ),
      ),
    ));
    final yazi = t.widget<Text>(find.text('₺11.000,00'));
    expect(yazi.maxLines, 1);
    final boyut = t.getSize(find.text('₺11.000,00'));
    // Tek satır: yükseklik tek satır yüksekliğini (fontSize*~1.5) aşmaz.
    expect(boyut.height, lessThan(40));
    expect(t.takeException(), isNull);
  });
}
