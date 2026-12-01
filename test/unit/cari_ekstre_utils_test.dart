// satisSonrasiBakiyeler: cari ekstresinde satıştan sonraki bakiye, tahsilat ve
// iade gibi diğer hareketleri de katarak hesaplanır.
//
// Regresyon (telefon, 2026-12-01): bayi ekstresi yalnız satış toplamlarını
// çıkarıyordu → bakiye 580 iken satır 500, eski satırlar -100 yerine -180 gösteriyordu.
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/cari_ekstre_utils.dart';
import 'package:market_plus/modeller/cari_hareket_model.dart';

CariHareketModel h(int id, String tip, double borc, double alacak, {int? fisId}) => CariHareketModel(
      id: id,
      cariId: 1,
      tarih: DateTime(2026, 1, id),
      fisTipi: tip,
      fisId: fisId,
      borc: borc,
      alacak: alacak,
    );

void main() {
  test('arada tahsilat varsa satış bakiyeleri tahsilatı da yansıtır', () {
    // 150 satış, 600 satış, 250 tahsilat, 80 satış → son bakiye 580.
    final sonuc = satisSonrasiBakiyeler([
      h(1, 'Satış', 150, 0, fisId: 10),
      h(2, 'Satış', 600, 0, fisId: 11),
      h(3, 'Tahsilat', 0, 250),
      h(4, 'Satış', 80, 0, fisId: 12),
    ]);
    expect(sonuc[10], 150);
    expect(sonuc[11], 750);
    expect(sonuc[12], 580, reason: 'son satıştan sonraki bakiye cari bakiyesine eşit olmalı');
  });

  test('satış olmayan hareket (tahsilat) haritaya girmez, fisId boşsa atlanır', () {
    final sonuc = satisSonrasiBakiyeler([
      h(1, 'Tahsilat', 0, 100),
      h(2, 'Satış', 50, 0),
    ]);
    expect(sonuc, isEmpty);
  });

  test('küsuratlı tutarlar kuruşa yuvarlanır', () {
    final sonuc = satisSonrasiBakiyeler([
      h(1, 'Satış', 0.1, 0, fisId: 1),
      h(2, 'Satış', 0.2, 0, fisId: 2),
    ]);
    expect(sonuc[2], 0.3);
  });

  test("bayi hareket tipleri ('Toptan Satış', '(Sipariş)') eşleşir, iade karışmaz", () {
    // Gerçek bayi verisi (2026-12-01): 150, 600, tahsilat 250, 80 → 580.
    final sonuc = satisSonrasiBakiyeler([
      h(1, 'Toptan Satış (Sipariş)', 150, 0, fisId: 432),
      h(2, 'Toptan Satış', 600, 0, fisId: 433),
      h(3, 'Tahsilat', 0, 250),
      h(4, 'Satış İadesi', 0, 30, fisId: 432), // iade id'si satış 432 ile çakışsa da atlanır
      h(5, 'Toptan Satış (Sipariş)', 80, 0, fisId: 464),
    ]);
    expect(sonuc[432], 150, reason: 'iade hareketi satış bakiyesini ezmemeli');
    expect(sonuc[433], 750);
    expect(sonuc[464], 550);
  });
}
