// lib/widgetlar/ortak/orta_onay.dart
//
// ORTADA KISA ONAY (2026-11-24, kullanıcı isteği: "ürün güncellendi altta
// yazıyor; ortada 'ürün güncellendi / kaydedildi' deyip kapansın").
//
// Ekranın ortasında büyük yeşil ✓ ve kısa mesaj; ~1,3 sn sonra kendiliğinden
// solarak kaybolur. Dokunmayı ENGELLEMEZ (IgnorePointer) — kullanıcı beklemeden
// çalışmaya devam edebilir. Kök Overlay'e eklenir: çağrıdan hemen sonra ekran
// kapansa (Navigator.pop) bile onay görünmeye devam eder.
//
// Yalnız ÖNEMLİ kayıtlarda (ürün / cari / tahsilat / alım / satış kaydedip ekranı
// kapatan işlemler) kullanılır. Kasada okutma gibi sık işlerde alttaki kısa
// bildirim (BildirimServisi.basari) kalır — her okutmada ortası kapanan ekran
// işi yavaşlatır. Hatalar hiçbir zaman burada gösterilmez (gözden kaçmasın diye
// kırmızı alt bildirimde, daha uzun kalır).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

class OrtaOnay {
  OrtaOnay._();

  static OverlayEntry? _aktif;

  /// Son gösterilen onay metni — yalnız testler (uygulama robotu) okur: kayıt
  /// sonrası "başarı mesajı çıktı mı" denetimi alt bildirimle aynı çalışsın.
  @visibleForTesting
  static String? sonMesaj;

  /// Görünme süresi (giriş + bekleme + çıkış).
  static const sure = Duration(milliseconds: 1300);

  /// [context] üzerinden kök Overlay'i bulur ve onayı gösterir. Overlay yoksa
  /// (ör. çok erken / test ağacı) false döner — çağıran alt bildirime düşer.
  static bool goster(BuildContext context, String mesaj, {String? altMesaj}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return false;
    sonMesaj = altMesaj == null ? mesaj : '$mesaj — $altMesaj';
    // Üst üste iki onay: önceki hemen kalkar, yenisi gösterilir.
    _kaldir();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _OrtaOnayGorunum(
        mesaj: mesaj,
        altMesaj: altMesaj,
        bitti: () {
          if (identical(_aktif, entry)) _aktif = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _aktif = entry;
    overlay.insert(entry);
    // Ekran okuyucu kullananlar için sesli bildirim.
    final yon = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final view = View.maybeOf(context);
    if (view != null) {
      unawaited(SemanticsService.sendAnnouncement(view, mesaj, yon));
    }
    return true;
  }

  static void _kaldir() {
    final e = _aktif;
    _aktif = null;
    if (e != null && e.mounted) e.remove();
  }
}

class _OrtaOnayGorunum extends StatefulWidget {
  final String mesaj;
  final String? altMesaj;
  final VoidCallback bitti;
  const _OrtaOnayGorunum({required this.mesaj, required this.bitti, this.altMesaj});

  @override
  State<_OrtaOnayGorunum> createState() => _OrtaOnayGorunumState();
}

class _OrtaOnayGorunumState extends State<_OrtaOnayGorunum>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ac =
      AnimationController(vsync: this, duration: OrtaOnay.sure)..forward();
  bool _bitti = false;

  @override
  void initState() {
    super.initState();
    _ac.addStatusListener((s) {
      if (s == AnimationStatus.completed) _bitir();
    });
  }

  void _bitir() {
    if (_bitti) return;
    _bitti = true;
    // Doğrudan kaldırılır: durum dinleyicisi animasyon adımında (build
    // dışında) çağrılır, Overlay'i değiştirmek güvenlidir. (Kareden sonraya
    // ertelemek, ekranda başka hareket yoksa yeni kare gelmediği için onayı
    // ekranda TAKILI bırakabiliyordu — testte yakalandı.)
    widget.bitti();
  }

  @override
  void dispose() {
    // Ağaç kapanırsa (ör. test sonu) zamanlayıcı/animasyon kalmaz.
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 0.00–0.15 giriş (büyüyerek belirir), 0.15–0.80 bekler, 0.80–1.00 solar.
    final giris = CurvedAnimation(parent: _ac, curve: const Interval(0, 0.15, curve: Curves.easeOutBack));
    final cikis = CurvedAnimation(parent: _ac, curve: const Interval(0.8, 1, curve: Curves.easeIn));
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _ac,
          builder: (context, child) {
            final opak = (_ac.value < 0.15 ? giris.value : 1 - cikis.value).clamp(0.0, 1.0);
            final olcek = _ac.value < 0.15 ? 0.85 + 0.15 * giris.value : 1.0;
            return Opacity(
              opacity: opak.toDouble(),
              child: Transform.scale(scale: olcek, child: child),
            );
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 22),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 10)),
                ],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1E8E3E),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_rounded, color: Colors.white, size: 42),
                ),
                const SizedBox(height: 14),
                Text(
                  widget.mesaj,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: cs.onSurface),
                ),
                if (widget.altMesaj != null && widget.altMesaj!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.altMesaj!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
