// lib/cekirdek/utils/terazi_yardimci.dart
//
// Terazi (etiketli tartım barkodu) kuralları — TEK KAYNAK, saf Dart.
// Satış, iade ve alım ekranları AYNI kuralı kullanır (önceden alım ekranı
// sıfırsız kodu da deniyordu, satış/iade denemiyordu → "Ürün Bulunamadı").
//
// Barkod: 2X CCCCC GGGGG K  → CCCCC ürün kodu, GGGGG gram (bkz.
// BarkodServisi.tartimBarkodCoz).

/// Terazi etiketindeki ürün kodunun (ör. "00123") ürün kartında aranacak
/// biçimleri: önce olduğu gibi, sonra baştaki sıfırlar atılmış ("123").
/// Ürün kartına kod hangi biçimde yazıldıysa bulunsun diye.
List<String> teraziUrunKodAdaylari(String urunKodu) {
  final k = urunKodu.trim();
  if (k.isEmpty) return const [];
  final sonuc = <String>[k];
  final sifirsiz = k.replaceFirst(RegExp(r'^0+'), '');
  if (sifirsiz.isNotEmpty && sifirsiz != k) sonuc.add(sifirsiz);
  return sonuc;
}

/// Terazi barkodundaki ağırlığın ürünün birimine göre nasıl yorumlanacağı.
enum TeraziBirimi { kg, gram, uyumsuz }

/// Birim adını ("KG", "Kilogram", "GR", "Gram"…) terazi birimine çevirir.
/// Adet, litre, metre gibi birimler ağırlıkla satılamaz → [TeraziBirimi.uyumsuz].
TeraziBirimi teraziBirimi(String birimAdi) {
  final b = birimAdi
      .trim()
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .toLowerCase()
      .replaceAll('ı', 'i');
  if (b == 'kg' || b == 'kilogram' || b == 'kilo') return TeraziBirimi.kg;
  if (b == 'gr' || b == 'g' || b == 'gram') return TeraziBirimi.gram;
  return TeraziBirimi.uyumsuz;
}

/// Terazi barkodundaki [gram] ağırlığın, birimi [birimAdi] olan üründe
/// sepete girecek miktarı. KG → 0,450; GRAM → 450. Birim ağırlık değilse
/// (adet, litre…) null: ekran kullanıcıya sormadan EKLEMEMELİ.
double? teraziMiktari(String birimAdi, int gram) {
  switch (teraziBirimi(birimAdi)) {
    case TeraziBirimi.kg:
      return miktarYuvarla(gram / 1000.0);
    case TeraziBirimi.gram:
      return gram.toDouble();
    case TeraziBirimi.uyumsuz:
      return null;
  }
}

/// Miktarı 3 ondalığa (gram hassasiyeti) yuvarlar. Aynı ürün iki kez
/// tartılınca 0.35 + 0.425 = 0.7749999… gibi kayan nokta artıklarını siler.
double miktarYuvarla(double m) => (m * 1000).roundToDouble() / 1000;
