// Etiketli terazi barkod biçimi — ayarlanabilir önek / kod hanesi / değer türü.
// Varsayılan biçim uygulamanın ESKİ davranışıyla birebir aynı olmalı.
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/barkod_servisi.dart';

String ean13(String on12) {
  var t = 0;
  for (var i = 0; i < 12; i++) {
    t += int.parse(on12[i]) * (i.isEven ? 1 : 3);
  }
  return '$on12${(10 - t % 10) % 10}';
}

void main() {
  tearDown(() => EtiketBarkodBicimi.aktif = EtiketBarkodBicimi.varsayilan);

  group('önek metni', () {
    test('aralık, liste, karışık, boşluklu yazım çözülür', () {
      expect(EtiketBarkodBicimi.oneklerCoz('20-29'), {
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        27,
        28,
        29,
      });
      expect(EtiketBarkodBicimi.oneklerCoz('27, 28,29'), {27, 28, 29});
      expect(EtiketBarkodBicimi.oneklerCoz('21 - 23, 28'), {21, 22, 23, 28});
      expect(EtiketBarkodBicimi.oneklerCoz('27;28'), {27, 28});
    });

    test('20–29 dışı, ters aralık, harf, boş → null', () {
      expect(EtiketBarkodBicimi.oneklerCoz('19-22'), isNull);
      expect(EtiketBarkodBicimi.oneklerCoz('30'), isNull);
      expect(EtiketBarkodBicimi.oneklerCoz('28-21'), isNull);
      expect(EtiketBarkodBicimi.oneklerCoz('2a'), isNull);
      expect(EtiketBarkodBicimi.oneklerCoz('  '), isNull);
    });

    test('metne geri yazım: ardışık olanlar aralık olur', () {
      expect(EtiketBarkodBicimi.varsayilan.onekMetni, '20-29');
      const b = EtiketBarkodBicimi(
        onekler: {21, 27, 28, 29},
        kodHane: 5,
        deger: EtiketDegerTuru.agirlik,
      );
      expect(b.onekMetni, '21, 27-29');
    });
  });

  test('JSON gidiş-dönüş; bozuk kayıt varsayılana düşer', () {
    const b = EtiketBarkodBicimi(
      onekler: {27, 28},
      kodHane: 6,
      deger: EtiketDegerTuru.fiyat,
    );
    expect(EtiketBarkodBicimi.fromJson(b.toJson()), b);
    expect(EtiketBarkodBicimi.fromJson(null), EtiketBarkodBicimi.varsayilan);
    expect(
      EtiketBarkodBicimi.fromJson({
        'onekler': [35],
        'kodHane': 5,
      }),
      EtiketBarkodBicimi.varsayilan,
    );
    expect(
      EtiketBarkodBicimi.fromJson({'onekler': 'x'}),
      EtiketBarkodBicimi.varsayilan,
    );
    expect(
      EtiketBarkodBicimi.fromJson({
        'onekler': [21],
        'kodHane': 7,
      }),
      EtiketBarkodBicimi.varsayilan,
    );
  });

  group('tartimBarkodCoz', () {
    test('varsayılan = eski davranış: 21 00123 00450 → 00123, 450 g', () {
      final t = BarkodServisi.tartimBarkodCoz(ean13('210012300450'))!;
      expect(t.urunKodu, '00123');
      expect(t.miktarGram, 450);
      expect(t.fiyatli, isFalse);
      expect(t.gramHesapla(100), 450);
    });

    test('6 haneli ürün kodu, 4 haneli ağırlık', () {
      const f = EtiketBarkodBicimi(
        onekler: {28},
        kodHane: 6,
        deger: EtiketDegerTuru.agirlik,
      );
      final t = BarkodServisi.tartimBarkodCoz(ean13('280001231250'), bicim: f)!;
      expect(t.urunKodu, '000123');
      expect(t.miktarGram, 1250);
    });

    test('yalnız seçili önekler: 21 artık terazi değil', () {
      const f = EtiketBarkodBicimi(
        onekler: {27, 28},
        kodHane: 5,
        deger: EtiketDegerTuru.agirlik,
      );
      expect(
        BarkodServisi.tartimBarkodCoz(ean13('210012300450'), bicim: f),
        isNull,
      );
      expect(
        BarkodServisi.tartimBarkodCoz(ean13('270012300450'), bicim: f),
        isNotNull,
      );
    });

    test('FİYATLI etiket: değer kuruş, ağırlık kg fiyatından', () {
      const f = EtiketBarkodBicimi(
        onekler: {29},
        kodHane: 5,
        deger: EtiketDegerTuru.fiyat,
      );
      final t = BarkodServisi.tartimBarkodCoz(ean13('290012304500'), bicim: f)!;
      expect(t.fiyatli, isTrue);
      expect(t.etiketTutari, 45.0);
      expect(t.gramHesapla(100.0), 450); // 45 TL ÷ 100 TL/kg = 0,450 kg
      expect(t.gramHesapla(0), isNull); // fiyatsız ürün → hesaplanamaz
    });

    test('aktif biçim ayardan gelir (parametresiz çağrı onu kullanır)', () {
      EtiketBarkodBicimi.aktif = const EtiketBarkodBicimi(
        onekler: {29},
        kodHane: 5,
        deger: EtiketDegerTuru.fiyat,
      );
      expect(
        BarkodServisi.tartimBarkodCoz(ean13('290012304500'))!.fiyatli,
        isTrue,
      );
      expect(BarkodServisi.tartimBarkodCoz(ean13('210012300450')), isNull);
    });

    test('kontrol hanesi hatalı ya da değer 0 → null', () {
      final iyi = ean13('210012300450');
      final bozuk = '${iyi.substring(0, 12)}${(int.parse(iyi[12]) + 1) % 10}';
      expect(BarkodServisi.tartimBarkodCoz(bozuk), isNull);
      expect(BarkodServisi.tartimBarkodCoz(ean13('210012300000')), isNull);
    });
  });
}
