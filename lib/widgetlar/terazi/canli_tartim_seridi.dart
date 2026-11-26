// lib/widgetlar/terazi/canli_tartim_seridi.dart
//
// Canlı terazi şeridi — kg'lı ürün miktar penceresinin üstünde durur.
// TeraziServisi'ni dinler:
//  • Bağlı + sabit + kurallara uygun ağırlık → yeşil "SABİT", [onSabit]
//    ile miktar kutusuna yazdırılır (her yeni sabit tartımda BİR kez).
//  • Oynuyor / boş / aşırı yük / kilitli → sarı-gri, nedeni yazar.
//  • Bağlı değil / cevap yok → gri "elle girin" (kasa durmaz).
// Canlı terazi ayarlardan kapalıysa hiçbir şey çizmez.
import 'package:flutter/material.dart';

import '../../servisler/terazi/terazi_servisi.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';

class CanliTartimSeridi extends StatefulWidget {
  /// Yeni bir kabul edilebilir sabit ağırlık geldi (kg).
  final ValueChanged<double> onSabit;

  /// Ürün birimi gram ise gösterim gram.
  final bool gram;

  const CanliTartimSeridi({
    super.key,
    required this.onSabit,
    this.gram = false,
  });

  /// Canlı terazi ayarlarda açık mı (şerit gösterilecek mi).
  static bool get etkin => TeraziServisi().ayar.canliAcik;

  @override
  State<CanliTartimSeridi> createState() => _CanliTartimSeridiState();
}

class _CanliTartimSeridiState extends State<CanliTartimSeridi> {
  final _servis = TeraziServisi();
  double? _sonBildirilen;

  @override
  void initState() {
    super.initState();
    _servis.durum.addListener(_degisti);
    WidgetsBinding.instance.addPostFrameCallback((_) => _degisti());
  }

  @override
  void dispose() {
    _servis.durum.removeListener(_degisti);
    super.dispose();
  }

  void _degisti() {
    if (!mounted) return;
    final d = _servis.durum.value;
    final t = d.tartim;
    if (d.veriVar && t.kabulEdilebilir && t.kg != null) {
      if (_sonBildirilen == null || (t.kg! - _sonBildirilen!).abs() > 0.0005) {
        _sonBildirilen = t.kg;
        widget.onSabit(t.kg!);
      }
    } else if (!t.kilitli) {
      // Ürün kalktı / oynadı / bağlantı gitti → aynı ağırlık yeniden
      // konunca tekrar bildirilsin. (Kilitliyken — az önce eklendi —
      // terazi boşalana kadar beklenir.)
      _sonBildirilen = null;
    }
  }

  String _agirlik(double kg) => widget.gram
      ? '${(kg * 1000).round()} g'
      : '${kg.toStringAsFixed(3).replaceAll('.', ',')} kg';

  @override
  Widget build(BuildContext context) {
    if (!CanliTartimSeridi.etkin) return const SizedBox.shrink();
    return ValueListenableBuilder<TeraziAnlikDurum>(
      valueListenable: _servis.durum,
      builder: (context, d, _) {
        final t = d.tartim;
        final Color renk;
        final String etiket;
        if (!d.veriVar) {
          renk = TsRenk.notr;
          etiket = switch (d.baglanti) {
            TeraziBaglantiDurumu.baglaniyor => 'Terazi bağlanıyor…',
            TeraziBaglantiDurumu.kapali => 'Terazi kapalı',
            _ => 'Terazi cevap vermiyor — elle girin',
          };
        } else if (t.kabulEdilebilir) {
          renk = TsRenk.basarili;
          etiket = 'SABİT';
        } else {
          renk = TsRenk.uyari;
          etiket = t.neden ?? 'Bekleniyor';
        }
        return Container(
          key: const ValueKey('canli_tartim_seridi'),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: TsRenk.zemin(renk),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: renk),
          ),
          child: Row(
            children: [
              Icon(Icons.scale_rounded, color: renk),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  d.veriVar && t.kg != null ? _agirlik(t.kg!) : '—',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  etiket,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: renk,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
