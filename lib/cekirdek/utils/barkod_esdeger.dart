// lib/cekirdek/utils/barkod_esdeger.dart
//
// Barkod temizleme ve EŞDEĞER arama kodları — TEK KAYNAK, saf Dart
// (Flutter / eklenti bağımlılığı yok → depolar da kullanabilir).
// BarkodServisi.normalizeEt / aramaKodlari bunlara yönlendirir.

/// Okuyucudan/kameradan gelen ham değerin başındaki/sonundaki boşluk ve
/// kontrol karakterlerini (CR, LF, TAB, GS…) temizler. İçerideki GS (FNC1)
/// ayırıcılarına dokunmaz (GS1-128 çözümü onlara ihtiyaç duyar).
String barkodNormalize(String ham) {
  return ham
      .replaceAll(RegExp(r'^[\u0000- \u007F]+'), '')
      .replaceAll(RegExp(r'[\u0000- \u007F]+$'), '');
}

/// Ürün veritabanında denenecek eşdeğer kodlar (ilki okunan değerin kendisi).
///  • 12 hane (UPC-A)            → '0' + kod (EAN-13 karşılığı)
///  • 13 hane ve 0 ile başlıyor → baştaki 0 atılmış hali (UPC-A)
///  • 14 hane ve 0 ile başlıyor → GTIN-14'ün EAN-13 karşılığı
/// iOS UPC-A'yı 13 hane, Android 12 hane döndürür; depoda hangisi
/// kayıtlıysa bulunsun diye hepsi denenmelidir. Kısa kodlar (PLU, terazi
/// ürün kodu) ve harfli kodlar yalnız kendisiyle aranır.
List<String> barkodAramaKodlari(String barkod) {
  final b = barkodNormalize(barkod);
  final sonuc = <String>[];
  void ekle(String s) {
    if (s.isNotEmpty && !sonuc.contains(s)) sonuc.add(s);
  }

  ekle(b);
  if (RegExp(r'^\d+$').hasMatch(b)) {
    if (b.length == 12) ekle('0$b');
    if ((b.length == 13 || b.length == 14) && b.startsWith('0')) {
      ekle(b.substring(1));
    }
  }
  return sonuc;
}
