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
import 'para_utils.dart';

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
    'gr',
    'kg',
    'ml',
    'lt',
    'cl',
    'adet',
    'paket',
    'koli',
    'kutu',
    'li',
    'lu',
    'lik',
    'luk',
    'ile',
    've',
    'icin',
    'yeni',
    'super',
    'mini',
    'maxi',
    'buyuk',
    'kucuk',
    'orta',
    'boy',
    'pet',
    'cam',
    'teneke',
    'gram',
    'litre',
    'kilo',
    'kilogram',
    'ekonomik',
    'avantaj',
    'firsat',
    'promo',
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
      (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .first
          .key;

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
  static UrunOnerisi oner(String ad, List<UrunModel> urunler, {int? haricId}) {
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
    final secilen = puanli
        .where((e) => e.$2 == enIyi)
        .map((e) => e.$1)
        .toList();

    final ana = _oy(secilen.map((u) => u.anaGrup), esik: esik);
    final alt = ana == null
        ? null
        : _oy(
            secilen
                .where(
                  (u) => aramaNormalize(u.anaGrup ?? '') == aramaNormalize(ana),
                )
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
      if (aramaNormalize(u.urunAdi.trim()).replaceAll(RegExp(r'\s+'), ' ') ==
          n) {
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
    'ad': 'adet',
    'adt': 'adet',
    'adet': 'adet',
    'tane': 'adet',
    'pcs': 'adet',
    'kg': 'kg',
    'kilo': 'kg',
    'kilogram': 'kg',
    'kgm': 'kg',
    'g': 'gr',
    'gr': 'gr',
    'gram': 'gr',
    'grm': 'gr',
    'l': 'litre',
    'lt': 'litre',
    'ltr': 'litre',
    'litre': 'litre',
    'ltre': 'litre',
    'ml': 'ml',
    'mililitre': 'ml',
    'pk': 'paket',
    'pkt': 'paket',
    'paket': 'paket',
    'kl': 'koli',
    'koli': 'koli',
    'kol': 'koli',
    'm': 'metre',
    'mt': 'metre',
    'mtr': 'metre',
    'metre': 'metre',
  };
  final n = aramaNormalize(t).replaceAll('.', '');
  final hedefler = {n, ?esanlam[n]};
  for (final b in tanimli) {
    final bn = aramaNormalize(b.trim());
    if (hedefler.contains(bn) || hedefler.contains(esanlam[bn])) return b;
  }
  return null;
}

/// Fatura satırından ADET başına NET alış fiyatı (KDV hariç ve KDV dahil).
///
/// Canlı fatura denemesinde bulundu (2026-11-26): toptancı faturasında birim
/// "Koli", fiyat KOLİ başına ve iskontolu ("SUCUK 180G (12)", 2.155,92 ₺,
/// %7 iskonto). Önceden koli brüt fiyatı ürünün (adet) alış fiyatı olarak
/// yazılıyordu.
///
/// 2026-11-27 (kullanıcı isteği — "fatura okutunca içindeki adede göre alış ve
/// alış KDV'liyi hesaplayarak yazsın"): koli içi adet artık 3 kaynaktan
/// bulunur — faturadaki toplam adet sütunu (Top.Ad.) ÷ miktar, AI'nın okuduğu
/// koli içi adet, addaki "(12)" / "12'li" / "x24". Satır tutarı birim fiyattan
/// düşükse (iskonto sütunu okunamamış) net fiyat satır tutarından bulunur.
/// Fiyat KDV dahil yazılmış faturada KDV hariç fiyat geri hesaplanır.
class FaturaFiyati {
  /// Adet başına net alış (KDV hariç); hesaplanamadıysa null.
  final double? adetFiyati;

  /// Adet başına net alış (KDV dahil). KDV oranı okunamadıysa null.
  final double? adetFiyatiKdvDahil;

  /// Hesapta kullanılan KDV oranı (faturadan okunan).
  final double? kdvOrani;

  /// Koli içi adet (koli/kasa satırında).
  final int? koliIci;

  /// Koli içi adet nereden bulundu ("toplam adet", "fatura", "ad").
  final String? koliIciKaynak;

  /// Koli tipi birim mi (Koli, Kasa, Kutu, Balya)?
  final bool koliMi;

  /// Koli adedi ("(12)") ayıklanmış ürün adı.
  final String? ad;

  /// Kullanıcıya gösterilecek hesap özeti (ör. "2.155,92 − %7 = 2.005,01 ÷ 12").
  final String? hesap;

  /// Kullanıcıya söylenecek not (ör. koli içi bulunamadı).
  final String? uyari;

  const FaturaFiyati({
    this.adetFiyati,
    this.adetFiyatiKdvDahil,
    this.kdvOrani,
    this.koliIci,
    this.koliIciKaynak,
    this.koliMi = false,
    this.ad,
    this.hesap,
    this.uyari,
  });
}

const _koliBirimleri = {
  'koli',
  'kl',
  'kol',
  'kasa',
  'ks',
  'kutu',
  'balya',
  'koli/adet',
};

int? _tamSayi(num? v) {
  if (v == null || v <= 0) return null;
  final r = v.round();
  return (v - r).abs() < 0.001 ? r : null;
}

FaturaFiyati faturaFiyatiCoz({
  required String? ad,
  required String? birim,
  required double? birimFiyat,
  double? iskontoOrani,
  double? miktar,
  double? toplamTutar,
  double? kdvOrani,
  num? koliIciAdet,
  double? toplamAdet,
  bool fiyatKdvDahil = false,
}) {
  final temizAd = ad?.trim();
  final kdv = (kdvOrani != null && kdvOrani >= 0 && kdvOrani <= 30)
      ? kdvOrani
      : null;
  final m = (miktar != null && miktar > 0) ? miktar : null;
  final isk = (iskontoOrani != null && iskontoOrani > 0 && iskontoOrani < 100)
      ? iskontoOrani
      : 0.0;

  // 1) Fatura birimi (koli/adet) başına NET fiyat.
  double? net;
  final adimlar = <String>[];
  if (birimFiyat != null && birimFiyat > 0) {
    net = isk > 0 ? birimFiyat * (1 - isk / 100) : birimFiyat;
    adimlar.add(
      isk > 0
          ? '${ParaUtils.formatla(birimFiyat)} − %${_oranMetni(isk)} isk. = ${ParaUtils.formatla(ParaUtils.yuvarla(net))}'
          : ParaUtils.formatla(birimFiyat),
    );
  }
  // Satır tutarı ÷ miktar: iskonto sütunu okunamadıysa gerçek net fiyat budur.
  // Yalnız birim fiyattan DÜŞÜKSE (ve makul aralıktaysa) kullanılır — tutar
  // KDV dahil yazılmışsa birim fiyattan yüksek çıkar, o zaman dokunulmaz.
  //
  // 2026-11-27 (Coca-Cola irsaliyesi, canlı): satırda zincir iskonto vardı
  // (%4,35 + %32,52 tutar olarak alt satırlarda); AI tek orana (%35,46)
  // yuvarladı. Satır tutarı orandan hesaplanan fiyatla %2 içinde tutarlıysa
  // faturanın KENDİ net tutarı esas alınır (kuruş kaymaz).
  double? satirNet;
  if (toplamTutar != null && toplamTutar > 0 && m != null) {
    satirNet = toplamTutar / m;
    if (net == null) {
      net = satirNet;
      adimlar.add('${ParaUtils.formatla(toplamTutar)} ÷ ${_oranMetni(m)}');
    } else if (isk > 0 && (satirNet - net).abs() <= net * 0.02) {
      net = satirNet;
      adimlar
        ..clear()
        ..add(
          '${ParaUtils.formatla(birimFiyat!)} − %${_oranMetni(isk)} isk. = '
          '${ParaUtils.formatla(ParaUtils.yuvarla(satirNet))}',
        );
    } else if (isk == 0 && satirNet < net * 0.995 && satirNet > net * 0.5) {
      net = satirNet;
      adimlar
        ..clear()
        ..add(
          'satır tutarı ${ParaUtils.formatla(toplamTutar)} ÷ ${_oranMetni(m)} = '
          '${ParaUtils.formatla(ParaUtils.yuvarla(satirNet))}',
        );
    }
  }
  if (net == null || net <= 0) return FaturaFiyati(ad: temizAd);

  // 2) Koli mi, koli içi kaç adet?
  final b = aramaNormalize(birim?.trim() ?? '').replaceAll('.', '');
  var koliMi = _koliBirimleri.contains(b);
  int? ic;
  String? kaynak;
  var yeniAd = temizAd;

  // a) Faturadaki toplam adet sütunu (Top.Ad.) ÷ miktar — en sağlam kaynak.
  if (toplamAdet != null && m != null && toplamAdet > m) {
    final oran = _tamSayi(toplamAdet / m);
    if (oran != null && oran >= 2) {
      ic = oran;
      kaynak = 'toplam adet';
      koliMi = true; // birim "Paket" yazsa da fiyat koli başına
    }
  }
  // Addaki "(12)" her durumda addan ayıklanır (koli satırında).
  final parantez = RegExp(r'\s*\((\d{1,3})\)\s*$').firstMatch(temizAd ?? '');
  int? addan;
  if (parantez != null) {
    addan = int.parse(parantez.group(1)!);
  } else {
    final li = RegExp(
      r"(?:^|\s)(?:x\s*(\d{1,3})|(\d{1,3})\s*['’]?\s*(?:li|lı|lu|lü))(?=\s|$)",
      caseSensitive: false,
    ).firstMatch(temizAd ?? '');
    if (li != null) addan = int.parse(li.group(1) ?? li.group(2)!);
    // "1X6", "1x12", "P2,5L1X6UB" (Coca-Cola yazımı): 1 × N.
    final birX = RegExp(r'(?<!\d)1\s*[xX×*]\s*(\d{1,3})(?!\d)')
        .firstMatch(temizAd ?? '');
    if (addan == null && birX != null) addan = int.parse(birX.group(1)!);
  }
  if (koliMi) {
    if (parantez != null) yeniAd = temizAd!.substring(0, parantez.start).trim();
    // b) AI'nın okuduğu koli içi adet.
    final ai = _tamSayi(koliIciAdet);
    if (ic == null && ai != null && ai >= 2) {
      ic = ai;
      kaynak = 'fatura';
    }
    // c) Ad: "(12)", "12'li", "x24".
    if (ic == null && addan != null && addan >= 2) {
      ic = addan;
      kaynak = 'ad';
    }
  }

  if (!koliMi) {
    return _sonuc(net, kdv, fiyatKdvDahil, ad: temizAd, adimlar: adimlar);
  }
  if (ic == null) {
    return FaturaFiyati(
      koliMi: true,
      ad: yeniAd,
      kdvOrani: kdv,
      uyari:
          'Faturada fiyat ${birim ?? 'koli'} başına (${ParaUtils.formatla(ParaUtils.yuvarla(net))}'
          '${isk > 0 ? ', iskontolu' : ''}) — koli içi adet okunamadı, '
          '1 adetin alış fiyatını elle girin (koli fiyatı ÷ koli içi adet)',
    );
  }
  // Fiyat zaten ADET başına mı? (sütun "Adet Fiyatı"): satır tutarı ÷ miktar
  // ≈ fiyat × koli içi ise fiyat adet başınadır — yeniden BÖLÜNMEZ.
  if (satirNet != null &&
      (satirNet - net).abs() > net * 0.02 &&
      (satirNet - net * ic).abs() <= satirNet * 0.02) {
    adimlar.add(
      '(fiyat adet başına, $ic adet = ${ParaUtils.formatla(ParaUtils.yuvarla(satirNet))})',
    );
    return _sonuc(
      net,
      kdv,
      fiyatKdvDahil,
      ad: yeniAd,
      adimlar: adimlar,
      koliIci: ic,
      kaynak: kaynak,
    );
  }
  adimlar.add('÷ $ic adet');
  return _sonuc(
    net / ic,
    kdv,
    fiyatKdvDahil,
    ad: yeniAd,
    adimlar: adimlar,
    koliIci: ic,
    kaynak: kaynak,
  );
}

FaturaFiyati _sonuc(
  double adetNet,
  double? kdv,
  bool fiyatKdvDahil, {
  String? ad,
  required List<String> adimlar,
  int? koliIci,
  String? kaynak,
}) {
  double? haric;
  double? dahil;
  String? uyari;
  if (fiyatKdvDahil) {
    dahil = ParaUtils.yuvarla(adetNet);
    if (kdv != null) {
      haric = ParaUtils.yuvarla(ParaUtils.kdvHaricFiyat(adetNet, kdv));
    } else {
      uyari =
          'Faturadaki fiyat KDV dahil ama KDV oranı okunamadı — KDV\'yi seçin';
    }
  } else {
    haric = ParaUtils.yuvarla(adetNet);
    if (kdv != null) {
      // Formda GÖRÜNEN (yuvarlanmış) KDV hariç alıştan: 167,08 × 1,01 =
      // 168,75 — elle sağlama yapan aynı sonucu bulur, form dinleyicisiyle
      // (_alisFiyatHesapla) de tutarlı.
      dahil = ParaUtils.yuvarla(ParaUtils.kdvDahilFiyat(haric, kdv));
    }
  }
  // Özet yalnız gerçek bir hesap varsa (iskonto / bölme): "₺2.155,92 − %7
  // isk. = ₺2.005,01 ÷ 12 adet = ₺167,08". Düz birim fiyat → özet yok.
  String? hesapMetni;
  final birlesik = adimlar.join(' ');
  if (birlesik.contains('÷') ||
      birlesik.contains('−') ||
      birlesik.contains('adet başına')) {
    hesapMetni = adimlar.last.contains('=')
        ? birlesik
        : '$birlesik = ${ParaUtils.formatla(adetNet)}';
  }
  return FaturaFiyati(
    adetFiyati: haric,
    adetFiyatiKdvDahil: dahil,
    kdvOrani: kdv,
    koliIci: koliIci,
    koliIciKaynak: kaynak,
    koliMi: koliIci != null,
    ad: ad,
    hesap: hesapMetni,
    uyari: uyari,
  );
}

String _oranMetni(num v) => v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '').replaceAll('.', ',');

/// Fatura satırı haritasından (AiUrunEkleServisi çıktısı: 'alis_fiyat',
/// 'iskonto_orani', 'miktar', 'toplam_tutar', 'kdv_orani', 'koli_ici_adet',
/// 'toplam_adet', 'fiyat_kdv_dahil') adet fiyatı — form ve seçim penceresinin
/// ORTAK yolu. 0 / boş sayılar "okunamadı" sayılır (KDV 0 dahil).
FaturaFiyati faturaFiyatiSatirdan(Map<String, dynamic> b) {
  double? sayi(Object? v) => v is num && v > 0 ? v.toDouble() : null;
  String? metin(Object? v) {
    final t = v?.toString().trim();
    return (t == null || t.isEmpty || t == 'null') ? null : t;
  }

  return faturaFiyatiCoz(
    ad: metin(b['urun_adi']),
    birim: metin(b['birim_adi']),
    birimFiyat: sayi(b['alis_fiyat']),
    iskontoOrani: sayi(b['iskonto_orani']),
    miktar: sayi(b['miktar']),
    toplamTutar: sayi(b['toplam_tutar']),
    kdvOrani: sayi(b['kdv_orani']),
    koliIciAdet: sayi(b['koli_ici_adet']),
    toplamAdet: sayi(b['toplam_adet']),
    fiyatKdvDahil: b['fiyat_kdv_dahil'] == true,
  );
}

/// Belge sağlaması: satırların net toplamı (iskonto sonrası, KDV hariç)
/// faturanın alt toplamıyla tutmuyorsa bir satır yanlış okunmuştur.
/// Canlı deneme 2026-11-27: bulanık Coca-Cola irsaliyesinde AI bir kez
/// "%17,13"ü "%17,33" okudu (adet alışı 68,19 yerine 68,02) — bu sağlama
/// farkı (≈1 ₺) yakalar. Kuruş yuvarlama farkı (satır başına 2 kuruş)
/// uyarı sayılmaz. Hesaplanamazsa (toplam / satır eksik) null.
String? faturaToplamUyarisi(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  if (araToplam == null || araToplam <= 0 || satirlar.isEmpty) return null;
  double? sayi(Object? v) => v is num && v > 0 ? v.toDouble() : null;
  var toplam = 0.0;
  for (final b in satirlar) {
    final tutar = sayi(b['toplam_tutar']);
    if (tutar != null) {
      toplam += tutar;
      continue;
    }
    final fiyat = sayi(b['alis_fiyat']);
    final m = sayi(b['miktar']);
    if (fiyat == null || m == null) return null;
    final isk = sayi(b['iskonto_orani']) ?? 0;
    toplam += fiyat * m * (isk < 100 ? 1 - isk / 100 : 1);
  }
  toplam = ParaUtils.yuvarla(toplam);
  final fark = ParaUtils.yuvarla((toplam - araToplam).abs());
  // Her satır en çok ~1-2 kuruş yuvarlama farkı taşır.
  final tolerans = 0.03 + 0.02 * satirlar.length;
  if (fark <= tolerans) return null;
  return 'Okunan satırların toplamı ${ParaUtils.formatla(toplam)}, faturanın ara toplamı '
      '${ParaUtils.formatla(araToplam)} (fark ${ParaUtils.formatla(fark)}) — bir satır yanlış '
      'okunmuş olabilir; fiyatı faturayla karşılaştırın';
}
