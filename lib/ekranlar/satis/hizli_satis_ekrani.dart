// lib/ekranlar/satis/hizli_satis_ekrani.dart  (Riverpod v2.2)
//
// DEĞIŞIKLIKLER:
//   - StatefulWidget → ConsumerStatefulWidget
//   - Consumer<HizliSatisNotifier> → ref.watch(sepetProvider)
//   - context.read<HizliSatisNotifier>() → ref.read(sepetProvider.notifier)
//   - Tüm "final n = context.read<HizliSatisNotifier>()" → ref.read(sepetProvider.notifier)
//   - Otomatik yazdırma kaldırıldı, manuel yazdırma ikonu appBar'a eklendi.
//   - Kamera controller'ı BarkodServisi.tarayiciOlustur() ile oluşturulur
//     (format kısıtlaması + çözünürlük ayarı tek merkezde).

import '../../cekirdek/utils/denetleyici_birak.dart';
import '../../uygulama/masaustu/masaustu_yan_menu.dart';
import '../../widgetlar/masaustu/ekran_ustte.dart';
import 'package:flutter/foundation.dart';
import '../../saglayicilar/riverpod/cari_provider.dart';
import 'package:intl/intl.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import '../cari/cari_liste_ekrani.dart';
import '../cari/cari_secim_baglami.dart';
import '../../uygulama/tema/uygulama_temasi.dart';
import 'widgets/hizli_satis_arama_paneli.dart';
import 'widgets/hizli_tus_paneli.dart';
import 'hizli_tus_yonetim_ekrani.dart';
import 'para_ustu_ekrani.dart';
import 'widgets/hizli_satis_sepet_listesi.dart';
import 'masaustu/masaustu_hizli_satis_duzeni.dart';
import '../../widgetlar/ortak/iskonto_dialogu.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../modeller/urun_model.dart';
import '../../modeller/cari_model.dart';
import '../../modeller/satis_model.dart';
import '../../modeller/sepet_model.dart';
import '../../depolar/urun_deposu.dart';
import '../../depolar/cari_deposu.dart';
import '../../depolar/satis_deposu.dart';
import '../../servisler/auth_servisi.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../servisler/kamera_yasam_dongusu.dart';
import '../../servisler/onay_merkezi_servisi.dart';
import '../../servisler/satis_tamamlama_servisi.dart';
import '../../servisler/faturalandirma_servisi.dart';
import '../../servisler/yazdirma_servisi.dart';
import '../../saglayicilar/riverpod/sepet_provider.dart';
import '../../saglayicilar/riverpod/guncellenen_fis_provider.dart';
import '../../saglayicilar/riverpod/dashboard_provider.dart';
import '../../cekirdek/utils/para_utils.dart';
import '../../cekirdek/utils/nakit_alinti.dart';
import '../../cekirdek/utils/terazi_yardimci.dart';
import '../../servisler/terazi/terazi_servisi.dart';
import '../../widgetlar/terazi/canli_tartim_seridi.dart';
import '../../cekirdek/utils/hata_utils.dart';
import 'bekleyen_fisler_ekrani.dart';
import 'widgets/satis_alt_panel.dart';
import 'widgets/kamera_paneli.dart';
import 'coklu_odeme_ekrani.dart';
import 'plu_ekrani.dart';
import '../../servisler/aktif_sube_servisi.dart';
import '../../servisler/barkod_servisi.dart';
import '../../widgetlar/ortak/musteri_secim_paneli.dart';
import '../../widgetlar/ortak/donanim_barkod_dinleyici.dart';
import '../../widgetlar/ortak/kredi_limiti_onay_dialog.dart';
import '../../servisler/log_servisi.dart';

part 'hizli_satis_ekrani_barkod.dart';
part 'hizli_satis_ekrani_odeme.dart';
part 'hizli_satis_ekrani_widgets.dart';
part 'hizli_satis_ekrani_masaustu.dart';

class HizliSatisEkrani extends ConsumerStatefulWidget {
  const HizliSatisEkrani({super.key});

  @override
  ConsumerState<HizliSatisEkrani> createState() => _HizliSatisEkraniState();
}

class _HizliSatisEkraniState extends ConsumerState<HizliSatisEkrani>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {

  final _urunDepo  = UrunDeposu();
  final _cariDepo  = CariDeposu();
  final _satisDepo = SatisDeposu();
  final _satisTamamlamaServisi = SatisTamamlamaServisi();

  // ══════════════════════════════════════════════════════════════════════
  // 🆕 FİŞ GÜNCELLEME MODU
  //
  // null  → normal satış (yeni fiş kesilecek)
  // dolu  → fiş barkodu okutuldu, bu fişe EKLEME yapılıyor.
  //         "Tamamla"ya basılınca yeni fiş kesilmez; sadece sepetteki
  //         fişin kalemleri sepete YÜKLENİR; kasiyer düzeltme yapar
  //         veya ürün ekler. "Tamamla"da sepetin son hali fişin yeni
  //         içeriği olur (SatisDeposu.fisiGuncelle).
  // ══════════════════════════════════════════════════════════════════════
  // Mod sepetle aynı ömürdeki sağlayıcıda (#23 #24) — ekrandan çıkıp
  // dönünce kaybolmaz, sepet boşalınca kendiliğinden kapanır.
  SatisModel? get _guncellenenSatis => ref.read(guncellenenFisProvider);
  set _guncellenenSatis(SatisModel? s) =>
      ref.read(guncellenenFisProvider.notifier).ayarla(s);

  final _araCtrl  = TextEditingController();
  final _araFocus = FocusNode();
  late MobileScannerController _scanCtrl;
  late AnimationController _laserAnim;
  final AudioPlayer _player = AudioPlayer();
  Future<int>? _bekleyenSayiFuture;

  // ── Son satış bilgisi (manuel yazdırma için) ──
  SatisModel? _sonSatis;

  // Barkod kontrol
  final Queue<String> _barkodKuyrugu = Queue<String>();
  Timer? _barkodIslemeTimer;
  bool _barkodIsleniyor = false;
  bool _islemAktif  = false;
  bool _dialogAcik  = false;
  final _sepetScroll = ScrollController();
  String?  _sonIslenenBarkod;
  DateTime? _sonIslenenZaman;
  static const _ayniBarkodMinAralik = Duration(milliseconds: 800);
  bool  _scannerKilitli = false;
  Timer? _scannerKilitAcmaTimer;

  Timer? _araDebounce;
  // Windows: okutma/işlem sonrası odak arama kutusuna otomatik dönsün.
  Timer? _odakKoruTimer;
  int   _aramaId = 0;
  // Arama sonuçları artık local state — sepetProvider'a gerek yok
  List<UrunModel> _aramaSonuclari = [];
  bool _kameraAcik = false;
  bool _flash = false;
  // Geniş ekranda gömülü hızlı tuş panelini yeniden yüklemek için (düzenlemeden dönünce).
  int _hizliTusSurum = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Tek merkezden ayar: 9 market formatı, 1920×1080, normal hız.
    // (Önceden varsayılan ayarlarla açılıyordu → tüm formatlar taranıyordu.)
    _scanCtrl = BarkodServisi.tarayiciOlustur();
    _player.setPlayerMode(PlayerMode.lowLatency);
    _laserAnim = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _bekleyenSayiFuture = BekleyenFislerEkrani.bekleyenSayi();
    // Promosyonları yükle
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(aktifPromosyonlarProvider);
    });
    if (Platform.isWindows) {
      _odakKoruTimer = Timer.periodic(
          const Duration(milliseconds: 400), (_) => _odakKoru());
    }
  }

  /// Kasiyer her seferinde kutuya tıklamasın: bu ekran en üstteyse, bir işlem
  /// sürmüyorsa ve başka bir metin kutusu odakta değilse odağı arama
  /// kutusuna (barkod okutma alanı) geri verir.
  void _odakKoru() {
    if (!mounted || _islemAktif || _dialogAcik) return;
    if (!ekranUstte(context)) return;
    if (_araFocus.hasFocus) return;
    final odak = FocusManager.instance.primaryFocus;
    final ctx = odak?.context;
    if (ctx != null &&
        (ctx.widget is EditableText ||
            ctx.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return; // başka bir metin kutusunda yazılıyor (ör. miktar/not)
    }
    _araFocus.requestFocus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _araDebounce?.cancel();
    _odakKoruTimer?.cancel();
    _barkodIslemeTimer?.cancel();
    _scannerKilitAcmaTimer?.cancel();
    if (_kameraAcik) _scanDurdur();
    _scanCtrl.dispose();
    _player.dispose();
    _laserAnim.dispose();
    _araCtrl.dispose();
    _araFocus.dispose();
    _sepetScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    // Kamera izni henüz verilmediyse dokunma: izin diyaloğu da inactive /
    // resumed üretir — izin sorulurken stop() çağrısı başlatmayı yarıda keser,
    // reddedilince resumed'da start() izni yeniden sorar (diyalog döngüsü).
    // (mobile_scanner'ın önerdiği kalıp; bkz. kamera_yasam_dongusu.dart.)
    if (!_scanCtrl.value.hasCameraPermission) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_kameraAcik) _scanDurdur();
    } else if (state == AppLifecycleState.resumed) {
      if (_kameraAcik && !_islemAktif && !_dialogAcik) {
        _scanBaslat();
      }
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // BUILD
  // ════════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final sepet = ref.watch(sepetProvider);
    ref.watch(guncellenenFisProvider); // mod şeridi/sekme kilidi güncel kalsın

    // El terminali / USB okuyucu: arama kutusu odakta değilken de okutma
    // sepete ekler (bkz. DonanimBarkodDinleyici).
    return DonanimBarkodDinleyici(
      onBarkod: _barkodOkutIsle,
      child: Scaffold(
      backgroundColor: context.scaffoldBg,
      appBar: TsAppBar(
        baslikWidget: Text(_kameraAcik ? 'Barkod Okut' : 'Hızlı Satış'),
        aksiyonlar: [
          if (!sepet.bos) ...[
            _AppBarButon(
              icon: Icons.shopping_basket_outlined,
              renk: TsRenk.vurguTurkuaz,
              tooltip: 'Tedarikçi Alımı',
              onTap: _tedarikciyeAktar,
            ),
            _AppBarButon(
              icon: Icons.pause_circle_outlined,
              renk: TsRenk.uyari,
              tooltip: 'Askıya Al',
              onTap: _askiyaAl,
            ),
          ],
          FutureBuilder<int>(
            future: _bekleyenSayiFuture,
            builder: (_, snap) {
              final sayi = snap.data ?? 0;
              return Badge(
                label:          sayi > 0 ? Text(sayi.toString()) : null,
                isLabelVisible: sayi > 0,
                child: TsDokunmaIkon(
                  ikon: Icons.pause_circle_outline,
                  tooltip: 'Askıdaki Satışlar',
                  onTap: () async {
                    _islemBasladi();
                    // 🔴 Derin analizde bulundu: bu blokta birden fazla
                    // erken 'return' vardı ve hiçbiri try/finally ile
                    // korunmuyordu — akış sırasında (ör. idileGetir,
                    // SharedPreferences, jsonDecode) bir istisna oluşursa
                    // _islemBitti() hiç çağrılmadan fonksiyon sonlanır,
                    // _islemAktif kalıcı olarak true kalır ve TÜM satış
                    // ekranı (barkod okuma dahil) uygulama yeniden
                    // başlatılana kadar kilitlenirdi.
                    try {
                      final secilen = await showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                                top: Radius.circular(20))),
                        builder: (_) => const BekleyenFislerEkrani(),
                      );
                      if (!context.mounted || secilen == null) return;
                      if (sepet.kalemler.isNotEmpty) {
                        final onay = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            title: const Text('Dikkat'),
                            content: const Text(
                                'Mevcut sepette ürün var. Yüklemek için temizlenmeli. Devam edilsin mi?'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('İptal')),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: TsRenk.uyari),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Evet, Yükle'),
                              ),
                            ],
                          ),
                        );
                        if (onay != true) return;
                      }
                      ref.read(sepetProvider.notifier).temizle();
                      // Askıya alınırken saklanan müşteri de geri gelsin
                      // (önceden kayboluyordu: bayi sepeti perakendeye
                      // dönüyor, veresiye yazılamıyordu). Kalemlerden ÖNCE
                      // seçilir ki fiyatlar bayi listesine göre yorumlansın.
                      final askiCari = secilen.cari;
                      final askiCariId = askiCari is Map ? askiCari['id'] as int? : null;
                      if (askiCariId != null) {
                        final cari = await _cariDepo.idileGetir(askiCariId);
                        if (cari != null) {
                          ref.read(sepetProvider.notifier).musteriSec(cari);
                        }
                      }
                      // Market denetimi 2026-11-28: fiş önceden ürünler sepete
                      // eklenmeden SİLİNİYORDU — ürün bulunamazsa ya da hata
                      // olursa kalem sessizce kayboluyordu. Artık fiş yalnız
                      // tüm ürünler yüklendikten sonra askıdan düşer; bulunamayan
                      // ürünler uyarıyla bildirilir.
                      final bulunamayanlar = <String>[];
                      try {
                        for (final k in (secilen.kalemler as List)) {
                          final urun = await _urunDepo.idileGetir(k['urunId'] as int);
                          if (urun != null) {
                            final fiyat = (k['birimFiyat'] ?? k['fiyat'] ?? urun.satisFiyati) as num;
                            ref.read(sepetProvider.notifier).ekle(
                                urun,
                                miktar: (k['miktar'] as num).toDouble(),
                                fiyatOverride: fiyat.toDouble());
                          } else {
                            bulunamayanlar.add('${k['urunAdi'] ?? 'Ürün #${k['urunId']}'}');
                          }
                        }
                      } catch (e) {
                        // Yarım yüklenen sepet satılırsa fiş askıda kaldığı için
                        // aynı ürünler iki kez satılırdı: sepeti boşalt, fiş askıda kalsın.
                        ref.read(sepetProvider.notifier).temizle();
                        if (context.mounted) {
                          BildirimServisi.hata(context,
                              'Askıdaki fiş yüklenemedi, askıda duruyor: $e');
                        }
                        return;
                      }
                      final prefs2 = await SharedPreferences.getInstance();
                      final json2  = prefs2.getString('askidaki_satislar');
                      if (json2 != null) {
                        final list2 = List<Map<String, dynamic>>.from(
                            jsonDecode(json2));
                        list2.removeWhere((x) => x['id'] == secilen.id);
                        await prefs2.setString(
                            'askidaki_satislar', jsonEncode(list2));
                      }
                      if (!mounted) return;
                      if (bulunamayanlar.isNotEmpty && context.mounted) {
                        BildirimServisi.uyari(context,
                            'Bulunamayan ürünler sepete EKLENMEDİ: ${bulunamayanlar.join(', ')}');
                      }
                      setState(() {
                        _bekleyenSayiFuture = BekleyenFislerEkrani.bekleyenSayi();
                      });
                    } finally {
                      _islemBitti();
                    }
                  },
                ),
              );
            },
          ),
          if (sepet.musteri != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Chip(
                avatar: const Icon(Icons.person, size: 14, color: AppRenkler.primary),
                label: Text(
                  sepet.musteri!.unvan,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: TsRenk.metinBirincil(context),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                deleteIcon: Icon(Icons.close, size: 14, color: TsRenk.metinIkincil(context)),
                backgroundColor: TsRenk.kart(context),
                side: BorderSide(color: AppRenkler.primary.withAlpha(76)),
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                onDeleted: () => ref.read(sepetProvider.notifier).musteriSec(null),
              ),
            ),
          // ── YAZICI BUTONU (manuel yazdırma) ──
          _AppBarButon(
            icon: Icons.print_rounded,
            renk: _sonSatis != null ? Colors.white : Colors.grey,
            tooltip: _sonSatis != null ? 'Fişi Yazdır' : 'Henüz satış yok',
            onTap: _sonSatis != null
                ? () async {
                    try {
                      await YazdirmaServisi().fisYazdir(_sonSatis!);
                      if (!context.mounted) return;
                      BildirimServisi.basari(context, 'Fiş yazdırılıyor…');
                    } catch (e) {
                      if (!context.mounted) return;
                      BildirimServisi.hata(context, 'Yazdırılamadı: $e');
                    }
                  }
                : null,
          ),
          if (Platform.isWindows)
            _AppBarButon(
              icon: Icons.menu_rounded,
              renk: Colors.white,
              tooltip: 'Menü',
              onTap: () => masaustuMenuAc(context),
            ),
          // Hızlı tuşlar (barkodsuz ürünler). Kamera düğmesiyle yer değiştirdi
          // (2026-11-24): kamera artık arama kutusunun yanında.
          _AppBarButon(
            icon: Icons.bolt_rounded,
            renk: Colors.white,
            tooltip: 'Hızlı Tuşlar',
            onTap: _hizliTusAc,
          ),
          _AppBarButon(
            icon: Icons.person_add_outlined,
            renk: Colors.white,
            tooltip: 'Müşteri Seç',
            onTap: _musteriSec,
          ),
        ],
      ),
      body: Column(children: [
        if (_guncellenenSatis != null)
          Material(
            color: TsRenk.uyari,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  const Icon(Icons.edit_note_rounded, color: Colors.white, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('FİŞ GÜNCELLEME MODU',
                            style: TextStyle(color: Colors.white,
                                fontWeight: FontWeight.w800, fontSize: 12,
                                letterSpacing: 0.5)),
                        Text(
                          '${_guncellenenSatis!.fisNo} • '
                          'eski tutar ${ParaUtils.formatla(_guncellenenSatis!.genelToplam)} '
                          '• sepetin son hali fişin yeni içeriği olacak',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      ref.read(sepetProvider.notifier).temizle();
                      setState(() => _guncellenenSatis = null);
                      BildirimServisi.uyari(context, 'Fiş güncelleme iptal edildi');
                    },
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('İPTAL',
                        style: TsMetin.kucukVurgu),
                  ),
                ]),
              ),
            ),
          ),
        Expanded(
          child: sepet.satisIsleniyor
          ? const TsYukleniyor()
          : LayoutBuilder(builder: (ctx, constraints) {
              if (constraints.maxWidth > _masaustuEsigi) {
                return _masaustuDuzen();
              }
              if (constraints.maxWidth > 700) {
                return Row(children: [
                  Expanded(flex: 5, child: Column(children: [
                    _aramaPaneli(),
                    if (_kameraAcik) _kameraPaneli(),
                    if (_aramaSonuclari.isNotEmpty && !_kameraAcik)
                      _aramaSonucListesi(),
                    // Geniş ekranda boş kalan alan: hızlı tuşlar doğrudan
                    // görünür (mobilde bottom-sheet olarak açılmaya devam eder).
                    if (_aramaSonuclari.isEmpty && !_kameraAcik)
                      Expanded(child: _gomuluHizliTus())
                    else
                      const Spacer(),
                  ])),
                  const VerticalDivider(width: 1, thickness: 1),
                  SizedBox(width: constraints.maxWidth > 1000 ? 440 : 360, child: Column(children: [
                    Expanded(child: _sepetListesi()),
                    _altPanel(sepet),
                  ])),
                ]);
              }
              return Column(children: [
                if (_kameraAcik) _kameraPaneli() else _aramaPaneli(),
                if (_aramaSonuclari.isNotEmpty && !_kameraAcik)
                  _aramaSonucListesi(),
                Expanded(child: _sepetListesi()),
                _altPanel(sepet),
              ]);
            }),
        ),
      ]),
    ));
  }
}
