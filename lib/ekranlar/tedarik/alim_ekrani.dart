// lib/ekranlar/tedarik/alim_ekrani.dart
// Performans düzeltmeleri:
//  - tumunuGetir() kaldırıldı, _tumUrunler yok
//  - _ara(): 300ms debounce + _depo.ara() DB sorgusu
//  - Timer dispose eklendi
//  - setState batching iyileştirildi
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../depolar/urun_deposu.dart';
import '../../depolar/cari_deposu.dart';
import '../../depolar/banka_hesap_deposu.dart';
import '../../modeller/urun_model.dart';
import '../../modeller/cari_model.dart';
import '../../modeller/banka_hesap_model.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../servisler/barkod_servisi.dart';
import '../../cekirdek/utils/terazi_yardimci.dart';
import '../../widgetlar/terazi/terazi_al_dugmesi.dart';
import '../../servisler/alim_islem_servisi.dart';
import '../../uygulama/tema/uygulama_temasi.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';
import '../../servisler/auth_servisi.dart';
import '../../cekirdek/utils/para_utils.dart';
import '../../servisler/log_servisi.dart';
import '../../widgetlar/ortak/cari_sec_dialog.dart';

part 'alim_ekrani_gorunum.dart';

class _AlimKalem {
  UrunModel urun;
  double miktar;
  double alisFiyat;
  late final TextEditingController miktarCtrl;
  late final TextEditingController fiyatCtrl;
  // 🔴 Derin denetimde bulundu (P2, kullanıcı onayıyla): lot_takibi
  // açık ürünlerde alım anında lot_seri hiç oluşturulmuyordu — ikisi de
  // OPSİYONEL, boş bırakılırsa davranış eskisi gibi kalır.
  late final TextEditingController lotNoCtrl;
  late final TextEditingController sktCtrl;

  _AlimKalem({required this.urun, required this.miktar, required this.alisFiyat}) {
    miktarCtrl = TextEditingController(text: miktarMetni(miktar));
    fiyatCtrl  = TextEditingController(text: alisFiyat.toStringAsFixed(2).replaceAll('.', ','));
    lotNoCtrl  = TextEditingController();
    sktCtrl    = TextEditingController();
  }
  static String miktarMetni(double m) =>
      m % 1 == 0 ? m.toStringAsFixed(0) : m.toStringAsFixed(3);

  void dispose() {
    miktarCtrl.dispose();
    fiyatCtrl.dispose();
    lotNoCtrl.dispose();
    sktCtrl.dispose();
  }
  /// KDV hariç tutar (miktar × birim alış fiyatı).
  double get toplamTutar => ParaUtils.yuvarla(miktar * alisFiyat);
  double get kdvOran => urun.alisKdvOran;
  double get kdvTutar =>
      ParaUtils.yuvarla(miktar * alisFiyat * kdvOran / 100);

  /// KDV dahil tutar — tedarikçiye ödenecek/borçlanılacak miktar.
  double get kdvDahilTutar => ParaUtils.yuvarla(toplamTutar + kdvTutar);
}

class AlimEkrani extends ConsumerStatefulWidget {
  final CariModel? tedarikci;
  final List<Map<String, dynamic>>? baslangicKalemler; // sepetten/siparişten gelen kalemler
  final int? mevcutSiparisId; // dolu ise: yeni fiş açmak yerine bu bekleyen siparişi teslim alıyoruz
  const AlimEkrani({super.key, this.tedarikci, this.baslangicKalemler, this.mevcutSiparisId});
  @override
  ConsumerState<AlimEkrani> createState() => _AlimEkraniState();
}

// Kamera: yalnız "Barkod Tara" penceresi (BarkodTaramaDialog — zoom, köşe
// çerçevesi, yaşam döngüsü). Eski satır içi kamera paneli 2026-11-24'te kaldırıldı.
class _AlimEkraniState extends ConsumerState<AlimEkrani> {

  final _urunDepo  = UrunDeposu();
  final _barkodSrv = BarkodServisi();

  final List<_AlimKalem> _kalemler       = [];
  List<UrunModel>  _aramaSonuclari = [];
  CariModel?       _tedarikci;
  List<CariModel>  _tedarikciListesi = [];
  bool   _isleniyor    = false;
  String _odemeYontemi = 'Nakit';
  int    _aramaId      = 0;

  // Havale seçilince gerçek para çıkışının hangi hesaptan yapılacağı.
  List<BankaHesapModel> _bankaHesaplari = [];
  BankaHesapModel?      _secilenHesap;

  final _araCtrl    = TextEditingController();
  Timer? _aramaDebounce;

  @override
  void initState() {
    super.initState();
    _tedarikci = widget.tedarikci;
    _tedarikciListesiYukle();
    _bankaHesaplariYukle();
    // Hızlı satıştan gelen kalemler
    if (widget.baslangicKalemler != null) {
      _baslangicKalemYukle();
    }
    _araCtrl.addListener(_aramaChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // AlimNotifier hazır
    });
  }

  @override
  void dispose() {
    for (final k in _kalemler) {
      k.dispose();
    }
    _aramaDebounce?.cancel();
    _araCtrl.dispose();
    super.dispose();
  }

  void _aramaChanged() {
    _aramaDebounce?.cancel();
    final q = _araCtrl.text.trim();
    if (q.isEmpty) {
      if (mounted) { _aramaSonuclari = []; setState(() {}); }
      return;
    }
    if (q.length < 2) return;
    _aramaDebounce = Timer(const Duration(milliseconds: 300), () => _ara(q));
  }

  Future<void> _ara(String q) async {
    final aramaId = ++_aramaId;
    try {
      final sonuclar = await _urunDepo.ara(q, limit: 12);
      if (!mounted || aramaId != _aramaId) return;
      _aramaSonuclari = sonuclar;
      if (mounted) setState(() {});
    } catch (e, st) {
      // Kozmetik: arama listesi boş kalır, kullanıcı tekrar yazabilir —
      // ama hata artık görünmez değil (CLAUDE.md §5.7).
      LogServisi().uyari('Alım ürün araması başarısız', hata: e, yigin: st);
    }
  }

  Future<void> _baslangicKalemYukle() async {
    final urunDepo = UrunDeposu();
    for (final k in widget.baslangicKalemler!) {
      final urunId = k['urunId'] as int?;
      if (urunId == null) continue;
      final urun = await urunDepo.idileGetir(urunId);
      if (urun == null) continue;
      // 🔴 Derin analizde bulundu: bu ekrana 'alisFiyat' anahtarıyla kalem
      // gönderen çağıranlar (hızlı satış sepeti, sipariş teslim alma) vardı
      // ama burada HİÇ okunmuyordu — her zaman ürünün GÜNCEL alış fiyatı
      // kullanılıyordu, sipariş/sepetteki anlaşılan fiyat sessizce yok
      // sayılıyordu.
      final alisF = (k['alisFiyat'] as num?)?.toDouble() ??
          (urun.alisFiyat > 0 ? urun.alisFiyat : urun.satisFiyati);
      if (mounted) {
        setState(() {
        _kalemler.add(_AlimKalem(
          urun: urun,
          miktar: (k['miktar'] as num?)?.toDouble() ?? 1,
          alisFiyat: alisF,
        ));
      });
      }
    }
  }

  Future<void> _tedarikciListesiYukle() async {
    try {  
      final list = await CariDeposu().tumunuGetir();
      if (mounted) {
        setState(() {
        _tedarikciListesi = list.where((c) =>
          c.cariTipi.contains('edarik') ||
          c.cariTipi.contains('upplier')
        ).toList();
      });
      }
        } catch (e) {
      if (kDebugMode) if (mounted) debugPrint('Hata: $e');
    }
  }

  Future<void> _bankaHesaplariYukle() async {
    try {
      final hesaplar = await BankaHesapDeposu().tumunuGetir();
      if (mounted) {
        setState(() {
        _bankaHesaplari = hesaplar;
        if (hesaplar.isNotEmpty) _secilenHesap = hesaplar.first;
      });
      }
    } catch (e, st) {
      LogServisi().hata('Banka hesapları yüklenemedi', hata: e, yigin: st);
    }
  }

  Future<void> _tedarikciSec() async {
    // 49+ tedarikçi düz listede kaydırarak seçiliyordu (yanlış kişi seçme
    // riski): arama kutulu ORTAK cari seçim diyaloğu (CLAUDE.md §4.7).
    final sec = await showDialog<CariModel>(
      context: context,
      builder: (ctx) => CariSecDialog(
        cariler: _tedarikciListesi,
        baslik: 'Tedarikçi Seç',
        baslikIkonu: null,
        aramaIpucu: 'Tedarikçi ara...',
        kayitsizSecenegi: false,
        bosListeMesaji: 'Tedarikçi bulunamadı\nCari menüsünden ekleyebilirsiniz.',
        eslesmeYokMesaji: 'Eşleşen tedarikçi yok',
        vurguRengi: TsRenk.vurguTurkuaz,
        yukseklik: 400,
      ),
    );
    if (sec != null && mounted) setState(() => _tedarikci = sec);
  }

  Future<void> _barkodOku() async {
    try {
      final barkod = await _barkodSrv.barkodTara(context);
      if (barkod == null || !mounted) return;
      await _barkodIsleme(barkod);
        } catch (e) {
      if (kDebugMode) if (mounted) debugPrint('Hata: $e');
    }
  }

  Future<void> _barkodIsleme(String barkod) async {
    if (!mounted) return;

    // GS1-TR tartım kontrolü
    // Ürün kodu "00123" / "123" — satış ve iade ile AYNI kural.
    final tartim = BarkodServisi.tartimBarkodCoz(barkod);
    if (tartim != null) {
      final urun = await _urunDepo.teraziUrunuGetir(tartim.urunKodu);
      if (!mounted) return;
      if (urun != null) {
        // KG → 0,450; GRAM → 450. Birim ağırlık değilse kg eklenir ama
        // kullanıcı uyarılır (alım listesinde miktar düzeltilebilir).
        // Fiyatlı etikette ağırlık = etiket tutarı ÷ ürünün kg satış fiyatı.
        final gram = tartim.gramHesapla(urun.indirimliFiyat);
        if (gram == null) {
          BildirimServisi.hata(context,
              '${urun.urunAdi}: satış fiyatı yok — fiyatlı etiketten ağırlık hesaplanamadı');
          return;
        }
        final miktar = teraziMiktari(urun.birimAdi, gram);
        _urunEkle(urun, miktar: miktar ?? miktarYuvarla(gram / 1000.0));
        if (miktar == null) {
          BildirimServisi.uyari(context,
              '${urun.urunAdi}: birimi "${urun.birimAdi}" ama terazi '
              '${(gram / 1000.0).toStringAsFixed(3)} kg diyor — miktarı kontrol edin');
        }
        return;
      }
    }

    final urun = await _urunDepo.barkodlaGetir(barkod);
    if (!mounted) return;
    if (urun != null && mounted) {
      // Zaten listede varsa artır ve bilgi ver
      final mevcutIdx = _kalemler.indexWhere((k) => k.urun.id == urun.id);
      _urunEkle(urun);
      if (mevcutIdx >= 0 && mounted) {
        BildirimServisi.bilgi(context, '${urun.urunAdi} → ${_kalemler[mevcutIdx].miktar.toStringAsFixed(1)} adet');
      }
    } else {
      await _ara(barkod);
      if (mounted) { _araCtrl.text = barkod; setState(() {}); }
    }
  }

  void _urunEkle(UrunModel urun, {double miktar = 1}) {
    if (!mounted) return;
    setState(() {
      final idx = _kalemler.indexWhere((k) => k.urun.id == urun.id);
      if (idx != -1) {
        final k = _kalemler[idx];
        k.miktar = miktarYuvarla(k.miktar + miktar);
        // 🔴 DÜZELTME (2026-11-26): kutu güncellenmiyordu — ekranda "1",
        // kaydedilen 2 oluyordu.
        k.miktarCtrl.text = _AlimKalem.miktarMetni(k.miktar);
      } else {
        _kalemler.add(_AlimKalem(
            urun: urun,
            miktar: miktar,
            alisFiyat: urun.alisFiyat));
      }
      _araCtrl.clear();
      _aramaSonuclari = [];
    });
  }

  double get _araToplam =>
      ParaUtils.yuvarla(_kalemler.fold(0.0, (s, k) => s + k.toplamTutar));
  double get _kdvToplam =>
      ParaUtils.yuvarla(_kalemler.fold(0.0, (s, k) => s + k.kdvTutar));

  /// KDV DAHİL genel toplam (cari borç / kasa çıkışı bu tutardır).
  double get _genelToplam => ParaUtils.yuvarla(_araToplam + _kdvToplam);

  Future<void> _alimKaydet() async {
    if (_isleniyor) return; // çift dokunuş: ilk await'ten ÖNCE (CLAUDE.md 5.6)
    if (_kalemler.isEmpty) {
      BildirimServisi.uyari(context, 'Kalem eklenmemiş');
      return;
    }
    // 🔴 DÜZELTME (market denetimi 2026-11-28): miktar/fiyat kutusu
    // boşaltılınca kalem ESKİ değeriyle (ekranda görünmeyen) kaydediliyordu
    // (onChanged yalnız >0 değeri alıyor). Kaydetmeden önce kutudaki değer
    // esas alınır; okunamıyorsa kayıt yapılmaz.
    for (final k in _kalemler) {
      final m = ParaUtils.sayiCoz(k.miktarCtrl.text);
      if (m == null || m <= 0) {
        BildirimServisi.uyari(
            context, '${k.urun.urunAdi}: geçerli bir miktar girin');
        return;
      }
      final f = ParaUtils.sayiCoz(k.fiyatCtrl.text);
      if (f == null || f < 0) {
        BildirimServisi.uyari(
            context, '${k.urun.urunAdi}: geçerli bir alış fiyatı girin');
        return;
      }
      k.miktar = m;
      k.alisFiyat = f;
    }
    if (_odemeYontemi == 'Havale' && _secilenHesap == null) {
      BildirimServisi.uyari(context, 'Havale için önce bir banka hesabı seçin');
      return;
    }
    if (_tedarikci == null) {
      // 🔴 Derin analizde bulundu: 'tedarikci_siparisler.cari_id' şemada
      // NOT NULL — ama bu ekran tedarikçi seçilmeden de kayıt yapmaya
      // İZİN VERİYORDU (aciklama'daki "Manuel" varsayılanı bunu ima
      // ediyordu). Sonuç: tedarikçisiz bir alım kaydetmeye çalışıldığında
      // ham bir SQL "NOT NULL constraint failed" hatasıyla çöküyordu.
      BildirimServisi.uyari(context, 'Alım için önce bir tedarikçi seçin');
      return;
    }
    if (!mounted) return;
    _isleniyor = true;
    if (mounted) setState(() {});
    try {
      final kullanici = AuthServisi().aktifKullanici;

      // Tüm transaction + bulut senkron mantığı artık
      // AlimIslemServisi.alimKaydet'te — bkz. o metodun doc yorumu,
      // davranış birebir korundu (fiş + kalemler + stok + kasa/banka +
      // cari TEK transaction içinde).
      await AlimIslemServisi().alimKaydet(
        mevcutSiparisId: widget.mevcutSiparisId,
        kalemler: _kalemler
            .map((k) => AlimKalemGirdi(
                urunId: k.urun.id!,
                miktar: k.miktar,
                alisFiyat: k.alisFiyat,
                kdvOran: k.kdvOran,
                lotNo: k.urun.lotTakibi && k.lotNoCtrl.text.trim().isNotEmpty
                    ? k.lotNoCtrl.text.trim()
                    : null,
                skt: k.urun.lotTakibi
                    ? DateTime.tryParse(k.sktCtrl.text.trim())
                    : null))
            .toList(),
        tedarikciId: _tedarikci?.id,
        tedarikciAdi: _tedarikci?.unvan,
        genelToplam: _genelToplam,
        odemeYontemi: _odemeYontemi,
        bankaHesapId: _secilenHesap?.id,
        kullaniciId: kullanici?.id,
        kullaniciAdi: kullanici?.adSoyad,
      );

      if (mounted) {
        BildirimServisi.tamam(context, 'Mal alımı kaydedildi',
            altMesaj: '${_kalemler.length} kalem stoka eklendi');
        for (final k in _kalemler) {
          k.dispose();
        }
        _kalemler.clear();
        _aramaSonuclari = [];
        if (mounted) setState(() {});
      }
    } catch (e) {
      if (mounted) BildirimServisi.hata(context, 'Alım hatası: $e');
    } finally {
      _isleniyor = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TsRenk.arkaplan(context),
      appBar: TsAppBar(
        baslikWidget: Text(_tedarikci != null
            ? (widget.mevcutSiparisId != null ? 'Teslim Al: ${_tedarikci!.unvan}' : 'Alım: ${_tedarikci!.unvan}')
            : 'Mal Alımı'),
      ),
      body: Column(children: [
        _aramaKutusu(),
        if (_aramaSonuclari.isNotEmpty) _aramaSonuclariListesi(),
        Expanded(
          child: _kalemler.isEmpty
              ? Center(
                  child: Text('Ürün ekleyin',
                      style: TextStyle(color: context.textSecondary)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: _kalemler.length,
                  itemBuilder: (_, i) => _kalemKarti(_kalemler[i], i),
                ),
        ),
        if (_kalemler.isNotEmpty) _altPanel(),
      ]),
    );
  }
}
