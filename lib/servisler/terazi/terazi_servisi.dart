// lib/servisler/terazi/terazi_servisi.dart
//
// Terazi servisi (tekil) — etiketli ve canlı terazinin tek giriş noktası.
//
//  • baslat()        : açılışta ayarları yükler, etiket barkod biçimini
//                      uygular; canlı terazi açıksa arka planda bağlanır.
//  • durum           : ValueNotifier — bağlantı durumu + son tartım. Kasa
//                      penceresi bunu dinler.
//  • kabulEdildi(kg) : kasiyer canlı ağırlığı sepete ekledi → sıfıra dönüş
//                      kilidi (terazi boşalmadan aynı tartım tekrar alınmaz).
//
// Sağlamlık: bağlantı koparsa 5 sn'de bir yeniden dener; [zamanAsimiMs]
// boyunca veri gelmezse "cevap yok" → kasa elle girişe düşer. Hiçbir hata
// kasayı durdurmaz (BuildContext almaz, istisna fırlatmaz — durum döner).
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../cekirdek/terazi/etiket_barkod_bicimi.dart';
import '../../cekirdek/terazi/tartim_degerlendirici.dart';
import '../../cekirdek/terazi/terazi_protokolleri.dart';
import '../log_servisi.dart';
import 'baglanti/terazi_baglantisi.dart';
import 'terazi_ayarlari.dart';

enum TeraziBaglantiDurumu { kapali, baglaniyor, bagli, cevapYok, hata }

@immutable
class TeraziAnlikDurum {
  final TeraziBaglantiDurumu baglanti;
  final TartimDurumu tartim;
  final String? mesaj;

  const TeraziAnlikDurum({
    required this.baglanti,
    this.tartim = TartimDurumu.bos,
    this.mesaj,
  });

  /// Kasada canlı ağırlık kullanılabilir mi (bağlı ve veri geliyor).
  bool get veriVar => baglanti == TeraziBaglantiDurumu.bagli;

  static const kapali = TeraziAnlikDurum(baglanti: TeraziBaglantiDurumu.kapali);
}

class TeraziServisi {
  static final TeraziServisi _i = TeraziServisi._();
  factory TeraziServisi() => _i;
  TeraziServisi._();

  TeraziAyarlari _ayar = const TeraziAyarlari();
  TeraziAyarlari get ayar => _ayar;

  final ValueNotifier<TeraziAnlikDurum> durum = ValueNotifier(
    TeraziAnlikDurum.kapali,
  );

  /// Son ham çerçeveler (en yeni sonda) — ayar ekranında görünür.
  final ValueNotifier<List<String>> hamGunluk = ValueNotifier(const []);
  static const int gunlukBoyu = 60;

  TeraziBaglantisi? _baglanti;
  StreamSubscription<List<int>>? _abone;
  TeraziCozucu? _cozucu;
  TartimDegerlendirici _degerlendirici = TartimDegerlendirici();
  Timer? _sorgu, _bekci, _yenidenDene;
  DateTime _sonVeri = DateTime.fromMillisecondsSinceEpoch(0);
  int _nesil = 0; // eski bağlantının geç gelen olaylarını yok saymak için
  bool _basladi = false;
  String? _sonHata;

  /// Uygulama açılışı (ana.dart). Tekrar çağrılırsa bir şey yapmaz.
  Future<void> baslat() async {
    if (_basladi) return;
    _basladi = true;
    _ayar = await TeraziAyarDeposu.yukle();
    EtiketBarkodBicimi.aktif = _ayar.etiket;
    if (_ayar.canliAcik) unawaited(_baglan());
  }

  /// Ayar ekranı "Kaydet": kaydeder, etiket biçimini uygular, canlı
  /// bağlantıyı yeni ayarla yeniden kurar. Denetim hatası → metin döner.
  Future<String?> ayarlariKaydet(TeraziAyarlari yeni) async {
    final hata = yeni.denetle();
    if (hata != null) return hata;
    await TeraziAyarDeposu.kaydet(yeni);
    _ayar = yeni;
    _basladi = true;
    EtiketBarkodBicimi.aktif = yeni.etiket;
    await _kes();
    if (yeni.canliAcik) {
      await _baglan();
    } else {
      _durumYaz(TeraziAnlikDurum.kapali);
    }
    return null;
  }

  /// Elle yeniden bağlan (ayar ekranındaki düğme).
  Future<void> yenidenBaglan() async {
    await _kes();
    if (_ayar.canliAcik) await _baglan();
  }

  /// Kasiyer canlı ağırlığı sepete ekledi → terazi boşalana kadar kilit.
  void kabulEdildi(double kg) {
    _degerlendirici.kabulEdildi(kg);
    final d = durum.value;
    _durumYaz(
      TeraziAnlikDurum(
        baglanti: d.baglanti,
        tartim: TartimDurumu(
          kg: d.tartim.kg,
          sabit: d.tartim.sabit,
          kilitli: true,
          kabulEdilebilir: false,
          neden: 'Önce teraziyi boşaltın',
        ),
        mesaj: d.mesaj,
      ),
    );
  }

  /// Uygulama kapanırken / testlerde.
  Future<void> durdur() async {
    await _kes();
    _durumYaz(TeraziAnlikDurum.kapali);
  }

  // ── iç ──

  void _durumYaz(TeraziAnlikDurum d) {
    if (durum.value != d) durum.value = d;
  }

  Future<void> _baglan() async {
    final nesil = ++_nesil;
    _yenidenDene?.cancel();
    _durumYaz(
      const TeraziAnlikDurum(baglanti: TeraziBaglantiDurumu.baglaniyor),
    );
    _cozucu = TeraziCozucu(_ayar.protokol);
    _degerlendirici = TartimDegerlendirici(
      minKg: _ayar.minKg,
      kapasiteKg: _ayar.kapasiteKg,
    );
    try {
      final b = teraziBaglantisiOlustur(_ayar);
      _baglanti = b;
      await b.ac();
      if (nesil != _nesil) {
        await b.kapat();
        return;
      }
      _sonVeri = DateTime.now();
      _abone = b.veri.listen(
        (d) => _veriGeldi(nesil, d),
        onError: (Object e) => _koptu(nesil, e),
      );
      if (_ayar.mod == TeraziCalismaModu.sorgu) {
        final komut = _ayar.protokol.sorguKomutu;
        _sorgu = Timer.periodic(Duration(milliseconds: _ayar.sorguAraligiMs), (
          _,
        ) {
          b.yaz(komut).catchError((Object e) => _koptu(nesil, e));
        });
      }
      _bekci = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _bekciKontrol(nesil),
      );
      _durumYaz(
        TeraziAnlikDurum(
          baglanti: TeraziBaglantiDurumu.cevapYok,
          mesaj: '${b.ad} açıldı, veri bekleniyor',
        ),
      );
    } catch (e) {
      await _koptu(nesil, e);
    }
  }

  void _veriGeldi(int nesil, List<int> d) {
    if (nesil != _nesil) return;
    _gunlugeYaz(d);
    final c = _cozucu!.besle(d);
    if (c.gonderilecek.isNotEmpty) {
      _baglanti?.yaz(c.gonderilecek).catchError((Object e) => _koptu(nesil, e));
    }
    if (c.okumalar.isEmpty) return;
    _sonVeri = DateTime.now();
    _sonHata = null;
    var t = durum.value.tartim;
    for (final o in c.okumalar) {
      t = _degerlendirici.ekle(o);
    }
    _durumYaz(
      TeraziAnlikDurum(baglanti: TeraziBaglantiDurumu.bagli, tartim: t),
    );
  }

  void _bekciKontrol(int nesil) {
    if (nesil != _nesil) return;
    final gecen = DateTime.now().difference(_sonVeri).inMilliseconds;
    if (gecen > _ayar.zamanAsimiMs &&
        durum.value.baglanti != TeraziBaglantiDurumu.cevapYok) {
      _durumYaz(
        const TeraziAnlikDurum(
          baglanti: TeraziBaglantiDurumu.cevapYok,
          mesaj: 'Terazi cevap vermiyor — ayarları (hız, protokol, mod) kontrol edin',
        ),
      );
    }
  }

  Future<void> _koptu(int nesil, Object e) async {
    if (nesil != _nesil) return;
    final mesaj = e is TeraziBaglantiHatasi ? e.mesaj : 'Terazi hatası: $e';
    // Terazi gün boyu takılı değilse 5 sn'de bir aynı hata günlüğü doldurmasın.
    if (mesaj != _sonHata) {
      _sonHata = mesaj;
      LogServisi().uyari('Terazi: $mesaj');
    }
    await _kes(nesilArtir: false);
    _durumYaz(
      TeraziAnlikDurum(baglanti: TeraziBaglantiDurumu.hata, mesaj: mesaj),
    );
    if (_ayar.canliAcik) {
      _yenidenDene = Timer(const Duration(seconds: 5), () {
        if (nesil == _nesil && _ayar.canliAcik) _baglan();
      });
    }
  }

  Future<void> _kes({bool nesilArtir = true}) async {
    if (nesilArtir) _nesil++;
    _sorgu?.cancel();
    _bekci?.cancel();
    _yenidenDene?.cancel();
    _sorgu = _bekci = _yenidenDene = null;
    await _abone?.cancel();
    _abone = null;
    final b = _baglanti;
    _baglanti = null;
    if (b != null) {
      try {
        await b.kapat();
      } catch (_) {
        /* kapanırken hata önemsiz */
      }
    }
  }

  void _gunlugeYaz(List<int> d) {
    final hex = d.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    final yazi = String.fromCharCodes(
      d.map((b) => b >= 0x20 && b < 0x7F ? b : 0x2E),
    );
    final l = [...hamGunluk.value, '$yazi   [$hex]'];
    hamGunluk.value = l.length > gunlukBoyu
        ? l.sublist(l.length - gunlukBoyu)
        : l;
  }

  /// Widget testleri: bağlanmadan ayar ver (durum elle beslenir).
  @visibleForTesting
  set testIcinAyar(TeraziAyarlari a) => _ayar = a;

  @visibleForTesting
  void testIcinSifirla() {
    _basladi = false;
    _ayar = const TeraziAyarlari();
    EtiketBarkodBicimi.aktif = EtiketBarkodBicimi.varsayilan;
    hamGunluk.value = const [];
    durum.value = TeraziAnlikDurum.kapali;
  }
}
