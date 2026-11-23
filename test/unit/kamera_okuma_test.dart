// Kamera barkod okumasının doğrulanması ve seçimi (BarkodServisi).
//
// Regresyon: ITF kontrol hanesi zorunlu olmayan bir semboloji; kamera bir
// barkodun PARÇASINI kısa bir ITF sanabiliyordu ("123456"). Bu değer kısa bir
// ürün koduna (PLU) denk gelirse sepete yanlış ürün girerdi. Karede birden
// çok barkod varken de listedeki ilki (merkezdeki değil) alınıyordu.
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/barkod_servisi.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

Barcode _b(BarcodeFormat f, String? deger, {Offset? merkez}) => Barcode(
      format: f,
      rawValue: deger,
      corners: merkez == null
          ? const []
          : [
              merkez + const Offset(-40, -10),
              merkez + const Offset(40, -10),
              merkez + const Offset(40, 10),
              merkez + const Offset(-40, 10),
            ],
    );

void main() {
  group('kameraOkumasiGuvenilir — format bazlı doğrulama', () {
    bool g(BarcodeFormat f, String d) =>
        BarkodServisi.kameraOkumasiGuvenilir(f, d);

    test('EAN-13: kontrol hanesi doğruysa kabul, değilse ret', () {
      expect(g(BarcodeFormat.ean13, '4006381333931'), isTrue);
      expect(g(BarcodeFormat.ean13, '8690504000013'), isTrue); // Türkiye 869
      expect(g(BarcodeFormat.ean13, '4006381333932'), isFalse);
      expect(g(BarcodeFormat.ean13, '400638133393'), isFalse); // 12 hane
    });

    test('EAN-8', () {
      expect(g(BarcodeFormat.ean8, '96385074'), isTrue);
      expect(g(BarcodeFormat.ean8, '96385075'), isFalse);
    });

    test('UPC-A: Android 12 hane, iOS başına 0 eklenmiş 13 hane', () {
      expect(g(BarcodeFormat.upcA, '036000291452'), isTrue);
      expect(g(BarcodeFormat.upcA, '0036000291452'), isTrue);
      expect(g(BarcodeFormat.upcA, '036000291453'), isFalse);
    });

    test('UPC-E: 8 hane UPC-A\'ya açılıp doğrulanır; 6/7 hane motora bırakılır', () {
      expect(BarkodServisi.upcEyiUpcAyaAc('04252614'), '042100005264');
      expect(g(BarcodeFormat.upcE, '04252614'), isTrue);
      expect(g(BarcodeFormat.upcE, '04252615'), isFalse); // kontrol hanesi
      expect(g(BarcodeFormat.upcE, '24252614'), isFalse); // sayı sistemi 2 olamaz
      expect(g(BarcodeFormat.upcE, '425261'), isTrue);
      expect(g(BarcodeFormat.upcE, '42526A'), isFalse);
      // Açılmış biçimde dönen platformlar: UPC-A (12) / EAN-13 (13)
      expect(g(BarcodeFormat.upcE, '042100005264'), isTrue);
      expect(g(BarcodeFormat.upcE, '0042100005264'), isTrue);
      expect(g(BarcodeFormat.upcE, '042100005265'), isFalse);
    });

    test('UPC-E açılımı: gövdenin son hanesine göre dört kural', () {
      // son hane 0-2: üretici d1 d2 son 0 0, ürün 0 0 d3 d4 d5
      expect(BarkodServisi.upcEyiUpcAyaAc('01234505'), '012000003455');
      // son hane 3: üretici d1 d2 d3 0 0, ürün 0 0 0 d4 d5
      expect(BarkodServisi.upcEyiUpcAyaAc('01234531'), '012300000451');
      // son hane 4: üretici d1 d2 d3 d4 0, ürün 0 0 0 0 d5
      expect(BarkodServisi.upcEyiUpcAyaAc('01234541'), '012340000051');
      // son hane 5-9: üretici d1..d5, ürün 0 0 0 0 son
      expect(BarkodServisi.upcEyiUpcAyaAc('01234565'), '012345000065');
      expect(BarkodServisi.upcEyiUpcAyaAc('1234567'), isNull);
    });

    test('ITF: yalnız 14 hane + doğru kontrol hanesi (yarım okuma reddedilir)', () {
      expect(g(BarcodeFormat.itf14, '15400141288763'), isTrue);
      expect(g(BarcodeFormat.itf14, '10012345000017'), isTrue);
      expect(g(BarcodeFormat.itf14, '15400141288764'), isFalse);
      expect(g(BarcodeFormat.itf14, '123456'), isFalse); // EAN parçası
      expect(g(BarcodeFormat.itf14, '12345'), isFalse); // PLU'ya denk gelebilirdi
      expect(g(BarcodeFormat.itf14, '1540014128876312'), isFalse); // 16 hane
      expect(g(BarcodeFormat.itf2of5, '123456'), isFalse);
      expect(g(BarcodeFormat.itf2of5WithChecksum, '15400141288763'), isTrue);
    });

    test('Code 128 / Code 39 / QR / DataMatrix: boş değilse kabul', () {
      expect(g(BarcodeFormat.code128, 'ABC-123'), isTrue);
      expect(g(BarcodeFormat.code39, 'RAF12'), isTrue);
      expect(g(BarcodeFormat.qrCode, '{"cihaz":"kasa-1"}'), isTrue);
      expect(g(BarcodeFormat.dataMatrix, '(01)08691234567890(17)261231'), isTrue);
      expect(g(BarcodeFormat.code128, '   '), isFalse);
      expect(g(BarcodeFormat.qrCode, ''), isFalse);
    });

    test('okuyucu sonekleri (CR/LF) doğrulamayı bozmaz', () {
      expect(g(BarcodeFormat.ean13, '4006381333931\r\n'), isTrue);
    });
  });

  group('kameraOkumasiniSec — karedeki barkodlardan seçim', () {
    const boyut = Size(1920, 1080);
    const merkez = Offset(960, 540);

    test('güvenilir tek barkod temizlenmiş olarak döner', () {
      final c = BarcodeCapture(
        barcodes: [_b(BarcodeFormat.ean13, '4006381333931\n', merkez: merkez)],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '4006381333931');
    });

    test('merkezdeki yarım ITF atlanır, kenardaki geçerli EAN seçilir', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.itf14, '123456', merkez: merkez),
          _b(BarcodeFormat.ean13, '8690504000013', merkez: const Offset(300, 200)),
        ],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '8690504000013');
    });

    test('iki geçerli barkoddan listede İKİNCİ olan ama merkeze yakın olan seçilir', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.ean13, '4006381333931', merkez: const Offset(150, 100)),
          _b(BarcodeFormat.ean13, '8690504000013', merkez: merkez + const Offset(30, 10)),
        ],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '8690504000013');
    });

    test('köşe bilgisi yoksa listedeki sıra korunur', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.ean13, '4006381333931'),
          _b(BarcodeFormat.ean13, '8690504000013'),
        ],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '4006381333931');
    });

    test('görüntü boyutu bilinmiyorsa (Size.zero) sıra korunur', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.ean13, '4006381333931', merkez: const Offset(10, 10)),
          _b(BarcodeFormat.ean13, '8690504000013', merkez: merkez),
        ],
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '4006381333931');
    });

    test('köşesi olan barkod, köşesi olmayana göre önce gelir', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.ean13, '4006381333931'),
          _b(BarcodeFormat.ean13, '8690504000013', merkez: const Offset(1800, 1000)),
        ],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), '8690504000013');
    });

    test('hiç güvenilir barkod yoksa null (rawValue null / boş / geçersiz)', () {
      final c = BarcodeCapture(
        barcodes: [
          _b(BarcodeFormat.ean13, null, merkez: merkez),
          _b(BarcodeFormat.code128, '  ', merkez: merkez),
          _b(BarcodeFormat.ean13, '4006381333932', merkez: merkez),
          _b(BarcodeFormat.itf14, '00012', merkez: merkez),
        ],
        size: boyut,
      );
      expect(BarkodServisi.kameraOkumasiniSec(c), isNull);
      expect(BarkodServisi.kameraOkumasiniSec(const BarcodeCapture()), isNull);
    });
  });

  group('tarayiciOlustur — ortak kamera ayarı', () {
    test('varsayılan: 9 market formatı, ITF ailesi itf14, otomatik ışık kapalı', () {
      final c = BarkodServisi.tarayiciOlustur(autoStart: false);
      addTearDown(c.dispose);
      expect(c.formats, BarkodServisi.marketFormatlari);
      expect(c.formats, contains(BarcodeFormat.itf14));
      expect(c.formats, hasLength(9));
      expect(c.autoTorch, isFalse);
      expect(c.autoStart, isFalse);
      expect(c.cameraResolution, const Size(1920, 1080));
    });

    test('QR ekranları yalnız QR okur; otomatik ışık açılabilir', () {
      final c = BarkodServisi.tarayiciOlustur(
          autoStart: false, formats: BarkodServisi.qrFormatlari, otomatikIsik: true);
      addTearDown(c.dispose);
      expect(c.formats, [BarcodeFormat.qrCode]);
      expect(c.autoTorch, isTrue);
    });
  });
}
