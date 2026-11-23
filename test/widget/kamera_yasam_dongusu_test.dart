// KameraYasamDongusu: uygulama arka plana geçince kamera durur, öne gelince
// (ekran hâlâ istiyorsa) yeniden başlar; izin verilmemişken dokunulmaz.
//
// Regresyon: controller dışarıdan verildiğinde MobileScanner yaşam döngüsünü
// KENDİSİ yönetmez (mobile_scanner 7.5.0). Hızlı Satış dışındaki kamera
// ekranlarında telefon arka plana geçince kamera açık kalıyordu.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/kamera_yasam_dongusu.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class _SahteKamera extends MobileScannerController {
  _SahteKamera() : super(autoStart: false);
  int baslatma = 0;
  int durdurma = 0;
  bool baslatmaHatali = false;

  @override
  Future<void> start({CameraFacing? cameraDirection, CameraLensType? cameraLensType}) async {
    baslatma++;
    if (baslatmaHatali) throw Exception('kamera meşgul');
  }

  @override
  Future<void> stop() async => durdurma++;

  // Gerçek dispose platform kanalına gider (testte eklenti yok); sahte kamera
  // hiçbir kaynak tutmaz.
  @override
  // ignore: must_call_super
  Future<void> dispose() async {}

  void izinVer() => value = const MobileScannerState.uninitialized().copyWith(isInitialized: true);
  void izinReddet() => value = const MobileScannerState.uninitialized().copyWith(
        isInitialized: true,
        error: const MobileScannerException(errorCode: MobileScannerErrorCode.permissionDenied),
      );
}

class _Ekran extends StatefulWidget {
  const _Ekran({required this.kamera, required this.calismali});
  final _SahteKamera kamera;
  final ValueNotifier<bool> calismali;
  @override
  State<_Ekran> createState() => _EkranState();
}

class _EkranState extends State<_Ekran> with WidgetsBindingObserver, KameraYasamDongusu<_Ekran> {
  @override
  MobileScannerController? get yasamKamerasi => widget.kamera;
  @override
  bool get kameraCalismali => widget.calismali.value;
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  late _SahteKamera kamera;
  late ValueNotifier<bool> calismali;

  setUp(() {
    kamera = _SahteKamera();
    calismali = ValueNotifier(true);
  });

  Future<void> kur(WidgetTester t) =>
      t.pumpWidget(_Ekran(kamera: kamera, calismali: calismali));

  Future<void> durum(WidgetTester t, AppLifecycleState s) async {
    t.binding.handleAppLifecycleStateChanged(s);
    await t.pump();
  }

  testWidgets('arka plana geçince durur, öne gelince yeniden başlar', (t) async {
    kamera.izinVer();
    await kur(t);
    await durum(t, AppLifecycleState.inactive);
    expect(kamera.durdurma, 1);
    await durum(t, AppLifecycleState.hidden);
    await durum(t, AppLifecycleState.paused);
    expect(kamera.durdurma, 1, reason: 'paused/hidden ikinci kez durdurmaz');
    await durum(t, AppLifecycleState.hidden);
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.baslatma, 1);
  });

  testWidgets('ekran kamerayı istemiyorsa (panel kapalı / diyalog açık) öne gelişte başlatmaz', (t) async {
    kamera.izinVer();
    calismali.value = false;
    await kur(t);
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.baslatma, 0);
    expect(kamera.durdurma, 1);
  });

  testWidgets('izin henüz yoksa / reddedildiyse hiç dokunmaz (izin diyaloğu döngüsü olmaz)', (t) async {
    await kur(t); // uninitialized → izin bilinmiyor
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.baslatma, 0);
    expect(kamera.durdurma, 0);

    kamera.izinReddet();
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.baslatma, 0);
    expect(kamera.durdurma, 0);
  });

  testWidgets('başlatma hatası fırlatılmaz (kayda yazılır)', (t) async {
    kamera
      ..izinVer()
      ..baslatmaHatali = true;
    await kur(t);
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.baslatma, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('ekran kapandıktan sonra yaşam döngüsü kameraya dokunmaz', (t) async {
    kamera.izinVer();
    await kur(t);
    await t.pumpWidget(const SizedBox());
    await durum(t, AppLifecycleState.inactive);
    await durum(t, AppLifecycleState.resumed);
    expect(kamera.durdurma, 0);
    expect(kamera.baslatma, 0);
  });
}
