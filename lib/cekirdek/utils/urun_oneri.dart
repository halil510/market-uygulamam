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

  /// Satırın kendi içinde çelişki var mı (oran ↔ tutar, miktar ↔ tutar) —
  /// muhtemelen yanlış okunmuş; servis faturayı yeniden okur.
  final bool supheli;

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
    this.supheli = false,
  });
}

/// Koli satırında addaki "(12)" koli içi işaretini atar (ad forma temiz
/// gitsin); koli değilse ad aynen kalır.
String? _koliIsaretsizAd(String? ad, String? birim) {
  if (ad == null) return null;
  final b = aramaNormalize(birim?.trim() ?? '').replaceAll('.', '');
  if (!_koliBirimleri.contains(b)) return ad;
  final p = RegExp(r'\s*\((\d{1,3})\)\s*$').firstMatch(ad);
  return p == null ? ad : ad.substring(0, p.start).trim();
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
  String? netKaynagi,
  double? iskontoTutari,
}) {
  final temizAd = ad?.trim();
  final kdv = (kdvOrani != null && kdvOrani >= 0 && kdvOrani <= 30)
      ? kdvOrani
      : null;
  var m = (miktar != null && miktar > 0) ? miktar : null;
  final isk = (iskontoOrani != null && iskontoOrani > 0 && iskontoOrani < 100)
      ? iskontoOrani
      : 0.0;

  // 0) Miktar sağlaması (canlı 2026-11-27, 4. okuma): AI 5 kasayı "1" okudu;
  // tutar (2.994,74) birim fiyat × miktarı (927,96) aşıyordu, adet alışı
  // 249,56 çıktı (doğrusu 49,91). Net tutar brütü AŞAMAZ: aşıyorsa ve fiyat
  // ile iskontodan çıkan miktar tam sayıysa o alınır. Fiyat zaten ADET
  // başınaysa (tutar = fiyat × koli içi × miktar) dokunulmaz.
  String? miktarUyari;
  var tutarYoksay = false;
  if (toplamTutar != null &&
      toplamTutar > 0 &&
      birimFiyat != null &&
      birimFiyat > 0 &&
      m != null &&
      toplamTutar > birimFiyat * m * 1.005) {
    // Basılı iskonto tutarı varsa brüt = tutar + iskonto → miktar = brüt ÷
    // fiyat (oran AI'nın hesabıdır, tutar faturada yazılı); yoksa orandan.
    final itm = iskontoTutari;
    final ima = (itm != null && itm > 0)
        ? (toplamTutar + itm) / birimFiyat
        : toplamTutar / (birimFiyat * (1 - isk / 100));
    final ic0 = _tamSayi(koliIciAdet);
    final adetFiyatiOlabilir =
        ic0 != null && ic0 >= 2 && (ima - m * ic0).abs() <= m * ic0 * 0.02;
    final tam = ima.round();
    if (adetFiyatiOlabilir) {
      // aşağıda "fiyat adet başına" olarak ele alınır
    } else if (tam >= 2 && (ima - tam).abs() <= tam * 0.02) {
      miktarUyari =
          '"${temizAd ?? 'Satır'}": miktar ${_oranMetni(m)} okundu ama satır tutarı '
          '$tam ${birim ?? 'birim'}e denk — $tam alındı, faturayla karşılaştırın';
      m = tam.toDouble();
    } else {
      // Tutar, brütün KDV DAHİL hali mi? (bazı fişlerde satır tutarı KDV
      // dahil yazılır: 100 × 2 = 200, tutar 240 = %20 dahil) → tutar yok
      // sayılır, satır şüpheli DEĞİL.
      final oran = toplamTutar / (birimFiyat * m * (1 - isk / 100));
      final kdvDahilTutar = [
        ?kdvOrani,
        1,
        8,
        10,
        18,
        20,
      ].any((k) => (oran - (1 + k / 100)).abs() <= 0.005);
      if (kdvDahilTutar) {
        tutarYoksay = true;
      } else if (netKaynagi == 'tutar') {
        // Belge toplamı tutarları DOĞRULUYOR ama miktar / iskonto
        // bulunamıyor: YANLIŞ fiyat yazmaktansa boş bırakılır (canlı 19:12
        // derlemesi: iskontosuz kasa fiyatından 77,33 yazılıyordu, doğrusu
        // 49,91).
        return FaturaFiyati(
          ad: _koliIsaretsizAd(temizAd, birim),
          kdvOrani: (kdvOrani != null && kdvOrani >= 0 && kdvOrani <= 30)
              ? kdvOrani
              : null,
          supheli: true,
          uyari:
              '"${temizAd ?? 'Satır'}": satır tutarı (${ParaUtils.formatla(toplamTutar)}) '
              'fiyat × miktarla (${_oranMetni(m)} × ${ParaUtils.formatla(birimFiyat)}) uyuşmuyor — '
              'miktar yanlış okunmuş olabilir; 1 adetin alış fiyatını faturadan elle girin',
        );
      } else {
        // Tutar doğrulanamıyor: fiyat oran / iskontodan, satır şüpheli
        // (servis yeniden okur).
        tutarYoksay = true;
        miktarUyari =
            '"${temizAd ?? 'Satır'}": satır tutarı (${ParaUtils.formatla(toplamTutar)}) '
            'fiyat × miktarla uyuşmuyor — fiyat oran/iskontodan hesaplandı, faturayla karşılaştırın';
      }
    }
  }

  // 1) Fatura birimi (koli/adet) başına NET fiyat.
  double? net;
  final adimlar = <String>[];
  // Faturada BASILI iskonto tutarı (canlı 2026-11-27: AI oranı hiç vermedi,
  // Fanta 2L satır tutarını 386,41 yerine 385,41 okudu; 447,60 − 61,19 =
  // 386,41 bağımsız ikinci kaynak oldu). Brütün içindeyse orandan önce gelir.
  final it = iskontoTutari;
  var iskTutariKullanildi = false;
  if (birimFiyat != null &&
      birimFiyat > 0 &&
      m != null &&
      it != null &&
      it > 0 &&
      it < birimFiyat * m) {
    net = (birimFiyat * m - it) / m;
    iskTutariKullanildi = true;
    adimlar.add(
      '${ParaUtils.formatla(birimFiyat * m)} − ${ParaUtils.formatla(it)} isk. = '
      '${ParaUtils.formatla(ParaUtils.yuvarla(birimFiyat * m - it))}'
      '${m == 1 ? '' : ' ÷ ${_oranMetni(m)} = ${ParaUtils.formatla(ParaUtils.yuvarla(net))}'}',
    );
  } else if (birimFiyat != null && birimFiyat > 0) {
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
  //
  // 2026-11-27 (canlı, 2. tur): AI'nın verdiği ORAN ile satır TUTARI
  // çelişebiliyor (1. satırda "%17,65" ama tutar %35 iskontoya denk). Belge
  // düzeyinde hangisinin doğru olduğu [netKaynagi] ile söylenir
  // ('tutar': satır tutarları faturanın ara toplamını tutuyor; 'oran':
  // oranlardan hesap tutuyor — bkz. faturaNetKaynagiSec). Söylenmezse çelişen
  // satırda faturada BASILI tutar esas alınır ve satır uyarılır.
  double? satirNet;
  String? satirUyari;
  if (toplamTutar != null && toplamTutar > 0 && m != null && !tutarYoksay) {
    final mm = m;
    final sn = toplamTutar / mm;
    satirNet = sn;
    void tutaraGec() {
      net = sn;
      adimlar
        ..clear()
        ..add(
          'satır tutarı ${ParaUtils.formatla(toplamTutar)} ÷ ${_oranMetni(mm)} = '
          '${ParaUtils.formatla(ParaUtils.yuvarla(sn))}',
        );
    }

    final n = net;
    if (n == null) {
      net = sn;
      adimlar.add('${ParaUtils.formatla(toplamTutar)} ÷ ${_oranMetni(mm)}');
    } else if (netKaynagi == 'oran') {
      // belge toplamı oranlarla tutuyor — formül kalır
    } else if (netKaynagi == 'tutar') {
      tutaraGec();
    } else if (iskTutariKullanildi) {
      // İkisi de faturada BASILI: kuruş içinde aynıysa sorun yok; değilse
      // biri yanlış okunmuş — brüt − iskonto kalır, satır şüpheli (servis
      // yeniden okur, belge toplamı hangisinin doğru olduğunu söyler).
      if ((sn - n).abs() * mm > 0.011) {
        satirUyari =
            '"${temizAd ?? 'Satır'}": brüt − iskonto '
            '(${ParaUtils.formatla(ParaUtils.yuvarla(n * mm))}) ile satır tutarı '
            '(${ParaUtils.formatla(toplamTutar)}) uyuşmuyor — faturayla karşılaştırın';
      }
    } else if (isk > 0 && (sn - n).abs() <= n * 0.02) {
      net = sn;
      adimlar
        ..clear()
        ..add(
          '${ParaUtils.formatla(birimFiyat!)} − %${_oranMetni(isk)} isk. = '
          '${ParaUtils.formatla(ParaUtils.yuvarla(sn))}',
        );
    } else if (isk > 0 && sn <= birimFiyat! * 1.005 && sn >= birimFiyat * 0.3) {
      // Oran ile tutar çelişiyor; tutar iskontolu makul aralıkta → basılı
      // tutar esas, kullanıcı uyarılır.
      tutaraGec();
      satirUyari =
          '"${temizAd ?? 'Satır'}": iskonto oranı (%${_oranMetni(isk)}) ile satır tutarı '
          '(${ParaUtils.formatla(toplamTutar)}) uyuşmuyor — tutar esas alındı, faturayla karşılaştırın';
    } else if (isk == 0 && sn < n * 0.995 && sn > n * 0.5) {
      tutaraGec();
    }
  }
  final netSon = net;
  if (miktarUyari != null) {
    satirUyari = satirUyari == null
        ? miktarUyari
        : '$satirUyari • $miktarUyari';
  }
  if (netSon == null || netSon <= 0) return FaturaFiyati(ad: temizAd);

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
    return _sonuc(
      netSon,
      kdv,
      fiyatKdvDahil,
      ad: temizAd,
      adimlar: adimlar,
      ekUyari: satirUyari,
    );
  }
  if (ic == null) {
    return FaturaFiyati(
      koliMi: true,
      supheli: satirUyari != null,
      ad: yeniAd,
      kdvOrani: kdv,
      uyari:
          'Faturada fiyat ${birim ?? 'koli'} başına (${ParaUtils.formatla(ParaUtils.yuvarla(netSon))}'
          '${isk > 0 ? ', iskontolu' : ''}) — koli içi adet okunamadı, '
          '1 adetin alış fiyatını elle girin (koli fiyatı ÷ koli içi adet)',
    );
  }
  // Fiyat zaten ADET başına mı? (sütun "Adet Fiyatı"): satır tutarı ÷ miktar
  // ≈ fiyat × koli içi ise fiyat adet başınadır — yeniden BÖLÜNMEZ.
  if (satirNet != null &&
      (satirNet - netSon).abs() > netSon * 0.02 &&
      (satirNet - netSon * ic).abs() <= satirNet * 0.02) {
    adimlar.add(
      '(fiyat adet başına, $ic adet = ${ParaUtils.formatla(ParaUtils.yuvarla(satirNet))})',
    );
    return _sonuc(
      netSon,
      kdv,
      fiyatKdvDahil,
      ad: yeniAd,
      adimlar: adimlar,
      koliIci: ic,
      kaynak: kaynak,
      ekUyari: satirUyari,
    );
  }
  adimlar.add('÷ $ic adet');
  return _sonuc(
    netSon / ic,
    kdv,
    fiyatKdvDahil,
    ad: yeniAd,
    adimlar: adimlar,
    koliIci: ic,
    kaynak: kaynak,
    ekUyari: satirUyari,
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
  String? ekUyari,
}) {
  double? haric;
  double? dahil;
  String? uyari = ekUyari;
  if (fiyatKdvDahil) {
    dahil = ParaUtils.yuvarla(adetNet);
    if (kdv != null) {
      haric = ParaUtils.yuvarla(ParaUtils.kdvHaricFiyat(adetNet, kdv));
    } else {
      uyari = [
        ?ekUyari,
        "Faturadaki fiyat KDV dahil ama KDV oranı okunamadı — KDV'yi seçin",
      ].join(' • ');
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
    supheli: ekUyari != null,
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
    iskontoTutari: sayi(b['iskonto_tutari']),
    netKaynagi: metin(b['net_kaynagi']),
  );
}

/// Belge sağlaması: satırların net toplamı (iskonto sonrası, KDV hariç)
/// faturanın alt toplamıyla tutmuyorsa bir satır yanlış okunmuştur.
/// Canlı deneme 2026-11-27: bulanık Coca-Cola irsaliyesinde AI bir kez
/// "%17,13"ü "%17,33" okudu (adet alışı 68,19 yerine 68,02) — bu sağlama
/// farkı (≈1 ₺) yakalar. Kuruş yuvarlama farkı (satır başına 2 kuruş)
/// uyarı sayılmaz. Hesaplanamazsa (toplam / satır eksik) null.
///
/// Toplam İKİ yoldan hesaplanır: satır tutarlarıyla ve birim fiyat ×
/// miktar × (1 − iskonto) ile; hangisi ara toplamı tutuyorsa o esas alınır
/// (bkz. faturaNetKaynagiSec).
String? faturaToplamUyarisi(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  final fark = faturaToplamFarki(satirlar, araToplam);
  if (fark == null || araToplam == null) return null;
  if (fark <= _toplamToleransi(satirlar.length)) return null;
  final t = _satirToplami(satirlar, tutarla: true);
  final o = _satirToplami(satirlar, tutarla: false);
  final yakin =
      (t != null &&
          (o == null || (t - araToplam).abs() <= (o - araToplam).abs()))
      ? t
      : o;
  return 'Okunan satırların toplamı ${ParaUtils.formatla(yakin!)}, faturanın ara toplamı '
      '${ParaUtils.formatla(araToplam)} (fark ${ParaUtils.formatla(fark)}) — bir satır yanlış '
      'okunmuş olabilir; fiyatı faturayla karşılaştırın';
}

/// Satırların net toplamı ile faturanın ara toplamı arasındaki EN KÜÇÜK fark
/// (tutarla ya da oranla hesaplanan toplamdan hangisi yakınsa); hesaplanamazsa
/// null. İki okumadan doğrusunu seçmek için de kullanılır.
double? faturaToplamFarki(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  if (araToplam == null || araToplam <= 0 || satirlar.isEmpty) return null;
  final kaynaklar = faturaSatirKaynaklari(satirlar, araToplam);
  final farklar = [
    _satirToplami(satirlar, tutarla: true),
    _satirToplami(satirlar, tutarla: false),
    if (kaynaklar != null) _satirToplami(satirlar, kaynaklar: kaynaklar),
  ].whereType<double>().map((t) => ParaUtils.yuvarla((t - araToplam).abs()));
  if (farklar.isEmpty) return null;
  return farklar.reduce((a, b) => a < b ? a : b);
}

/// Belgedeki satırların neti hangi kaynaktan alınmalı: 'tutar' (satır
/// tutarlarının toplamı ara toplamı tutuyor — faturada basılı değer,
/// öncelikli), 'oran' (birim fiyat × iskonto oranları tutuyor) ya da null
/// (ikisi de tutmuyor / hesaplanamıyor → satır bazında karar,
/// bkz. faturaFiyatiCoz). Canlı deneme 2026-11-27: AI 1. satıra "%17,65"
/// dedi ama satır tutarı %35'e denkti; oran kullanılınca 1 adet 63,68 çıktı
/// (doğrusu 49,91).
String? faturaNetKaynagiSec(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  if (araToplam == null || araToplam <= 0 || satirlar.isEmpty) return null;
  final tol = _toplamToleransi(satirlar.length);
  final t = _satirToplami(satirlar, tutarla: true);
  if (t != null && (t - araToplam).abs() <= tol) return 'tutar';
  final o = _satirToplami(satirlar, tutarla: false);
  if (o != null && (o - araToplam).abs() <= tol) return 'oran';
  return null;
}

/// Satır başına net kaynağı ('tutar' / 'oran'): önce belgenin tamamı için
/// (faturaNetKaynagiSec); tutmazsa TEK satırı öbür kaynağa çevirmek ara
/// toplamı tutturuyorsa o satırın değeri yanlış okunmuştur — o satır öbür
/// kaynaktan alınır. Canlı deneme 2026-11-27: AI Fanta 2L satır tutarını
/// 386,41 yerine 385,81 okudu; tutarlar toplamı 0,61 ₺ eksikti, o satırı
/// oranla (447,60 × (1 − %13,67) = 386,41) almak toplamı tam tutturdu.
/// Bulunamazsa null.
List<String>? faturaSatirKaynaklari(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  final hepsi = faturaNetKaynagiSec(satirlar, araToplam);
  if (hepsi != null) return List.filled(satirlar.length, hepsi);
  if (araToplam == null || araToplam <= 0 || satirlar.isEmpty) return null;
  final tol = _toplamToleransi(satirlar.length);
  final t = satirlar.map((b) => _satirNeti(b, tutarla: true)).toList();
  final o = satirlar.map((b) => _satirNeti(b, tutarla: false)).toList();
  if (t.contains(null) || o.contains(null)) return null;
  final tToplam = t.fold<double>(0, (a, v) => a + v!);
  final oToplam = o.fold<double>(0, (a, v) => a + v!);
  // Aday düzeltmeler: en küçük kalan fark seçilir; 2 kuruşa kadar eşit
  // sayılır ve faturada BASILI tutarlar esas kalır (önce denenir).
  List<String>? enIyi;
  var enIyiFark = double.infinity;
  void dene(double toplam, int i, String taban) {
    final fark = (toplam - araToplam).abs();
    // 2 kuruştan küçük üstünlük yuvarlama gürültüsüdür → önce bulunan
    // (tutar tabanlı) aday korunur.
    if (fark <= tol && fark < enIyiFark - 0.02) {
      enIyiFark = fark;
      final ters = taban == 'tutar' ? 'oran' : 'tutar';
      enIyi = [for (var j = 0; j < satirlar.length; j++) j == i ? ters : taban];
    }
  }

  for (var i = 0; i < satirlar.length; i++) {
    if ((t[i]! - o[i]!).abs() <= 0.01) continue; // iki yol aynı → fark etmez
    dene(tToplam - t[i]! + o[i]!, i, 'tutar');
  }
  for (var i = 0; i < satirlar.length; i++) {
    if ((t[i]! - o[i]!).abs() <= 0.01) continue;
    dene(oToplam - o[i]! + t[i]!, i, 'oran');
  }
  return enIyi;
}

/// Her satır en çok ~1-2 kuruş yuvarlama farkı taşır.
double _toplamToleransi(int satirSayisi) => 0.03 + 0.02 * satirSayisi;

/// [tutarla]: önce satır tutarı, yoksa fiyat × miktar × (1 − isk.);
/// değilse tersi. [kaynaklar] verilirse satır başına o kaynak. Bir satır iki
/// yoldan da hesaplanamazsa null.
double? _satirToplami(
  List<Map<String, dynamic>> satirlar, {
  bool tutarla = true,
  List<String>? kaynaklar,
}) {
  var toplam = 0.0;
  for (var i = 0; i < satirlar.length; i++) {
    final deger = _satirNeti(
      satirlar[i],
      tutarla: kaynaklar == null ? tutarla : kaynaklar[i] == 'tutar',
    );
    if (deger == null) return null;
    toplam += deger;
  }
  return ParaUtils.yuvarla(toplam);
}

double? _satirNeti(Map<String, dynamic> b, {required bool tutarla}) {
  double? sayi(Object? v) => v is num && v > 0 ? v.toDouble() : null;
  final tutar = sayi(b['toplam_tutar']);
  final fiyat = sayi(b['alis_fiyat']);
  final m = sayi(b['miktar']);
  final isk = sayi(b['iskonto_orani']) ?? 0;
  final it = sayi(b['iskonto_tutari']);
  // "oran" yolu = brüt − iskonto: basılı iskonto tutarı varsa o, yoksa oran.
  final oranla = (fiyat != null && m != null)
      ? (it != null && it < fiyat * m
            ? fiyat * m - it
            : fiyat * m * (isk < 100 ? 1 - isk / 100 : 1))
      : null;
  return tutarla ? (tutar ?? oranla) : (oranla ?? tutar);
}

/// Satır tutarı okunamamış TEK satır varsa, tutarını faturanın ara
/// toplamından tamamlar: ara toplam − diğer satırların tutarları. Satıra
/// 'toplam_tutar_tahmini' = true işlenir. Canlı 2026-11-27: AI 1. satırın
/// tutarını hiç vermedi, miktarı 1 okudu → iskontosuz kasa fiyatından 77,33
/// yazılıyordu (doğrusu 49,91); tamamlanan tutar miktar sağlamasına girer.
/// Birden çok eksik satır ya da ara toplam yoksa hiçbir şey yapmaz.
void faturaEksikTutariTamamla(
  List<Map<String, dynamic>> satirlar,
  double? araToplam,
) {
  if (araToplam == null || araToplam <= 0 || satirlar.length < 2) return;
  bool dolu(Object? v) => v is num && v > 0;
  final eksik = [
    for (var i = 0; i < satirlar.length; i++)
      if (!dolu(satirlar[i]['toplam_tutar'])) i,
  ];
  if (eksik.length != 1) return;
  var digerleri = 0.0;
  for (var i = 0; i < satirlar.length; i++) {
    if (i != eksik.first) {
      digerleri += (satirlar[i]['toplam_tutar'] as num).toDouble();
    }
  }
  final kalan = ParaUtils.yuvarla(araToplam - digerleri);
  if (kalan <= 0) return;
  satirlar[eksik.first]
    ..['toplam_tutar'] = kalan
    ..['toplam_tutar_tahmini'] = true;
}
