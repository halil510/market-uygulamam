// Canlı terazi çekirdeği — protokol çözücüler + tartım değerlendirici.
// Cihaz olmadan: gerçek terazilerin çerçeve biçimleriyle.
import 'dart:convert' show latin1;

import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/terazi/tartim_degerlendirici.dart';
import 'package:market_plus/cekirdek/terazi/terazi_okuma.dart';
import 'package:market_plus/cekirdek/terazi/terazi_protokolleri.dart';

List<int> b(String s) => latin1.encode(s);

void main() {
  group('Genel protokol', () {
    test('sayı + kg, CRLF ile biter; sabitlik bilgisi yok → null', () {
      final c = TeraziCozucu(TeraziProtokolu.genel).besle(b('  1.250 kg\r\n'));
      expect(c.okumalar, hasLength(1));
      expect(c.okumalar.first.kg, 1.25);
      expect(c.okumalar.first.sabit, isNull);
    });

    test('parça parça gelen çerçeve birleştirilir', () {
      final z = TeraziCozucu(TeraziProtokolu.genel);
      expect(z.besle(b('  1.2')).okumalar, isEmpty);
      expect(z.besle(b('50kg')).okumalar, isEmpty);
      final c = z.besle(b('\r'));
      expect(c.okumalar.single.kg, 1.25);
    });

    test('gram birimi kg\'a çevrilir; virgüllü ondalık okunur', () {
      expect(TeraziCozucu.metinCoz('450 g')!.kg, 0.45);
      expect(TeraziCozucu.metinCoz('0,750kg')!.kg, 0.75);
    });

    test('pound (lb) reddedilir — yanlış kg olmasın', () {
      expect(TeraziCozucu.metinCoz('2.50 lb'), isNull);
    });

    test('eksi ağırlık işaretlenir', () {
      final o = TeraziCozucu.metinCoz('-  0.015kg')!;
      expect(o.kg, -0.015);
      expect(o.eksi, isTrue);
    });

    test('aşırı yük çerçevesi ağırlık vermez', () {
      final o = TeraziCozucu.metinCoz('OL,GS,+  --.---kg')!;
      expect(o.asiriYuk, isTrue);
      expect(o.kg, isNull);
    });

    test('birden çok sayıda birimli olan seçilir (net, dara değil)', () {
      final o = TeraziCozucu.metinCoz('N 01 1.250kg T 0.100kg')!;
      expect(o.kg, 1.25);
    });

    test('sonu gelmeyen çöp tampon taşırmaz', () {
      final z = TeraziCozucu(TeraziProtokolu.genel);
      z.besle(List.filled(500, 0x41));
      expect(z.besle(b('0.500kg\r')).okumalar.single.kg, 0.5);
    });

    test('sayı olmayan çerçeve okuma üretmez', () {
      expect(
        TeraziCozucu(TeraziProtokolu.genel).besle(b('HELLO\r\n')).okumalar,
        isEmpty,
      );
    });
  });

  group('CAS', () {
    test('ST = sabit, US = oynuyor', () {
      final z = TeraziCozucu(TeraziProtokolu.cas);
      final c = z.besle(b('US,GS,+  1.240kg\r\nST,GS,+  1.250kg\r\n'));
      expect(c.okumalar.map((o) => o.sabit), [false, true]);
      expect(c.okumalar.last.kg, 1.25);
    });

    test('sorgu el sıkışması: ACK gelince DC1 yollanır', () {
      final c = TeraziCozucu(TeraziProtokolu.cas).besle(const [0x06]);
      expect(c.gonderilecek, [0x11]);
      expect(TeraziProtokolu.cas.sorguKomutu, [0x05]);
    });
  });

  group('Mettler Toledo 8217', () {
    test('STX 01.250 CR → sabit 1,250 kg', () {
      final c = TeraziCozucu(TeraziProtokolu.toledo8217)
          .besle([0x02, ...b('01.250'), 0x0D]);
      expect(c.okumalar.single.kg, 1.25);
      expect(c.okumalar.single.sabit, isTrue);
    });

    test('durum çerçevesi: hareket / aşırı yük / sıfırın altı', () {
      final z = TeraziCozucu(TeraziProtokolu.toledo8217);
      final hareket = z.besle([0x02, 0x3F, 0x21, 0x0D]).okumalar.single;
      expect(hareket.kg, isNull);
      expect(hareket.sabit, isFalse);
      final asiri = z.besle([0x02, 0x3F, 0x22, 0x0D]).okumalar.single;
      expect(asiri.asiriYuk, isTrue);
      final eksi = z.besle([0x02, 0x3F, 0x24, 0x0D]).okumalar.single;
      expect(eksi.eksi, isTrue);
      expect(TeraziProtokolu.toledo8217.sorguKomutu, [0x57]);
    });
  });

  group('TartimDegerlendirici — sıfır hata kuralları', () {
    TartimOkuma o(double? kg, {bool? sabit, bool asiri = false}) =>
        TartimOkuma(kg: kg, sabit: sabit, asiriYuk: asiri);

    test('terazi sabit derse hemen kabul', () {
      final d = TartimDegerlendirici();
      expect(d.ekle(o(1.25, sabit: true)).kabulEdilebilir, isTrue);
    });

    test('oynuyor (US) kabul edilmez', () {
      final d = TartimDegerlendirici();
      final s = d.ekle(o(1.25, sabit: false));
      expect(s.kabulEdilebilir, isFalse);
      expect(s.neden, 'Ürün oynuyor');
    });

    test('sabitlik bilgisi yoksa art arda 3 aynı okuma gerekir', () {
      final d = TartimDegerlendirici();
      expect(d.ekle(o(1.25)).kabulEdilebilir, isFalse);
      expect(d.ekle(o(1.25)).kabulEdilebilir, isFalse);
      expect(d.ekle(o(1.2502)).kabulEdilebilir, isTrue); // tolerans içinde
      expect(d.ekle(o(1.30)).kabulEdilebilir, isFalse); // değişti
    });

    test(
      'boş terazi (min altı), kapasite üstü, aşırı yük, eksi reddedilir',
      () {
        final d = TartimDegerlendirici(minKg: 0.02, kapasiteKg: 15);
        expect(d.ekle(o(0.005, sabit: true)).neden, 'Terazi boş');
        expect(d.ekle(o(16, sabit: true)).neden, 'Aşırı yük');
        expect(d.ekle(o(null, asiri: true)).neden, 'Aşırı yük');
        expect(d.ekle(o(-0.1, sabit: true)).neden, 'Eksi ağırlık');
        expect(
          d.ekle(o(0.02, sabit: true)).kabulEdilebilir,
          isTrue,
        ); // sınırda kabul
      },
    );

    test(
      'SIFIRA DÖNÜŞ KİLİDİ: eklenen tartım terazi boşalmadan tekrar alınamaz',
      () {
        final d = TartimDegerlendirici();
        expect(d.ekle(o(1.25, sabit: true)).kabulEdilebilir, isTrue);
        d.kabulEdildi(1.25);
        final s = d.ekle(o(1.25, sabit: true));
        expect(s.kabulEdilebilir, isFalse);
        expect(s.kilitli, isTrue);
        expect(s.neden, 'Önce teraziyi boşaltın');
        // Başka ürün de konsa (boşaltmadan) alınmaz.
        expect(d.ekle(o(2.0, sabit: true)).kabulEdilebilir, isFalse);
        // Boşaldı → kilit kalkar, yeni tartım alınır.
        expect(d.ekle(o(0.0, sabit: true)).kilitli, isFalse);
        expect(d.ekle(o(1.25, sabit: true)).kabulEdilebilir, isTrue);
      },
    );
  });
}
