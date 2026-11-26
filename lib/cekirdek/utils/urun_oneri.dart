// Ürün kartı doldurma — AI'SIZ (asistansız) öneri motoru + ortak doğrulayıcılar.
//
// Mağazanın KENDİ ürünlerinden öğrenir: yeni ürünün adına benzeyen kayıtlı
// ürünlerin en sık grubu / birimi / KDV'si önerilir; marka yalnız adın İÇİNDE
// geçiyorsa (kayıtlı marka listesinden) önerilir — tahmin yürütülmez.
// İnternet, API anahtarı gerektirmez; grup adları mağazanın kendi yazımıyla
// gelir (AI "Atıştırmalık" derken mağaza "ÇEREZ" kullanıyor olabilir).
//
// Saf Dart — ekran yalnız sonucu forma yazar (test edilebilir).
import '../../modeller/urun_model.dart';
import 'metin_arama.dart';

/// Benzer ürünlerden çıkan öneri. Alan null ise önerilecek güvenilir değer yok.
class UrunOnerisi {
  final String? anaGrup;
  final String? altGrup;
  final String? marka;
  final String? birim;
  final String? kdv;

  /// Öneriye dayanak olan benzer ürünlerin adları (en çok 3).
  final List<String> ornekler;

  const UrunOnerisi({
    this.anaGrup,
    this.altGrup,
    this.marka,
    this.birim,
    this.kdv,
    this.ornekler = const [],
  });

  static const bos = UrunOnerisi();

  bool get bosMu =>
      anaGrup == null &&
      altGrup == null &&
      marka == null &&
      birim == null &&
      kdv == null;
}

class UrunOneriMotoru {
  UrunOneriMotoru._();

  /// Ad içindeki anlamsız (ölçü/ek) kelimeler — benzerlikte sayılmaz.
  static const _dolgu = {
    'gr', 'kg', 'ml', 'lt', 'cl', 'adet', 'paket', 'koli', 'kutu', 'li',
    'lu', 'lik', 'luk', 'ile', 've', 'icin', 'yeni', 'super', 'mini', 'maxi',
    'buyuk', 'kucuk', 'orta', 'boy', 'pet', 'cam', 'teneke', 'gram', 'litre',
    'kilo', 'kilogram', 'ekonomik', 'avantaj', 'firsat', 'promo',
  };

  /// Normalize edilmiş anlamlı kelimeler (≥3 harf, rakamla başlamayan).
  /// "Ülker Çikolatalı Gofret 36g" → [ulker, cikolatali, gofret]
  static List<String> kelimeler(String ad) {
    final sonuc = <String>[];
    for (final k in aramaNormalize(ad).split(RegExp(r'[^a-z0-9]+'))) {
      if (k.length < 3) continue;
      if (RegExp(r'^\d').hasMatch(k)) continue;
      if (_dolgu.contains(k)) continue;
      if (!sonuc.contains(k)) sonuc.add(k);
    }
    return sonuc;
  }

  /// "cikolata" ~ "cikolatali" (Türkçe ek), kısa kelimelerde tam eşitlik.
  static bool _benzer(String a, String b) {
    if (a == b) return true;
    if (a.length < 4 || b.length < 4) return false;
    return a.startsWith(b) || b.startsWith(a);
  }

  /// Kayıtlı markalardan adın içinde (kelime sınırıyla) geçen EN UZUN olanı.
  /// Yazımı, o markanın mağazada en sık kullanılan yazımıdır.
  static String? markaBul(String ad, Iterable<String?> markalar) {
    final adMetni = ' ${kelimeler(ad).join(' ')} ';
    final sayac = <String, Map<String, int>>{};
    for (final m in markalar) {
      if (m == null || m.trim().isEmpty) continue;
      final anahtar = kelimeler(m).join(' ');
      if (anahtar.isEmpty) continue;
      final yazimlar = sayac.putIfAbsent(anahtar, () => {});
      yazimlar[m.trim()] = (yazimlar[m.trim()] ?? 0) + 1;
    }
    String? enIyi;
    for (final anahtar in sayac.keys) {
      if (!adMetni.contains(' $anahtar ')) continue;
      if (enIyi == null || anahtar.length > enIyi.length) enIyi = anahtar;
    }
    if (enIyi == null) return null;
    return _enSik(sayac[enIyi]!);
  }

  static String _enSik(Map<String, int> m) =>
      (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;

  /// Çoğunluk oyu: geçerli oyların en az [esik] kadarı aynıysa o değer.
  /// Değerler normalize edilerek sayılır, en sık yazımı döner.
  static String? _oy(Iterable<String?> degerler, {double esik = 0.6}) {
    final gruplar = <String, Map<String, int>>{};
    var toplam = 0;
    for (final d in degerler) {
      final t = d?.trim() ?? '';
      if (t.isEmpty) continue;
      toplam++;
      final g = gruplar.putIfAbsent(aramaNormalize(t), () => {});
      g[t] = (g[t] ?? 0) + 1;
    }
    if (toplam == 0) return null;
    MapEntry<String, Map<String, int>>? kazanan;
    var kazananSayi = 0;
    for (final e in gruplar.entries) {
      final n = e.value.values.fold<int>(0, (a, b) => a + b);
      if (n > kazananSayi) {
        kazanan = e;
        kazananSayi = n;
      }
    }
    if (kazanan == null || kazananSayi / toplam < esik) return null;
    return _enSik(kazanan.value);
  }

  /// [ad] için [urunler] içinden öneri üretir. [haricId]: düzenlenen ürünün
  /// kendisi (kendine benzetilmesin).
  static UrunOnerisi oner(
    String ad,
    List<UrunModel> urunler, {
    int? haricId,
  }) {
    final k = kelimeler(ad);
    if (k.isEmpty || urunler.isEmpty) return UrunOnerisi.bos;

    final adaylar = urunler.where((u) => u.id == null || u.id != haricId);
    final marka = markaBul(ad, adaylar.map((u) => u.marka));
    final markaK = marka == null ? const <String>{} : kelimeler(marka).toSet();
    // Marka kelimesi grup belirlemez (Ülker hem gofret hem süt satar).
    final anlamli = k.where((w) => !markaK.contains(w)).toList();

    final puanli = <(UrunModel, int)>[];
    if (anlamli.isNotEmpty) {
      for (final u in adaylar) {
        final uk = kelimeler(u.urunAdi);
        if (uk.isEmpty) continue;
        final p = anlamli.where((a) => uk.any((b) => _benzer(a, b))).length;
        if (p > 0) puanli.add((u, p));
      }
    }
    if (puanli.isEmpty) {
      return marka == null ? UrunOnerisi.bos : UrunOnerisi(marka: marka);
    }
    final enIyi = puanli.map((e) => e.$2).reduce((a, b) => a > b ? a : b);
    // Çok kelimeli adda tek ortak kelime zayıf dayanaktır ("Çikolatalı Süt"
    // ile "Çikolatalı Gofret") → o durumda daha yüksek çoğunluk istenir.
    final zayif = enIyi == 1 && anlamli.length >= 2;
    final esik = zayif ? 0.8 : 0.6;
    final secilen = puanli.where((e) => e.$2 == enIyi).map((e) => e.$1).toList();

    final ana = _oy(secilen.map((u) => u.anaGrup), esik: esik);
    final alt = ana == null
        ? null
        : _oy(
            secilen
                .where((u) => aramaNormalize(u.anaGrup ?? '') == aramaNormalize(ana))
                .map((u) => u.altGrup),
            esik: esik,
          );
    final birim = _oy(secilen.map((u) => u.birimAdi), esik: esik);
    final kdv = _oy(
      secilen.map((u) => UrunModel.kdvOranCoz(u.kdvOran).toStringAsFixed(0)),
      esik: esik,
    );
    return UrunOnerisi(
      anaGrup: ana,
      altGrup: alt,
      marka: marka,
      birim: birim,
      kdv: kdv,
      ornekler: secilen.take(3).map((u) => u.urunAdi).toList(),
    );
  }

  /// Aynı adla (Türkçe harf / büyük-küçük farkı gözetmeden) kayıtlı ürün.
  static UrunModel? ayniAdli(
    String ad,
    List<UrunModel> urunler, {
    int? haricId,
  }) {
    final n = aramaNormalize(ad.trim()).replaceAll(RegExp(r'\s+'), ' ');
    if (n.isEmpty) return null;
    for (final u in urunler) {
      if (u.id != null && u.id == haricId) continue;
      if (aramaNormalize(u.urunAdi.trim()).replaceAll(RegExp(r'\s+'), ' ') == n) {
        return u;
      }
    }
    return null;
  }
}

/// GTIN (EAN-8 / UPC-A / EAN-13 / GTIN-14) sağlaması. Faturadaki "kod"
/// sütunu çoğu zaman tedarikçinin stok kodudur — yalnız gerçek barkod
/// barkod alanına yazılsın diye.
bool gtinGecerli(String s) {
  if (!RegExp(r'^\d+$').hasMatch(s)) return false;
  if (![8, 12, 13, 14].contains(s.length)) return false;
  if (RegExp(r'^0+$').hasMatch(s)) return false;
  final g = s.padLeft(14, '0');
  var t = 0;
  for (var i = 0; i < 13; i++) {
    t += int.parse(g[i]) * (i.isEven ? 3 : 1);
  }
  return (10 - t % 10) % 10 == int.parse(g[13]);
}

/// Geçerli KDV oranı metni ("1", "10", "20"…) ya da null.
const izinliKdvOranlari = ['0', '1', '8', '10', '18', '20'];
String? kdvMetni(num? v) {
  if (v == null) return null;
  final y = v.round();
  if ((v - y).abs() > 0.01) return null;
  final s = '$y';
  return izinliKdvOranlari.contains(s) ? s : null;
}

/// AI / fatura / sesle gelen birim adını mağazanın TANIMLI birimlerinden
/// birine eşler ("kilo" → "KG", "Ad" → "ADET"). Eşleşme yoksa null.
String? birimEsle(String? ham, List<String> tanimli) {
  final t = ham?.trim() ?? '';
  if (t.isEmpty) return null;
  const esanlam = {
    'ad': 'adet', 'adt': 'adet', 'adet': 'adet', 'tane': 'adet', 'pcs': 'adet',
    'kg': 'kg', 'kilo': 'kg', 'kilogram': 'kg', 'kgm': 'kg',
    'g': 'gr', 'gr': 'gr', 'gram': 'gr', 'grm': 'gr',
    'l': 'litre', 'lt': 'litre', 'ltr': 'litre', 'litre': 'litre', 'ltre': 'litre',
    'ml': 'ml', 'mililitre': 'ml',
    'pk': 'paket', 'pkt': 'paket', 'paket': 'paket',
    'kl': 'koli', 'koli': 'koli', 'kol': 'koli',
    'm': 'metre', 'mt': 'metre', 'mtr': 'metre', 'metre': 'metre',
  };
  final n = aramaNormalize(t).replaceAll('.', '');
  final hedefler = {n, ?esanlam[n]};
  for (final b in tanimli) {
    final bn = aramaNormalize(b.trim());
    if (hedefler.contains(bn) || hedefler.contains(esanlam[bn])) return b;
  }
  return null;
}
