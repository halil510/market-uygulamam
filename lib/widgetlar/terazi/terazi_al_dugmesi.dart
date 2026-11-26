// lib/widgetlar/terazi/terazi_al_dugmesi.dart
//
// Miktar kutusunun yanına "⚖ Teraziden al" düğmesi (İade, Mal Alımı…).
// Basınca canlı terazinin SABİT ve kurallara uygun ağırlığını kutuya yazar
// (KG → 1,250; GRAM → 1250). Ağırlık uygun değilse nedenini söyler,
// kutuya dokunmaz. Canlı terazi kapalıysa / birim ağırlık değilse
// [gosterilsin] false → ekran düğmeyi hiç koymaz.
import 'package:flutter/material.dart';

import '../../cekirdek/utils/terazi_yardimci.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../servisler/terazi/terazi_servisi.dart';

class TeraziAlDugmesi extends StatelessWidget {
  final String birimAdi;
  final TextEditingController ctrl;
  final VoidCallback? onDoldu;

  const TeraziAlDugmesi({
    super.key,
    required this.birimAdi,
    required this.ctrl,
    this.onDoldu,
  });

  static bool gosterilsin(String birimAdi) =>
      TeraziServisi().ayar.canliAcik &&
      teraziBirimi(birimAdi) != TeraziBirimi.uyumsuz;

  void _al(BuildContext context) {
    final d = TeraziServisi().durum.value;
    final t = d.tartim;
    if (!d.veriVar) {
      BildirimServisi.uyari(
        context,
        d.mesaj ?? 'Terazi cevap vermiyor — miktarı elle girin',
      );
      return;
    }
    // İade / alımda sıfıra dönüş kilidi uygulanmaz (çift satış riski yok);
    // diğer kurallar (sabit, min, kapasite, aşırı yük) aynen geçerli.
    final kg = t.kg;
    final uygun =
        kg != null &&
        t.sabit &&
        !t.asiriYuk &&
        !t.eksi &&
        kg >= TeraziServisi().ayar.minKg &&
        kg <= TeraziServisi().ayar.kapasiteKg;
    if (!uygun) {
      BildirimServisi.uyari(
        context,
        'Terazi: ${t.neden ?? 'ağırlık uygun değil'}',
      );
      return;
    }
    ctrl.text = teraziBirimi(birimAdi) == TeraziBirimi.gram
        ? (kg * 1000).round().toString()
        : miktarYuvarla(kg).toStringAsFixed(3).replaceAll('.', ',');
    onDoldu?.call();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('terazi_al_dugmesi'),
    tooltip: 'Teraziden al',
    icon: const Icon(Icons.scale_rounded, size: 20),
    onPressed: () => _al(context),
  );
}
