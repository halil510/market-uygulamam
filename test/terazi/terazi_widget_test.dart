// Canlı tartım şeridi (kasa kg penceresi) + "Teraziden al" düğmesi + ayar ekranı.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/terazi/tartim_degerlendirici.dart';
import 'package:market_plus/ekranlar/ayarlar/terazi_ayar_ekrani.dart';
import 'package:market_plus/servisler/terazi/terazi_ayarlari.dart';
import 'package:market_plus/servisler/terazi/terazi_servisi.dart';
import 'package:market_plus/widgetlar/terazi/canli_tartim_seridi.dart';
import 'package:market_plus/widgetlar/terazi/terazi_al_dugmesi.dart';
import 'package:shared_preferences/shared_preferences.dart';

TeraziAnlikDurum bagli(
  double? kg, {
  bool sabit = true,
  bool kabul = true,
  bool kilitli = false,
  String? neden,
}) => TeraziAnlikDurum(
  baglanti: TeraziBaglantiDurumu.bagli,
  tartim: TartimDurumu(
    kg: kg,
    sabit: sabit,
    kabulEdilebilir: kabul,
    kilitli: kilitli,
    neden: neden,
  ),
);

void main() {
  final s = TeraziServisi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    s.testIcinAyar = const TeraziAyarlari(baglanti: TeraziBaglantiTuru.deneme);
  });
  tearDown(() => s.testIcinSifirla());

  Widget sar(Widget w) => MaterialApp(home: Scaffold(body: w));

  testWidgets('canlı terazi kapalıysa şerit çizilmez', (t) async {
    s.testIcinAyar = const TeraziAyarlari();
    await t.pumpWidget(sar(CanliTartimSeridi(onSabit: (_) {})));
    expect(find.byKey(const ValueKey('canli_tartim_seridi')), findsNothing);
  });

  testWidgets(
    'sabit ağırlık BİR kez bildirilir; oynayınca tekrar bildirilebilir',
    (t) async {
      final gelen = <double>[];
      await t.pumpWidget(sar(CanliTartimSeridi(onSabit: gelen.add)));

      s.durum.value = bagli(
        1.25,
        sabit: false,
        kabul: false,
        neden: 'Ürün oynuyor',
      );
      await t.pump();
      expect(find.text('Ürün oynuyor'), findsOneWidget);
      expect(gelen, isEmpty);

      s.durum.value = bagli(1.25);
      await t.pump();
      expect(find.text('SABİT'), findsOneWidget);
      expect(find.text('1,250 kg'), findsOneWidget);
      expect(gelen, [1.25]);

      // Aynı sabit değer tekrar gelince ikinci kez bildirilmez.
      s.durum.value = bagli(1.25);
      await t.pump();
      expect(gelen, [1.25]);

      // Kilitliyken (eklendi) bildirilmez; terazi boşalıp aynı ağırlık
      // yeniden konunca bildirilir.
      s.durum.value = bagli(
        1.25,
        kabul: false,
        kilitli: true,
        neden: 'Önce teraziyi boşaltın',
      );
      await t.pump();
      s.durum.value = bagli(0, kabul: false, neden: 'Terazi boş');
      await t.pump();
      s.durum.value = bagli(1.25);
      await t.pump();
      expect(gelen, [1.25, 1.25]);
    },
  );

  testWidgets('bağlantı yoksa "elle girin" yazar, bildirim yapmaz', (t) async {
    final gelen = <double>[];
    await t.pumpWidget(sar(CanliTartimSeridi(onSabit: gelen.add)));
    s.durum.value = const TeraziAnlikDurum(
      baglanti: TeraziBaglantiDurumu.cevapYok,
    );
    await t.pump();
    expect(find.text('Terazi cevap vermiyor — elle girin'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(gelen, isEmpty);
  });

  testWidgets('gram birimli üründe gösterim gram', (t) async {
    await t.pumpWidget(sar(CanliTartimSeridi(gram: true, onSabit: (_) {})));
    s.durum.value = bagli(0.45);
    await t.pump();
    expect(find.text('450 g'), findsOneWidget);
  });

  testWidgets('Teraziden al: sabit ağırlığı kutuya yazar (KG ve GRAM)', (
    t,
  ) async {
    final kg = TextEditingController();
    final gr = TextEditingController();
    var doldu = 0;
    s.durum.value = bagli(1.25);
    await t.pumpWidget(
      sar(
        Column(
          children: [
            TeraziAlDugmesi(birimAdi: 'KG', ctrl: kg, onDoldu: () => doldu++),
            TeraziAlDugmesi(birimAdi: 'Gram', ctrl: gr),
          ],
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('terazi_al_dugmesi')).first);
    await t.tap(find.byKey(const ValueKey('terazi_al_dugmesi')).last);
    expect(kg.text, '1,250');
    expect(gr.text, '1250');
    expect(doldu, 1);
    expect(TeraziAlDugmesi.gosterilsin('Adet'), isFalse);
    expect(TeraziAlDugmesi.gosterilsin('kg'), isTrue);
  });

  testWidgets('Teraziden al: ağırlık oynuyorsa kutuya dokunmaz', (t) async {
    final c = TextEditingController(text: '1');
    s.durum.value = bagli(
      1.25,
      sabit: false,
      kabul: false,
      neden: 'Ürün oynuyor',
    );
    await t.pumpWidget(sar(TeraziAlDugmesi(birimAdi: 'KG', ctrl: c)));
    await t.tap(find.byKey(const ValueKey('terazi_al_dugmesi')));
    await t.pump();
    expect(c.text, '1');
  });

  testWidgets(
    'ayar ekranı açılır; deneme terazisinde protokol alanları görünür',
    (t) async {
      t.view.physicalSize = const Size(1200, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: TeraziAyarEkrani()));
      await t.pump();
      expect(find.text('Etiketli Terazi (barkod)'), findsOneWidget);
      expect(find.text('Canlı Terazi (kablolu)'), findsOneWidget);
      expect(find.text('Protokol (terazi markası)'), findsOneWidget);
      expect(find.text('Canlı Durum'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    },
  );
}
