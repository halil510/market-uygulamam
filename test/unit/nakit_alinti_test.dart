import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/nakit_alinti.dart';

void main() {
  group('nakitAlintiDogrula (Hızlı Satış Nakit Ödeme)', () {
    test('boş bırakılırsa tam tutar alınmış sayılır', () {
      final s = nakitAlintiDogrula('', 100);
      expect(s.gecerli, isTrue);
      expect(s.tutar, 100);
    });

    test('tam tutar ve fazlası (para üstü) kabul edilir', () {
      expect(nakitAlintiDogrula('100', 100).tutar, 100);
      expect(nakitAlintiDogrula('150,50', 100).tutar, 150.5);
      expect(nakitAlintiDogrula('100.00', 100).tutar, 100);
    });

    test('eksik tutar reddedilir — kasa açığı oluşmaz', () {
      final s = nakitAlintiDogrula('50', 100);
      expect(s.gecerli, isFalse);
      expect(s.hata, contains('eksik'));
    });

    test('0 reddedilir (satış kaydı, kasa hareketi yok olmasın)', () {
      expect(nakitAlintiDogrula('0', 100).gecerli, isFalse);
      expect(nakitAlintiDogrula('0,00', 100).gecerli, isFalse);
    });

    test('"1.500" tek noktalı yazım 1,5 sayılır → 1500 TL satışta reddedilir', () {
      expect(nakitAlintiDogrula('1.500', 1500).gecerli, isFalse);
      expect(nakitAlintiDogrula('1500', 1500).gecerli, isTrue);
    });

    test('okunamayan metin reddedilir', () {
      expect(nakitAlintiDogrula(',', 100).gecerli, isFalse);
      expect(nakitAlintiDogrula('..', 100).gecerli, isFalse);
    });

    test('kuruş yuvarlama: 99,999 → 100,00 kabul', () {
      expect(nakitAlintiDogrula('99,999', 100).gecerli, isTrue);
      expect(nakitAlintiDogrula('99,99', 100).gecerli, isFalse);
    });
  });
}
