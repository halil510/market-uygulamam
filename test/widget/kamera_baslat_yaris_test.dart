// kameraBaslat: widget (autoStart) ile aynı anda start() çağrılırsa
// "controllerInitializing" hatası oluşmaz.
//
// Regresyon: telefon logu 2026-12-01 13:33 — satış bitince hızlı satış kamerayı
// yeniden başlatırken MobileScanner widget'ı da yeniden kuruluyordu; iki start()
// çakışıp KRİTİK UnhandledAsyncError + "Kamera başlatılamadı (hızlı satış)" düştü.
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/kamera_yasam_dongusu.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class _SahteKamera extends MobileScannerController {
  _SahteKamera() : super(autoStart: false);
  int baslatma = 0;

  @override
  Future<void> start({CameraFacing? cameraDirection, CameraLensType? cameraLensType}) async {
    baslatma++;
  }

  @override
  // ignore: must_call_super
  Future<void> dispose() async {}

  void durum({bool basliyor = false, bool calisiyor = false}) =>
      value = const MobileScannerState.uninitialized().copyWith(
        isInitialized: true,
        isStarting: basliyor,
        isRunning: calisiyor,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> calistir(Future<void> f, WidgetTester t) async {
    final bitti = f;
    await t.pump();
    await bitti;
  }

  testWidgets('bir kare içinde widget başlattıysa (isStarting) start() çağrılmaz', (t) async {
    final k = _SahteKamera()..durum();
    final f = kameraBaslat(k);
    k.durum(basliyor: true); // widget initState'te başlattı
    await calistir(f, t);
    expect(k.baslatma, 0);
  });

  testWidgets('zaten çalışıyorsa start() çağrılmaz', (t) async {
    final k = _SahteKamera()..durum(calisiyor: true);
    await calistir(kameraBaslat(k), t);
    expect(k.baslatma, 0);
  });

  testWidgets('normal durumda start() tam bir kez çağrılır', (t) async {
    final k = _SahteKamera()..durum();
    await calistir(kameraBaslat(k), t);
    expect(k.baslatma, 1);
  });

  testWidgets('eşzamanlı iki çağrı tek start() olur', (t) async {
    final k = _SahteKamera()..durum();
    final f1 = kameraBaslat(k);
    final f2 = kameraBaslat(k);
    await t.pump();
    await Future.wait([f1, f2]);
    expect(k.baslatma, 1);
  });

  testWidgets('beklerken ekran kamerayı artık istemiyorsa start() çağrılmaz', (t) async {
    final k = _SahteKamera()..durum();
    var istiyor = true;
    final f = kameraBaslat(k, halaIsteniyor: () => istiyor);
    istiyor = false; // panel kapandı / ekran kapandı
    await calistir(f, t);
    expect(k.baslatma, 0);
  });
}
