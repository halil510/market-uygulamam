// lib/servisler/kamera_yasam_dongusu.dart
//
// Kamera (mobile_scanner) için ORTAK başlat / durdur ve uygulama yaşam döngüsü.
//
// NEDEN: MobileScanner widget'ı uygulama arka plana geçince kamerayı YALNIZ
// controller'ı kendisi oluşturduysa durdurur (mobile_scanner 7.5.0,
// mobile_scanner.dart: `if (widget.controller == null) addObserver`). Bu
// projede tüm ekranlar controller'ı dışarıdan verir → yaşam döngüsü ekranın
// sorumluluğundadır. Önceden yalnız Hızlı Satış bunu yapıyordu; diğer kamera
// ekranlarında telefon arka plana geçince kamera açık kalıyordu (pil, ısınma,
// geri dönüşte donmuş önizleme).
//
// Kullanım (State sınıfı):
//   class _XState extends State<X>
//       with WidgetsBindingObserver, KameraYasamDongusu<X> {
//     @override MobileScannerController? get yasamKamerasi => _scanCtrl;
//     @override bool get kameraCalismali => _kameraAcik;
//   }
// Mixin initState/dispose'da gözlemciyi kendisi ekler/çıkarır.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'log_servisi.dart';

/// Kamerayı başlatır. start() bir Future'dır: `try { c.start(); } catch`
/// yalnız senkron hataları yakalar; izin yok / kamera meşgul gibi asenkron
/// hatalar yakalanmadan düşerdi. Hata kullanıcıya MobileScanner'ın
/// errorBuilder'ı ile zaten gösterilir; burada yalnız kayda yazılır.
///
/// Yarış koruması (telefon logu 2026-12-01 13:33: aynı anda KRİTİK
/// UnhandledAsyncError + "Kamera başlatılamadı (hızlı satış)", ikisi de
/// `controllerInitializing`):
///  * MobileScanner widget'ı (autoStart) bu çağrıyla AYNI karede yeniden
///    kurulabilir; iki start() çakışırsa widget'ın initState'indeki çağrı
///    yakalanamaz. Bu yüzden bir kare beklenir; widget bu arada başlattıysa
///    (isStarting/isRunning) start() çağrılmaz.
///  * Aynı controller için eşzamanlı çağrılar tek start()'a indirilir.
///  * Beklerken ekran kamerayı artık istemiyorsa (`halaIsteniyor` false:
///    panel kapandı, diyalog açıldı, ekran kapandı) hiç başlatılmaz.
Future<void> kameraBaslat(
  MobileScannerController ctrl, {
  String yer = '',
  bool Function()? halaIsteniyor,
}) {
  final bekleyen = _bekleyenBaslatmalar[ctrl];
  if (bekleyen != null) return bekleyen;
  final gorev = _kameraBaslatTek(ctrl, yer, halaIsteniyor);
  _bekleyenBaslatmalar[ctrl] = gorev;
  return gorev.whenComplete(() => _bekleyenBaslatmalar[ctrl] = null);
}

final Expando<Future<void>> _bekleyenBaslatmalar = Expando<Future<void>>('kameraBaslat');

Future<void> _kameraBaslatTek(
  MobileScannerController ctrl,
  String yer,
  bool Function()? halaIsteniyor,
) async {
  try {
    await WidgetsBinding.instance.endOfFrame;
    if (halaIsteniyor != null && !halaIsteniyor()) return;
    final durum = ctrl.value;
    if (durum.isStarting || durum.isRunning) return;
    await ctrl.start();
  } catch (e) {
    // Widget aynı anda başlattıysa ikinci start() bu hatayı verir; zararsız.
    if (e is MobileScannerException && e.errorCode == MobileScannerErrorCode.controllerInitializing) {
      return;
    }
    LogServisi().uyari('Kamera başlatılamadı${yer.isEmpty ? '' : ' ($yer)'}', hata: e);
  }
}

/// Kamerayı durdurur (hata kayda yazılır, fırlatılmaz).
Future<void> kameraDurdur(MobileScannerController ctrl, {String yer = ''}) async {
  try {
    await ctrl.stop();
  } catch (e) {
    LogServisi().uyari('Kamera durdurulamadı${yer.isEmpty ? '' : ' ($yer)'}', hata: e);
  }
}

/// Uygulama arka plana geçince kamerayı durdurur, öne gelince — ekran kamerayı
/// hâlâ istiyorsa — yeniden başlatır. mobile_scanner'ın önerdiği kalıp:
/// izin daha verilmemişse (izin diyaloğu da yaşam döngüsünü tetikler) hiçbir
/// şey yapılmaz; `inactive` → durdur, `resumed` → başlat.
mixin KameraYasamDongusu<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  /// İzlenecek kamera (henüz oluşturulmadıysa null).
  MobileScannerController? get yasamKamerasi;

  /// Ekran şu an kamerayı göstermek istiyor mu? (ör. kamera paneli açık ve
  /// üstte bir diyalog yok). false iken öne gelişte kamera BAŞLATILMAZ.
  bool get kameraCalismali;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final ctrl = yasamKamerasi;
    if (!mounted || ctrl == null) return;
    // İzin diyaloğu da inactive/resumed üretir; kamera hazır değilken
    // başlat/durdur çağrısı izin akışını bozar.
    if (!ctrl.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
      case AppLifecycleState.resumed:
        if (kameraCalismali) unawaited(kameraBaslat(ctrl, yer: 'öne gelince', halaIsteniyor: () => mounted && kameraCalismali));
      case AppLifecycleState.inactive:
        unawaited(kameraDurdur(ctrl, yer: 'arka plana geçerken'));
    }
  }
}
