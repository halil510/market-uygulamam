// lib/servisler/bildirim_servisi.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../cekirdek/utils/hata_utils.dart';
import '../widgetlar/ortak/orta_onay.dart';

class BildirimServisi {
  static final BildirimServisi _instance = BildirimServisi._internal();
  factory BildirimServisi() => _instance;
  BildirimServisi._internal();

  static Future<void> init() async {
    // Yerel bildirim kurulumu (flutter_local_notifications eklenirse buraya)
    if (kDebugMode) debugPrint('BildirimServisi başlatıldı');
  }

  static void basari(BuildContext context, String mesaj) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(mesaj)),
        ]),
        backgroundColor: const Color(0xFF1E8E3E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// ÖNEMLİ bir kayıt tamamlandı: ekranın ORTASINDA büyük ✓ + mesaj, ~1,3 sn
  /// sonra kendiliğinden kaybolur, dokunmayı engellemez (bkz. orta_onay.dart).
  /// Kaydedip ekranı kapatan işlemlerde kullanılır; çağrıdan hemen sonra
  /// Navigator.pop yapılabilir (onay kök katmanda kalır). Sık tekrarlanan
  /// küçük işlerde [basari] (alt bildirim) kullanılmaya devam eder.
  static void tamam(BuildContext context, String mesaj, {String? altMesaj}) {
    if (!OrtaOnay.goster(context, mesaj, altMesaj: altMesaj)) {
      basari(context, altMesaj == null ? mesaj : '$mesaj — $altMesaj');
    }
  }

  static void hata(BuildContext context, String mesaj) {
    // Ham teknik hata (ağ/Exception) kullanıcıya anlaşılır metinle gösterilir.
    mesaj = bildirimMetniniSadelestir(mesaj);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(mesaj)),
        ]),
        backgroundColor: const Color(0xFFE63946),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  static void uyari(BuildContext context, String mesaj) {
    // Ham teknik hata (ağ/Exception) kullanıcıya anlaşılır metinle gösterilir.
    mesaj = bildirimMetniniSadelestir(mesaj);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.warning_amber, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(mesaj)),
        ]),
        backgroundColor: const Color(0xFFB45309),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  static void bilgi(BuildContext context, String mesaj) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mesaj),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}


