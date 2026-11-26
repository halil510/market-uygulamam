// lib/servisler/excel_urun_birlestirici.dart
//
// Saf (DB'siz) birleştirme mantığı — ExcelServisi.exceldenurunleriBytesIceriAl()
// GÜNCELLEME dalından ayrıldı ki DB/singleton'a bağımlı olmadan izole test
// edilebilsin (bkz. sync_cakisma_tespit.dart'taki aynı desen).
import '../cekirdek/utils/para_utils.dart';
import '../modeller/urun_model.dart';

/// [ExcelUrunBirlestirici.fiyatKarari] sonucu. alis / alisKdvDahil null =
/// o alana dokunma (mevcut değer korunur).
typedef ExcelFiyatKarari = ({
  double satis,
  double? alis,
  double? alisKdvDahil,
  bool dusukFiyatKorundu,
});

class ExcelUrunBirlestirici {
  /// Kuruşa yuvarlanmış karşılaştırma: [yeni] gerçekten [eski]'den büyük mü.
  static bool _buyuk(double yeni, double eski) =>
      ParaUtils.yuvarla(yeni) > ParaUtils.yuvarla(eski);

  /// FİYAT YALNIZ ARTAR (2026-11-24 kullanıcı kuralı): "listemde 10 lira,
  /// Excel'de 10'dan yüksekse güncellenecek, 8 ise dokunmayacak."
  ///
  /// MEVCUT ürün için satış fiyatı ve alış fiyatı (KDV hariç + KDV dahil
  /// birlikte) Excel'deki değer mevcut değerden YÜKSEKSE güncellenir;
  /// eşit, düşük, boş ya da 0 ise mevcut değer korunur. Yeni ürüne
  /// uygulanmaz (karşılaştırılacak fiyat yok).
  ///
  /// Alış iki alan olarak ayrı ayrı değil ÇİFT olarak karar verilir
  /// (biri artıp öteki kalırsa KDV hariç/dahil tutarsız olurdu).
  /// Karşılaştırma, Excel'de kullanıcının verdiği sütun üzerinden yapılır:
  /// [alisKdvDahilEsas] true ise KDV dahil alış, değilse KDV hariç alış.
  ///
  /// [alisFiyat] / [alisFiyatKdvDahil] null = Excel'de alış sütunu yok.
  /// [yeniKdvOran] null = Excel'de KDV sütunu yok. Alış korunur ama KDV
  /// oranı değişirse, KDV dahil alış korunan KDV hariç alıştan yeni oranla
  /// yeniden hesaplanır (oranla çift tutarlı kalsın; maliyet aynı kalır).
  ///
  /// [dusukFiyatKorundu]: Excel'de dolu (> 0) bir fiyat mevcut fiyattan
  /// DÜŞÜK olduğu için yazılmadıysa true — sonuç penceresinde sayılır.
  static ExcelFiyatKarari fiyatKarari({
    required UrunModel mevcut,
    required double satisFiyat,
    double? alisFiyat,
    double? alisFiyatKdvDahil,
    bool alisKdvDahilEsas = false,
    double? yeniKdvOran,
  }) {
    var dusuk = false;

    final double satis;
    if (_buyuk(satisFiyat, mevcut.satisFiyati)) {
      satis = satisFiyat;
    } else {
      satis = mevcut.satisFiyati;
      if (satisFiyat > 0 && _buyuk(mevcut.satisFiyati, satisFiyat)) dusuk = true;
    }

    double? alis;
    double? alisD;
    if (alisFiyat != null && alisFiyatKdvDahil != null) {
      final yeni = alisKdvDahilEsas ? alisFiyatKdvDahil : alisFiyat;
      final eski = alisKdvDahilEsas ? mevcut.alisFiyatKdvDahil : mevcut.alisFiyat;
      if (_buyuk(yeni, eski)) {
        alis = alisFiyat;
        alisD = alisFiyatKdvDahil;
      } else {
        if (yeni > 0 && _buyuk(eski, yeni)) dusuk = true;
        final eskiOran = mevcut.alisKdvOran > 0
            ? mevcut.alisKdvOran
            : UrunModel.kdvOranCoz(mevcut.kdvOran);
        if (yeniKdvOran != null && yeniKdvOran != eskiOran && mevcut.alisFiyat > 0) {
          alis = mevcut.alisFiyat;
          alisD = ParaUtils.yuvarla(ParaUtils.kdvDahilFiyat(mevcut.alisFiyat, yeniKdvOran));
        }
      }
    }

    return (satis: satis, alis: alis, alisKdvDahil: alisD, dusukFiyatKorundu: dusuk);
  }

  /// Var olan bir ürünü ([mevcut]), Excel satırından okunan alanlarla
  /// birleştirir. Excel'de GERÇEKTEN VAR OLAN (sütunu bulunan) alanlar
  /// [null] OLMAYAN parametreler olarak verilir ve uygulanır; bir
  /// parametre [null] geçilirse (o sütun Excel'de yoktu/boştu demektir)
  /// [mevcut] kayıttaki değer OLDUĞU GİBİ korunur.
  ///
  /// KASITLI OLARAK parametre listesinde OLMAYAN alanlar (global_id,
  /// qr_menude, minimum/maksimum stok, seri/lot takibi, toptan satış
  /// alanları, puan oranı, resim, PLU, ölçüler, muhasebe kodu vb.) —
  /// bunlar Excel içe aktarımının hiç bilmediği/dokunmaması gereken
  /// alanlardır ve copyWith() onları otomatik olarak [mevcut]'tan
  /// korur. Bkz. exceldenurunleriBytesIceriAl() içindeki kök neden
  /// notu: bu ayrım yapılmadan önce, birkaç sütunlu tipik bir fiyat/
  /// stok güncelleme Excel'i, bu alanların TÜMÜNÜ sessizce sıfırlıyordu.
  static UrunModel guncellemeIcinBirlestir({
    required UrunModel mevcut,
    required String urunAdi,
    required double satisFiyat,
    String? kod,
    String? barkod,
    String? barkodlar,
    String? birim,
    double? alisFiyat,
    double? alisFiyatKdvDahil,
    double? stok,
    double? kdvOran,
    String? anaGrup,
    bool? aktif,
    String? marka,
    String? alan1,
    double? indirimOrani,
    bool? otomatikIndirim,
    double? indirimliFiyatKayitli,
    double? eskiFiyat,
    DateTime? eskiFiyatTarih,
    String? promosyonGrup,
    bool? promosyonAktif,
    double? receteKatsayi,
    String? lotAciklama,
    double? hacim,
    bool? evrakKontrolAktif,
    double? netAlisFiyat,
    String? lastUpdated,
  }) =>
      mevcut.copyWith(
        kod: kod,
        barkod: barkod,
        barkodlar: barkodlar,
        urunAdi: urunAdi,
        birimAdi: birim,
        alisFiyat: alisFiyat,
        alisFiyatKdvDahil: alisFiyatKdvDahil,
        satisFiyati: satisFiyat,
        stok: stok,
        alisKdvOran: kdvOran,
        kdvOran: kdvOran?.toStringAsFixed(0),
        anaGrup: anaGrup,
        aktif: aktif,
        marka: marka,
        alan1: alan1,
        indirimOrani: indirimOrani,
        otomatikIndirim: otomatikIndirim,
        indirimliFiyatKayitli: indirimliFiyatKayitli,
        eskiFiyat: eskiFiyat,
        eskiFiyatTarih: eskiFiyatTarih,
        promosyonGrup: promosyonGrup,
        promosyonAktif: promosyonAktif,
        receteKatsayi: receteKatsayi,
        lotAciklama: lotAciklama,
        hacim: hacim,
        evrakKontrolAktif: evrakKontrolAktif,
        netAlisFiyat: netAlisFiyat,
        lastUpdated: lastUpdated,
      );
}
