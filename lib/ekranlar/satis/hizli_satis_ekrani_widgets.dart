// ignore_for_file: invalid_use_of_protected_member
// lib/ekranlar/satis/hizli_satis_ekrani_widgets.dart
// hizli_satis_ekrani.dart'ın parçası — bkz.
// hizli_satis_ekrani_barkod.dart başındaki not. Bu dosya: build()'in
// kullandığı küçük widget yardımcıları + bağımsız (State'e ait
// OLMAYAN) yardımcı widget sınıfları (ödeme seçim sheet'i, müşteri
// seçim paneli, appbar butonu).
part of 'hizli_satis_ekrani.dart';

extension _HizliSatisWidgetExt on _HizliSatisEkraniState {
  Widget _aramaPaneli() => HizliSatisAramaPaneli(
    araCtrl:  _araCtrl,
    araFocus: _araFocus,
    onDegisti: (v) {
      _aramaDegisti(v);
      setState(() {});
    },
    onPluAc: _pluAc,
    // Windows'ta kamera taraması yok (USB okuyucu kullanılır).
    onKameraAc: Platform.isWindows ? null : _kameraToggle,
    kameraAcik: _kameraAcik,
    onGonder: _aramaGonderildi,
  );

  /// Geniş ekranda (masaüstü/tablet) sol bölmede gömülü hızlı tuş ızgarası.
  /// Tuşa basış mantığı bottom-sheet sürümüyle (_hizliTusAc) aynıdır.
  Widget _gomuluHizliTus() => HizliTusPaneli(
    key: ValueKey('hizli_tus_$_hizliTusSurum'),
    gomulu: true,
    onUrunSec: (urun) async {
      if (_kgBirimMi(urun.birimAdi)) {
        await _kgIleEkle(urun);
      } else {
        await ref.read(sepetProvider.notifier).ekleAsync(urun);
      }
      if (!mounted) return;
      _bipSes();
      if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
    },
    onDuzenle: () async {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const HizliTusYonetimEkrani()),
      );
      if (mounted) setState(() => _hizliTusSurum++);
    },
  );

  Widget _kameraPaneli() => SatisKameraPaneli(
    controller: _scanCtrl,
    flash: _flash,
    onBarkod: _barkodOkutIsle,
    // Telefonda kamera açıkken arama kutusu (ve yanındaki kamera düğmesi)
    // gizlidir: çıkış bu ✕'ten — düğmeyle aynı yol, kamera da durdurulur.
    onKapat: () {
      if (_kameraAcik) _kameraToggle();
    },
    onFlashToggle: () {
      setState(() => _flash = !_flash);
      _scanCtrl.toggleTorch();
    },
  );

  Widget _aramaSonucListesi() => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 220),
    child: Container(
      decoration: BoxDecoration(
        color: TsRenk.kart(context),
        borderRadius: BorderRadius.circular(TsRadius.lg),
        border: Border.all(color: TsRenk.ayirac(context)),
        boxShadow: TsGolge.yumusak,
      ),
      margin: const EdgeInsets.symmetric(horizontal: 12),
      // Şeffaf Material: sonuca dokunma dalgası renkli kutunun altında kalmasın.
      child: Material(
        type: MaterialType.transparency,
        child: ListView.separated(
        shrinkWrap: true,
        itemCount: _aramaSonuclari.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final u = _aramaSonuclari[i];
          final indirimVar = u.indirimliFiyatKayitli > 0 &&
              u.indirimliFiyatKayitli < u.satisFiyati;
          return ListTile(
            dense: true,
            leading: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [TsRenk.primary, TsRenk.primaryKoyu],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(
                u.urunAdi.isNotEmpty ? u.urunAdi[0].toUpperCase() : '?',
                style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800,
                  color: Colors.white),
              )),
            ),
            title: Text(u.urunAdi,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(u.barkod ?? '',
                style: const TextStyle(fontSize: 11)),
            trailing: Text(
              indirimVar
                  ? ParaUtils.formatla(u.indirimliFiyatKayitli)
                  : ParaUtils.formatla(u.satisFiyati),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: indirimVar ? TsRenk.uyari : null,
              ),
            ),
            onTap: () { _urunSepeteEkleAkilli(u); },
          );
        },
      ),
      ),
    ),
  );

  Widget _sepetListesi() => HizliSatisSepetListesi(
    scrollController: _sepetScroll,
    kgMiMi: _kgBirimMi,
    onKalemTap: _sepetKalemMiktarDuzenle,
    onIndirimDuzenle: _indirimDuzenle,
    onKgEkle: _kgIleEkle,
  );

  Widget _altPanel(SepetDurum sepet) => SatisAltPanel(
    sepet: sepet,
    onOdeme: _odemeYontemiSec,
  );
}

// ── Ödeme Seçim Sheet ────────────────────────────────────────────────────────
class _OdemeSecimSheet extends StatelessWidget {
  final double toplam;
  final bool musteriSecili;
  const _OdemeSecimSheet({required this.toplam, this.musteriSecili = false});

  @override
  Widget build(BuildContext context) {
    const yontemler = [
      (ikon: Icons.payments,        label: 'Nakit',        renk: TsRenk.basarili, deger: 'Nakit'),
      (ikon: Icons.credit_card,     label: 'Kredi Kartı',  renk: TsRenk.bilgi, deger: 'Kredi Kartı'),
      (ikon: Icons.account_balance, label: 'Banka/Havale', renk: TsRenk.vurguMor, deger: 'Havale'),
      (ikon: Icons.people_outline,  label: 'Cari Hesap',   renk: TsRenk.uyari, deger: 'Cari'),
      (ikon: Icons.qr_code,         label: 'QR Kod',       renk: TsRenk.vurguTurkuaz, deger: 'QR'),
      (ikon: Icons.tune,            label: 'Karma Ödeme',  renk: TsRenk.notr, deger: 'Karma'),
    ];

    // Masaüstü klavyesi: 1 Nakit · 2 Kredi Kartı · 3 Havale · 4 Cari · 5 QR ·
    // 6 Karma (üst sıra ve numpad). Metin kutusu gerekmez.
    const sayiTuslari = <LogicalKeyboardKey>[
      LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5, LogicalKeyboardKey.digit6,
    ];
    const numpadTuslari = <LogicalKeyboardKey>[
      LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2, LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad5, LogicalKeyboardKey.numpad6,
    ];
    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        var i = sayiTuslari.indexOf(e.logicalKey);
        if (i < 0) i = numpadTuslari.indexOf(e.logicalKey);
        if (i < 0 || i >= yontemler.length) return KeyEventResult.ignored;
        final y = yontemler[i];
        if (y.deger == 'Cari' && !musteriSecili) return KeyEventResult.handled;
        Navigator.pop(context, y.deger);
        return KeyEventResult.handled;
      },
      child: Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      // Alt pencere yüksekliği ekranın 9/16'sı ile sınırlı: içerik 0,6 px
      // bile fazlaysa taşıyordu — kaydırılabilir yapıldı.
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 40, height: 4,
            decoration: BoxDecoration(
                color: context.borderColor,
                borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        Text('Toplam: ${ParaUtils.formatla(toplam)}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Ödeme yöntemi seçin',
            style: TextStyle(color: context.textSecondary, fontSize: 13)),
        const SizedBox(height: 20),
        GridView.count(
          shrinkWrap: true,
          crossAxisCount: 3,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.1,
          children: List.generate(yontemler.length, (i) {
            final y = yontemler[i];
            final kilitli = y.deger == 'Cari' && !musteriSecili;
            return GestureDetector(
              onTap: kilitli
                  ? null
                  : () => Navigator.pop(context, y.deger),
              child: Opacity(
                opacity: kilitli ? 0.35 : 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: y.renk.withAlpha(36),
                    border: Border.all(color: y.renk.withAlpha(120), width: 1.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(y.ikon, color: y.renk, size: 28),
                      const SizedBox(height: 6),
                      Text(Platform.isWindows ? '${i + 1} · ${y.label}' : y.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: y.renk)),
                      if (kilitli)
                        Text('Müşteri seç',
                            style: TextStyle(
                                fontSize: 9, color: context.textSecondary)),
                    ],
                  )),
                ),
              ),
            );
          }),
        ),
        if (Platform.isWindows)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Klavye: 1 Nakit · 2 Kart · 3 Havale · 4 Cari · 5 QR · 6 Karma',
                style: TextStyle(color: context.textSecondary, fontSize: 11)),
          ),
      ])),
    ));
  }
}


// ── Modern AppBar İkon Butonu (nullable onTap desteği) ──────────────────────
class _AppBarButon extends StatefulWidget {
  final IconData icon;
  final Color renk;
  final String tooltip;
  final VoidCallback? onTap;

  const _AppBarButon({
    required this.icon,
    required this.renk,
    required this.tooltip,
    this.onTap,
  });

  @override
  State<_AppBarButon> createState() => _AppBarButonState();
}

class _AppBarButonState extends State<_AppBarButon> {
  // 🔴 Kullanıcı isteği: ikonlara dokunma geri bildirimi — önceden bu
  // buton çıplak bir GestureDetector'dı, hiç ripple/animasyon yoktu.
  // Artık InkWell (ripple) + basılıyken kısa bir büzülme + arka plan
  // koyulaşması ekleniyor. onHighlightChanged InkWell'in KENDİ basılı/
  // bırakıldı durumunu bildirdiği için ayrı bir jest algılayıcısına
  // gerek yok.
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final temelRenk = widget.renk == Colors.white
        ? Colors.white.withAlpha(25)
        : Colors.white.withAlpha(40);
    return Tooltip(
      message: widget.tooltip,
      child: Opacity(
        opacity: widget.onTap == null ? 0.4 : 1.0,
        child: AnimatedScale(
          scale: _basili ? 0.9 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: Container(
            width: 38, height: 38,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: _basili ? Colors.black.withAlpha(60) : temelRenk,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withAlpha(50)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap, // null ise tıklama olmaz
                onHighlightChanged: widget.onTap == null
                    ? null
                    : (v) {
                        if (mounted) setState(() => _basili = v);
                      },
                child: Icon(widget.icon, size: 20,
                    color: widget.onTap == null ? Colors.grey : Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}