// SatisKameraPaneli: kamera hatasında (izin verilmedi vb.) tarama çerçevesi,
// zoom ve ışık düğmeleri gizlenir; hata mesajı ve butonları açıkta kalır.
//
// Regresyon: izin reddedilince yeşil çerçeve, lazer çizgisi ve zoom butonları
// "Kamera izni verilmedi" mesajının ve "Ayarları Aç / Tekrar Dene" butonlarının
// ÜSTÜNE biniyordu (emülatör taramasında görüldü, 2026-12-01).
// "Tekrar Dene" kamera zaten başlıyorsa start() çağırmaz (controllerInitializing).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/ekranlar/satis/widgets/kamera_paneli.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class _SahteKamera extends MobileScannerController {
  _SahteKamera() : super(autoStart: false);
  int baslatma = 0;

  @override
  Future<void> start({CameraFacing? cameraDirection, CameraLensType? cameraLensType}) async {
    baslatma++;
  }

  @override
  Future<void> stop() async {}

  // Gerçek dispose platform kanalına gider (testte eklenti yok).
  @override
  // ignore: must_call_super
  Future<void> dispose() async {}

  void izinReddet() => value = const MobileScannerState.uninitialized().copyWith(
        isInitialized: true,
        error: const MobileScannerException(errorCode: MobileScannerErrorCode.permissionDenied),
      );

  void baslatiliyor() => value = const MobileScannerState.uninitialized().copyWith(
        isInitialized: true,
        isStarting: true,
        error: const MobileScannerException(errorCode: MobileScannerErrorCode.permissionDenied),
      );
}

Widget _panel(_SahteKamera kamera) => MaterialApp(
      home: Scaffold(
        body: SatisKameraPaneli(
          controller: kamera,
          flash: false,
          onBarkod: (_) {},
          onKapat: () {},
          onFlashToggle: () {},
        ),
      ),
    );

void main() {
  testWidgets('hatasız kamera: tarama ipucu ve zoom düğmeleri görünür', (t) async {
    final kamera = _SahteKamera();
    await t.pumpWidget(_panel(kamera));
    expect(find.text('Barkodu çerçeve içine getirin'), findsOneWidget);
    expect(find.byIcon(Icons.zoom_in), findsOneWidget);
    expect(find.byIcon(Icons.flash_off), findsOneWidget);
  });

  testWidgets('izin reddedilince çerçeve/zoom/ışık gizlenir, mesaj ve butonlar kalır', (t) async {
    final kamera = _SahteKamera()..izinReddet();
    await t.pumpWidget(_panel(kamera));
    await t.pump();

    expect(find.textContaining('Kamera izni verilmedi'), findsOneWidget);
    expect(find.text('Ayarları Aç'), findsOneWidget);
    expect(find.text('Tekrar Dene'), findsOneWidget);
    // Üstüne binen katmanlar yok:
    expect(find.text('Barkodu çerçeve içine getirin'), findsNothing);
    expect(find.byIcon(Icons.zoom_in), findsNothing);
    expect(find.byIcon(Icons.zoom_out), findsNothing);
    expect(find.byIcon(Icons.flash_off), findsNothing);
    // Çıkış yolu açık kalır:
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('Tekrar Dene: kamera zaten başlıyorsa start() çağrılmaz', (t) async {
    final kamera = _SahteKamera()..baslatiliyor();
    await t.pumpWidget(_panel(kamera));
    await t.pump();

    await t.tap(find.text('Tekrar Dene'));
    await t.pump();
    expect(kamera.baslatma, 0, reason: 'isStarting iken start() controllerInitializing hatası verir');
  });

  testWidgets('Tekrar Dene: izin reddedildikten sonra start() çağrılır', (t) async {
    final kamera = _SahteKamera()..izinReddet();
    await t.pumpWidget(_panel(kamera));
    await t.pump();

    await t.tap(find.text('Tekrar Dene'));
    await t.pump();
    expect(kamera.baslatma, 1);
  });
}
