// lib/widgetlar/ortak/ilerleme_penceresi.dart
//
// ORTAK İLERLEME PENCERESİ (2026-11-24, kullanıcı isteği: "Excel içe almada
// ürün ilerlemesi gibi"). Uzun işlemlerde (Excel'den ürün / cari içe alma vb.)
// yalnız dönen bir çember yerine:
//
//     Ürünler içe alınıyor
//     ████████████░░░░░░
//     1.240 / 3.000 · %41
//     Kaydediliyor
//     Çikolata Gofret 30g
//
// Kullanım:
//   final ilerleme = IlerlemePenceresi.ac(context, baslik: 'Ürünler içe alınıyor');
//   try {
//     await is(onProgress: (i, n) => ilerleme.guncelle(i, n, asama: 'Okunuyor'));
//   } finally {
//     ilerleme.kapat();          // hata da olsa pencere MUTLAKA kapanır
//   }
//
// Pencere kullanıcı tarafından kapatılamaz (geri tuşu / dışına dokunma):
// yarıda bırakılan bir içe alma yarım kayıt demektir. Kapatma yalnız kapat()
// ile olur; kapat() birden çok kez çağrılabilir, pencere zaten kapandıysa
// hiçbir şey yapmaz (kendi route'unu kaldırır — üstte başka pencere olsa da
// yanlış pencereyi kapatmaz).
import 'package:flutter/material.dart';

/// Pencerede gösterilen anlık durum. [toplam] 0 ise süre belirsizdir
/// (çubuk akar, sayı gösterilmez).
@immutable
class IlerlemeDurumu {
  final int islenen;
  final int toplam;
  final String? asama;
  final String? ayrinti;

  const IlerlemeDurumu({this.islenen = 0, this.toplam = 0, this.asama, this.ayrinti});

  /// 0.0–1.0; toplam bilinmiyorsa null (belirsiz çubuk).
  double? get oran {
    if (toplam <= 0) return null;
    return (islenen / toplam).clamp(0.0, 1.0).toDouble();
  }

  /// "1.240 / 3.000 · %41" — toplam bilinmiyorsa boş.
  String get sayiMetni {
    final o = oran;
    if (o == null) return '';
    return '${binlik(islenen.clamp(0, toplam))} / ${binlik(toplam)} · %${(o * 100).floor()}';
  }

  /// 1240 → "1.240" (Türkçe binlik ayırıcı).
  static String binlik(int n) {
    final s = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return n < 0 ? '-$b' : b.toString();
  }
}

class IlerlemePenceresi {
  IlerlemePenceresi._(this._nav, this._route, this._durum);

  final NavigatorState _nav;
  final Route<void> _route;
  final ValueNotifier<IlerlemeDurumu> _durum;
  bool _kapandi = false;

  bool get kapandi => _kapandi;

  /// Pencereyi kök gezginde açar ve hemen döner (beklemez).
  static IlerlemePenceresi ac(BuildContext context,
      {required String baslik, String? asama}) {
    final nav = Navigator.of(context, rootNavigator: true);
    final durum = ValueNotifier(IlerlemeDurumu(asama: asama ?? 'Hazırlanıyor…'));
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      useSafeArea: true,
      builder: (_) => PopScope(
        canPop: false,
        child: _IlerlemeIcerik(baslik: baslik, durum: durum),
      ),
    );
    nav.push(route);
    return IlerlemePenceresi._(nav, route, durum);
  }

  /// Durumu günceller. [asama] / [ayrinti] verilmezse öncekiler korunur.
  void guncelle(int islenen, int toplam, {String? asama, String? ayrinti}) {
    if (_kapandi) return;
    final e = _durum.value;
    _durum.value = IlerlemeDurumu(
      islenen: islenen,
      toplam: toplam,
      asama: asama ?? e.asama,
      ayrinti: ayrinti ?? e.ayrinti,
    );
  }

  /// Yalnız yazıyı değiştirir (ör. "Dosya okunuyor…"), sayıları sıfırlar.
  void asama(String metin) {
    if (_kapandi) return;
    _durum.value = IlerlemeDurumu(asama: metin);
  }

  /// Pencereyi kapatır. Güvenle birden çok kez çağrılabilir.
  void kapat() {
    if (_kapandi) return;
    _kapandi = true;
    if (_route.isActive) {
      _nav.removeRoute(_route);
    }
    // Notifier, pencere ağaçtan tamamen çıktıktan sonra bırakılır.
    WidgetsBinding.instance.addPostFrameCallback((_) => _durum.dispose());
  }
}

class _IlerlemeIcerik extends StatelessWidget {
  final String baslik;
  final ValueNotifier<IlerlemeDurumu> durum;
  const _IlerlemeIcerik({required this.baslik, required this.durum});

  /// Pencerenin SABİT genişliği. (2026-11-24 kullanıcı: "ürün adı büyük olunca
  /// dialog küçülüp büyüyor".) AlertDialog içeriği kendi genişliğini metne
  /// göre ayarlıyordu (IntrinsicWidth); her yeni ürün adında pencere titriyordu.
  /// Artık genişlik ekrana göre bir kez hesaplanır, metin değişince değişmez.
  static double genislik(double ekranGenisligi) =>
      (ekranGenisligi - 140).clamp(220.0, 420.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ekran = MediaQuery.sizeOf(context).width;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      content: SizedBox(
        key: const ValueKey('ilerleme_icerik'),
        width: genislik(ekran),
        child: ValueListenableBuilder<IlerlemeDurumu>(
          valueListenable: durum,
          builder: (context, d, _) {
            final oran = d.oran;
            final ayrinti = d.ayrinti ?? '';
            // Yükseklik de sabit: her satır HER ZAMAN çizilir (boşsa tek
            // boşlukla), metinler tek satır + "…" ile kesilir.
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Icon(Icons.sync_rounded, color: cs.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(baslik,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: oran,
                    minHeight: 10,
                    backgroundColor: cs.primary.withValues(alpha: 0.12),
                  ),
                ),
                const SizedBox(height: 10),
                Text(oran == null ? ' ' : d.sayiMetni,
                    key: oran == null ? null : const ValueKey('ilerleme_sayi'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(height: 4),
                Text(d.asama ?? ' ',
                    key: const ValueKey('ilerleme_asama'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(ayrinti.isEmpty ? ' ' : ayrinti,
                    key: const ValueKey('ilerleme_ayrinti'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface)),
                const SizedBox(height: 8),
                Text('Lütfen bekleyin, işlem bitince pencere kendiliğinden kapanır.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant.withValues(alpha: 0.8))),
              ],
            );
          },
        ),
      ),
    );
  }
}
