// lib/cekirdek/terazi/terazi_okuma.dart
//
// Canlı teraziden gelen TEK bir okuma (çözülmüş çerçeve). Saf Dart.

class TartimOkuma {
  /// Net ağırlık (kg). Terazi yalnız durum bildirdiyse (ör. Toledo "?"
  /// çerçevesi: ürün oynuyor) null.
  final double? kg;

  /// Terazinin kendi "SABİT" bilgisi. null = bu protokol/çerçeve sabitlik
  /// bildirmiyor → TartimDegerlendirici art arda aynı okumalara bakar.
  final bool? sabit;

  /// Kapasite aşıldı / aşırı yük çerçevesi.
  final bool asiriYuk;

  /// Sıfırın altı (eksi ağırlık — dara fazla alındı, kefe kalktı…).
  final bool eksi;

  /// Çerçevenin okunur hali (ham günlük ve hata ayıklama için).
  final String ham;

  const TartimOkuma({
    required this.kg,
    this.sabit,
    this.asiriYuk = false,
    this.eksi = false,
    this.ham = '',
  });

  @override
  String toString() =>
      'TartimOkuma(kg=$kg, sabit=$sabit, asiriYuk=$asiriYuk, eksi=$eksi, ham="$ham")';
}
