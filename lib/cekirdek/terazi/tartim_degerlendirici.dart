// lib/cekirdek/terazi/tartim_degerlendirici.dart
//
// Canlı terazi okumalarından "bu ağırlık sepete girebilir mi?" kararı.
// Saf Dart — sıfır hata kuralları burada, testle korunur:
//  1. Yalnız SABİT ağırlık kabul edilir. Terazi sabitlik bildirmiyorsa
//     art arda [sabitOkumaSayisi] okuma [toleransKg] içinde aynı olmalı.
//  2. Ağırlık > 0, ≥ [minKg] ve ≤ [kapasiteKg] olmalı; aşırı yük / eksi yok.
//  3. SIFIRA DÖNÜŞ KİLİDİ: kasiyer bir tartımı kabul edince, terazi
//     boşalmadan (ağırlık < minKg) yeni tartım kabul edilmez → aynı ürün
//     çift Enter ile iki kez satılamaz.
import 'terazi_okuma.dart';

class TartimDurumu {
  final double? kg;
  final bool sabit;
  final bool asiriYuk;
  final bool eksi;
  final bool kilitli;

  /// Sepete girebilir mi (tüm kurallar sağlandı).
  final bool kabulEdilebilir;

  /// Kabul edilemiyorsa kısa neden (kasiyere gösterilir).
  final String? neden;

  const TartimDurumu({
    required this.kg,
    required this.sabit,
    this.asiriYuk = false,
    this.eksi = false,
    this.kilitli = false,
    required this.kabulEdilebilir,
    this.neden,
  });

  static const bos = TartimDurumu(
    kg: null,
    sabit: false,
    kabulEdilebilir: false,
  );
}

class TartimDegerlendirici {
  final double minKg;
  final double kapasiteKg;
  final int sabitOkumaSayisi;
  final double toleransKg;

  final List<double> _son = [];
  double? _kilitKg;

  TartimDegerlendirici({
    this.minKg = 0.020,
    this.kapasiteKg = 30.0,
    this.sabitOkumaSayisi = 3,
    this.toleransKg = 0.0005,
  });

  bool get kilitli => _kilitKg != null;

  /// Kasiyer [kg]'ı sepete ekledi → terazi boşalana kadar kilit.
  void kabulEdildi(double kg) => _kilitKg = kg;

  /// Bağlantı yenilenince / ayar değişince.
  void sifirla() {
    _son.clear();
    _kilitKg = null;
  }

  TartimDurumu ekle(TartimOkuma o) {
    final kg = o.kg;
    if (kg == null) {
      _son.clear();
      return TartimDurumu(
        kg: null,
        sabit: false,
        asiriYuk: o.asiriYuk,
        eksi: o.eksi,
        kilitli: kilitli,
        kabulEdilebilir: false,
        neden: o.asiriYuk
            ? 'Aşırı yük'
            : o.eksi
            ? 'Eksi ağırlık'
            : 'Ürün oynuyor',
      );
    }

    // Terazi boşaldı → kilit kalkar.
    if (_kilitKg != null && kg < minKg) _kilitKg = null;

    _son.add(kg);
    if (_son.length > sabitOkumaSayisi) _son.removeAt(0);

    final bool sabit;
    if (o.sabit != null) {
      sabit = o.sabit!;
    } else {
      sabit =
          _son.length >= sabitOkumaSayisi &&
          _son.every((d) => (d - _son.first).abs() <= toleransKg);
    }

    String? neden;
    if (o.asiriYuk || kg > kapasiteKg) {
      neden = 'Aşırı yük';
    } else if (o.eksi || kg < 0) {
      neden = 'Eksi ağırlık';
    } else if (kg < minKg) {
      neden = 'Terazi boş';
    } else if (!sabit) {
      neden = 'Ürün oynuyor';
    } else if (_kilitKg != null) {
      neden = 'Önce teraziyi boşaltın';
    }

    return TartimDurumu(
      kg: kg,
      sabit: sabit,
      asiriYuk: o.asiriYuk || kg > kapasiteKg,
      eksi: o.eksi || kg < 0,
      kilitli: _kilitKg != null,
      kabulEdilebilir: neden == null,
      neden: neden,
    );
  }
}
