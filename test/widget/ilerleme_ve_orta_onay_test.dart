// test/widget/ilerleme_ve_orta_onay_test.dart
//
// Ortak ilerleme penceresi (IlerlemePenceresi) ve ortadaki kısa onay
// (OrtaOnay / BildirimServisi.tamam) — 2026-11-24.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/bildirim_servisi.dart';
import 'package:market_plus/widgetlar/ortak/ilerleme_penceresi.dart';
import 'package:market_plus/widgetlar/ortak/orta_onay.dart';

Widget _uygulama(Widget Function(BuildContext) govde) => MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => Center(child: govde(c)))),
    );

/// İlerleme penceresi açıkken pumpAndSettle KULLANILMAZ: süresi belirsiz
/// çubuk sürekli hareket eder, "durulma" hiç gelmez. Sabit süre beklenir
/// (sayfa geçişi 300 ms'den kısa).
Future<void> _bekle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

/// Ortadaki onayın süresini gerçek akıştaki gibi kare kare ilerletir
/// (tek büyük zaman atlaması animasyon karelerini atlar).
Future<void> _onayBitene(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('IlerlemeDurumu', () {
    test('binlik ayırıcı', () {
      expect(IlerlemeDurumu.binlik(0), '0');
      expect(IlerlemeDurumu.binlik(999), '999');
      expect(IlerlemeDurumu.binlik(1240), '1.240');
      expect(IlerlemeDurumu.binlik(1234567), '1.234.567');
      expect(IlerlemeDurumu.binlik(-1500), '-1.500');
    });

    test('oran ve sayı metni', () {
      const d = IlerlemeDurumu(islenen: 1240, toplam: 3000);
      expect(d.oran, closeTo(0.4133, 0.001));
      expect(d.sayiMetni, '1.240 / 3.000 · %41');
    });

    test('toplam bilinmiyorsa belirsiz (null oran, boş metin)', () {
      const d = IlerlemeDurumu(islenen: 5);
      expect(d.oran, isNull);
      expect(d.sayiMetni, '');
    });

    test('taşma olmaz: işlenen toplamı geçerse %100', () {
      const d = IlerlemeDurumu(islenen: 12, toplam: 10);
      expect(d.oran, 1.0);
      expect(d.sayiMetni, '10 / 10 · %100');
    });
  });

  group('IlerlemePenceresi', () {
    testWidgets('açılır, ilerlemeyi gösterir, kapat() ile kapanır', (t) async {
      late IlerlemePenceresi p;
      await t.pumpWidget(_uygulama((c) => ElevatedButton(
            onPressed: () => p = IlerlemePenceresi.ac(c,
                baslik: 'Ürünler içe alınıyor', asama: 'Excel dosyası okunuyor…'),
            child: const Text('başlat'),
          )));
      await t.tap(find.text('başlat'));
      await _bekle(t);
      expect(find.text('Ürünler içe alınıyor'), findsOneWidget);
      expect(find.text('Excel dosyası okunuyor…'), findsOneWidget);

      p.guncelle(1240, 3000, asama: 'Kaydediliyor', ayrinti: 'Çikolata Gofret');
      await t.pump();
      expect(find.text('1.240 / 3.000 · %41'), findsOneWidget);
      expect(find.text('Kaydediliyor'), findsOneWidget);
      expect(find.text('Çikolata Gofret'), findsOneWidget);
      final cubuk = t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(cubuk.value, closeTo(0.4133, 0.001));

      p.kapat();
      await _bekle(t);
      expect(find.text('Ürünler içe alınıyor'), findsNothing);
      expect(find.text('başlat'), findsOneWidget, reason: 'alttaki ekran yerinde kalmalı');
    });

    testWidgets('uzun / kısa ürün adı ve aşama değişince pencere boyutu DEĞİŞMEZ', (t) async {
      late IlerlemePenceresi p;
      await t.pumpWidget(_uygulama((c) => ElevatedButton(
            onPressed: () => p = IlerlemePenceresi.ac(c,
                baslik: 'Ürünler içe alınıyor', asama: 'Excel dosyası okunuyor…'),
            child: const Text('başlat'),
          )));
      await t.tap(find.text('başlat'));
      await _bekle(t);
      Size boyut() => t.getSize(find.byType(AlertDialog));
      final ilk = boyut();

      p.guncelle(10, 3000, asama: 'Satırlar kontrol ediliyor');
      await t.pump();
      expect(boyut(), ilk);

      p.guncelle(20, 3000, asama: 'Kaydediliyor', ayrinti: 'Su');
      await t.pump();
      expect(boyut(), ilk);

      p.guncelle(30, 3000,
          asama: 'Kaydediliyor',
          ayrinti: 'ÇOK UZUN ÜRÜN ADI ÇİKOLATALI FINDIKLI KREMALI GOFRET '
              'AİLE BOYU 12 Lİ PAKET KAMPANYALI SÜPER EKONOMİK 1500 GR');
      await t.pump();
      expect(boyut(), ilk);
      expect(t.takeException(), isNull, reason: 'taşma (overflow) olmamalı');

      p.kapat();
      await _bekle(t);
    });

    testWidgets('geri tuşu pencereyi KAPATMAZ (yarım içe alma olmasın)', (t) async {
      late IlerlemePenceresi p;
      await t.pumpWidget(_uygulama((c) => ElevatedButton(
            onPressed: () => p = IlerlemePenceresi.ac(c, baslik: 'İşlem'),
            child: const Text('başlat'),
          )));
      await t.tap(find.text('başlat'));
      await _bekle(t);
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      await nav.maybePop();
      await _bekle(t);
      expect(find.text('İşlem'), findsOneWidget);
      // Dışına dokunma da kapatmaz.
      await t.tapAt(const Offset(5, 5));
      await _bekle(t);
      expect(find.text('İşlem'), findsOneWidget);
      p.kapat();
      await _bekle(t);
      expect(find.text('İşlem'), findsNothing);
    });

    testWidgets('kapat() iki kez çağrılırsa alttaki ekranı kapatmaz', (t) async {
      late IlerlemePenceresi p;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                builder: (c2) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => p = IlerlemePenceresi.ac(c2, baslik: 'İşlem'),
                    child: const Text('ikinci ekran'),
                  ),
                ),
              )),
              child: const Text('ilk ekran'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('ilk ekran'));
      await _bekle(t);
      await t.tap(find.text('ikinci ekran'));
      await _bekle(t);
      p.kapat();
      p.kapat();
      p.guncelle(1, 2); // kapandıktan sonra güncelleme sessizce yok sayılır
      await _bekle(t);
      expect(find.text('İşlem'), findsNothing);
      expect(find.text('ikinci ekran'), findsOneWidget);
      expect(p.kapandi, isTrue);
    });

    testWidgets('üstünde başka pencere varken kapat() yalnız kendini kaldırır', (t) async {
      late IlerlemePenceresi p;
      late BuildContext ctx;
      await t.pumpWidget(_uygulama((c) {
        ctx = c;
        return const Text('ana');
      }));
      p = IlerlemePenceresi.ac(ctx, baslik: 'İşlem');
      await _bekle(t);
      showDialog<void>(
          context: ctx,
          builder: (_) => const AlertDialog(content: Text('üstteki pencere')));
      await _bekle(t);
      p.kapat();
      await _bekle(t);
      expect(find.text('İşlem'), findsNothing);
      expect(find.text('üstteki pencere'), findsOneWidget);
    });
  });

  group('OrtaOnay / BildirimServisi.tamam', () {
    testWidgets('ortada görünür ve ~1,3 sn sonra kendiliğinden kaybolur', (t) async {
      await t.pumpWidget(_uygulama((c) => ElevatedButton(
            onPressed: () => BildirimServisi.tamam(c, 'Ürün güncellendi', altMesaj: 'Fiş No: 12'),
            child: const Text('kaydet'),
          )));
      await t.tap(find.text('kaydet'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Ürün güncellendi'), findsOneWidget);
      expect(find.text('Fiş No: 12'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(OrtaOnay.sonMesaj, 'Ürün güncellendi — Fiş No: 12');
      // Alt bildirim (SnackBar) kullanılmaz.
      expect(find.byType(SnackBar), findsNothing);

      await _onayBitene(t);
      await t.pump();
      expect(find.text('Ürün güncellendi'), findsNothing);
    });

    testWidgets('dokunmayı engellemez', (t) async {
      var sayac = 0;
      await t.pumpWidget(_uygulama((c) => Column(mainAxisSize: MainAxisSize.min, children: [
            ElevatedButton(
                onPressed: () => BildirimServisi.tamam(c, 'Kaydedildi'),
                child: const Text('göster')),
            ElevatedButton(onPressed: () => sayac++, child: const Text('say')),
          ])));
      await t.tap(find.text('göster'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Kaydedildi'), findsOneWidget);
      await t.tap(find.text('say'), warnIfMissed: false);
      expect(sayac, 1);
      await _onayBitene(t);
      await t.pump();
    });

    testWidgets('çağrıdan hemen sonra ekran kapansa da görünür kalır', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                builder: (c2) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      BildirimServisi.tamam(c2, 'Cari eklendi');
                      Navigator.of(c2).pop();
                    },
                    child: const Text('kaydet'),
                  ),
                ),
              )),
              child: const Text('liste'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('liste'));
      await t.pumpAndSettle();
      await t.tap(find.text('kaydet'));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('liste'), findsOneWidget);
      expect(find.text('Cari eklendi'), findsOneWidget);
      await _onayBitene(t);
      await t.pump();
      expect(find.text('Cari eklendi'), findsNothing);
    });

    testWidgets('üst üste iki onay: yalnız sonuncusu görünür', (t) async {
      late BuildContext ctx;
      await t.pumpWidget(_uygulama((c) {
        ctx = c;
        return const SizedBox();
      }));
      BildirimServisi.tamam(ctx, 'Birinci');
      await t.pump(const Duration(milliseconds: 200));
      BildirimServisi.tamam(ctx, 'İkinci');
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Birinci'), findsNothing);
      expect(find.text('İkinci'), findsOneWidget);
      await _onayBitene(t);
      await t.pump();
      expect(find.text('İkinci'), findsNothing);
    });

    testWidgets('ağaç kapanırsa bekleyen zamanlayıcı kalmaz', (t) async {
      late BuildContext ctx;
      await t.pumpWidget(_uygulama((c) {
        ctx = c;
        return const SizedBox();
      }));
      BildirimServisi.tamam(ctx, 'Kaydedildi');
      await t.pump(const Duration(milliseconds: 100));
      // Uygulama ağacı değişir (ör. test sonu / çıkış) — hata/zamanlayıcı kalmamalı.
      await t.pumpWidget(const SizedBox());
      await _onayBitene(t);
    });
  });
}
