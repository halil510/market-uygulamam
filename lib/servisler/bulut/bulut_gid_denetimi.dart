// lib/servisler/bulut/bulut_gid_denetimi.dart
//
// Çekim imlecinden BAĞIMSIZ kayıp-satır güvenlik ağı (2026-11-29).
//
// Neden: 10 Ekim toplu Excel yüklemesinden 80 "İlk Stok" satırı masaüstüne hiç
// inmedi; stok yanlış hesaplandı (-1 yerine 423). Delta çekim (imleç) bir satırı
// bir kez kaçırırsa — nedeni ne olursa olsun (geç gelen satır, ebeveyn çözülemedi,
// yetim atlama) — o satır bir daha hiç aranmıyordu ve kimse fark etmiyordu.
//
// Ne yapar: bulutta CANLI olup yerelde HİÇ bulunmayan global_id'leri (küme farkı)
// bulur; varsa o tablonun çekim imlecini sıfırlatır (sonraki çekim tabloyu baştan
// indirir — normal boru hattı: FK eşleme, çakışma koruması, mutabakat). Satır
// doğrudan YAZILMAZ.
//
// Döngü koruması: sıfırlamadan sonra hâlâ eksik kalan satırlar (yetim, devir,
// arşiv, bulutta silinmiş…) "kalıcı" işaretlenir ve bir daha tabloyu sıfırlatmaz.
import 'package:shared_preferences/shared_preferences.dart';

/// Tek tablo için karar.
class GidKarari {
  /// Bu turda imleci sıfırlanacak mı.
  final bool sifirla;

  /// Sıfırlamadan sonra hâlâ eksik kalıp kalıcı sayılan kimlikler (kümülatif DEĞİL, yeni eklenenler).
  final Set<String> yeniKalici;

  /// Bir sonraki denetimde karşılaştırılmak üzere saklanacak "sıfırlama sırasında eksik olanlar".
  final Set<String> saklanacakEksik;

  const GidKarari(this.sifirla, this.yeniKalici, this.saklanacakEksik);
}

class BulutGidDenetimi {
  /// Denetlenen tablolar: stok ve bakiyelerin türetildiği hareket tabloları,
  /// satış/iade başlık-kalem çiftleri, ürün ve fiyat geçmişi.
  static const tablolar = <String>[
    'stok_hareket',
    'cari_hareket',
    'kasa_hareketleri',
    'banka_hareketler',
    'satislar',
    'satis_kalem',
    'iade',
    'iade_kalem',
    'urunler',
    'fiyat_gecmis',
  ];

  /// Denetim en sık bu aralıkta çalışır (her çekimde 26 bin kimlik indirmemek için).
  static const aralik = Duration(hours: 6);

  /// Saf karar: bulutta canlı − yerelde var olan − kalıcı sayılanlar.
  static Set<String> eksik(
          Set<String> bulut, Set<String> yerel, Set<String> kalici) =>
      bulut.difference(yerel).difference(kalici);

  /// [eksikSimdi]: şu an eksik olanlar. [oncekiEksik]: bir önceki sıfırlamanın
  /// yapıldığı denetimde eksik olanlar (yoksa boş).
  static GidKarari karar(Set<String> eksikSimdi, Set<String> oncekiEksik) {
    if (eksikSimdi.isEmpty) {
      return const GidKarari(false, <String>{}, <String>{});
    }
    // Sıfırlamadan sonra hâlâ eksik → inmeyecek satırlar (kalıcı).
    final kalici = eksikSimdi.intersection(oncekiEksik);
    // Daha önce görülmemiş eksikler → bir kez daha sıfırla.
    final yeni = eksikSimdi.difference(oncekiEksik);
    if (yeni.isEmpty) {
      return GidKarari(false, kalici, <String>{});
    }
    return GidKarari(true, kalici, yeni);
  }

  static String _kOnceki(String t) => 'mp_gidden_onceki_$t';
  static String _kKalici(String t) => 'mp_gidden_kalici_$t';
  static const _kSon = 'mp_gidden_son';

  /// Tüm tablolar için denetimi çalıştırır. IO enjekte edilir (test için).
  ///
  /// [bulutGidleri]: tablonun bulutta CANLI kimlikleri.
  /// [yerelGidleri]: tablonun yerelde TÜM kimlikleri (silinmişler dahil).
  /// [imleciSifirla]: tablonun çekim imlecini siler.
  /// Dönen: sıfırlanan tabloların `tablo → eksik sayısı` haritası.
  static Future<Map<String, int>> calistir({
    required Future<Set<String>> Function(String tablo) bulutGidleri,
    required Future<Set<String>> Function(String tablo) yerelGidleri,
    required Future<void> Function(String tablo) imleciSifirla,
    void Function(String)? log,
    DateTime? simdi,
    bool zorla = false,
  }) async {
    final p = await SharedPreferences.getInstance();
    final an = simdi ?? DateTime.now();
    final son = p.getInt(_kSon);
    if (!zorla &&
        son != null &&
        an.millisecondsSinceEpoch - son < aralik.inMilliseconds) {
      return const {};
    }
    final sifirlananlar = <String, int>{};
    var hepsiTamam = true;
    for (final t in tablolar) {
      try {
        final bulut = await bulutGidleri(t);
        final yerel = await yerelGidleri(t);
        final kalici = (p.getStringList(_kKalici(t)) ?? const <String>[]).toSet();
        final onceki = (p.getStringList(_kOnceki(t)) ?? const <String>[]).toSet();
        final e = eksik(bulut, yerel, kalici);
        final k = karar(e, onceki);
        if (k.yeniKalici.isNotEmpty) {
          kalici.addAll(k.yeniKalici);
          await p.setStringList(_kKalici(t), kalici.toList());
          log?.call('⚠️ Gid denetimi $t: ${k.yeniKalici.length} satır '
              'sıfırlamadan sonra da inmedi — kalıcı fark olarak işaretlendi');
        }
        if (k.sifirla) {
          await p.setStringList(_kOnceki(t), k.saklanacakEksik.toList());
          await imleciSifirla(t);
          sifirlananlar[t] = k.saklanacakEksik.length;
          log?.call('🔧 Gid denetimi $t: bulutta olup yerelde olmayan '
              '${k.saklanacakEksik.length} satır — çekim imleci sıfırlandı');
        } else {
          await p.remove(_kOnceki(t));
        }
      } catch (err) {
        hepsiTamam = false;
        log?.call('⚠️ Gid denetimi $t atlandı: $err');
      }
    }
    // Yalnız tüm tablolar denetlendiyse aralık sayacı ilerler (hata → yakında tekrar).
    if (hepsiTamam) await p.setInt(_kSon, an.millisecondsSinceEpoch);
    return sifirlananlar;
  }
}
