// TeraziServisi + ayarlar — deneme terazisiyle uçtan uca (cihazsız).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/terazi/etiket_barkod_bicimi.dart';
import 'package:market_plus/cekirdek/terazi/terazi_protokolleri.dart';
import 'package:market_plus/servisler/terazi/baglanti/deneme_terazisi.dart';
import 'package:market_plus/servisler/terazi/baglanti/windows_seri_port.dart';
import 'package:market_plus/servisler/terazi/terazi_ayarlari.dart';
import 'package:market_plus/servisler/terazi/terazi_servisi.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [kosul] sağlanana kadar (en fazla [sure]) bekler.
Future<void> bekle(
  bool Function() kosul, {
  Duration sure = const Duration(seconds: 4),
}) async {
  final son = DateTime.now().add(sure);
  while (!kosul()) {
    if (DateTime.now().isAfter(son)) {
      fail(
        'Koşul ${sure.inMilliseconds} ms içinde sağlanmadı: ${TeraziServisi().durum.value.baglanti} '
        '${TeraziServisi().durum.value.tartim.kg} ${TeraziServisi().durum.value.tartim.neden} '
        '${TeraziServisi().durum.value.mesaj}',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = TeraziServisi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
    DenemeTerazisi.oynamaSuresi = const Duration(milliseconds: 150);
    DenemeTerazisi.agirlikKoy(0);
  });

  tearDown(() async {
    await s.durdur();
    s.testIcinSifirla();
  });

  group('TeraziAyarlari', () {
    test('JSON gidiş-dönüş', () {
      const a = TeraziAyarlari(
        baglanti: TeraziBaglantiTuru.ag,
        agAdres: '192.168.1.50',
        agPort: 4001,
        protokol: TeraziProtokolu.cas,
        mod: TeraziCalismaModu.sorgu,
        baud: 4800,
        parite: SeriParite.cift,
        veriBiti: 7,
        minKg: 0.04,
        kapasiteKg: 15,
      );
      final b = TeraziAyarlari.fromJson(a.toJson());
      expect(b.toJson(), a.toJson());
    });

    test('bozuk / eksik kayıt: varsayılan; geçersiz ayar: canlı terazi KAPALI açılır', () {
      expect(TeraziAyarlari.fromJson('x').baglanti, TeraziBaglantiTuru.kapali);
      expect(
        TeraziAyarlari.fromJson({'baglanti': 'yokboyle'}).baglanti,
        TeraziBaglantiTuru.kapali,
      );
      // Ağ seçili ama IP yok → kapalı açılır (kasa boşuna bağlanmaya uğraşmaz).
      expect(
        TeraziAyarlari.fromJson({'baglanti': 'ag', 'agAdres': ''}).baglanti,
        TeraziBaglantiTuru.kapali,
      );
    });

    test('denetim', () {
      expect(const TeraziAyarlari().denetle(), isNull);
      expect(
        const TeraziAyarlari(baglanti: TeraziBaglantiTuru.seriPort).denetle(),
        'Port seçin',
      );
      expect(const TeraziAyarlari(baud: 1234).denetle(), isNotNull);
      expect(
        const TeraziAyarlari(minKg: 5, kapasiteKg: 3).denetle(),
        isNotNull,
      );
    });

    test('kaydet / yükle', () async {
      const a = TeraziAyarlari(
        baglanti: TeraziBaglantiTuru.deneme,
        minKg: 0.05,
      );
      await TeraziAyarDeposu.kaydet(a);
      expect((await TeraziAyarDeposu.yukle()).toJson(), a.toJson());
    });
  });

  test('COM port listesi reg çıktısından çözülür, sayıya göre sıralanır', () {
    const cikti = '''
HKEY_LOCAL_MACHINE\\HARDWARE\\DEVICEMAP\\SERIALCOMM
    \\Device\\Silabser0    REG_SZ    COM10
    \\Device\\Serial0    REG_SZ    COM1
    \\Device\\VCP0    REG_SZ    COM3
''';
    expect(comPortlariniCoz(cikti), ['COM1', 'COM3', 'COM10']);
    expect(comPortlariniCoz(''), isEmpty);
  });

  group('Servis — deneme terazisi', () {
    test(
      'açılışta etiket biçimi ayardan uygulanır; canlı kapalıysa bağlanmaz',
      () async {
        const f = EtiketBarkodBicimi(
          onekler: {27},
          kodHane: 5,
          deger: EtiketDegerTuru.fiyat,
        );
        await TeraziAyarDeposu.kaydet(const TeraziAyarlari(etiket: f));
        await s.baslat();
        expect(EtiketBarkodBicimi.aktif, f);
        expect(s.durum.value.baglanti, TeraziBaglantiDurumu.kapali);
      },
    );

    for (final (protokol, mod) in [
      (TeraziProtokolu.cas, TeraziCalismaModu.surekli),
      (TeraziProtokolu.genel, TeraziCalismaModu.surekli),
      (TeraziProtokolu.cas, TeraziCalismaModu.sorgu),
      (TeraziProtokolu.toledo8217, TeraziCalismaModu.sorgu),
    ]) {
      test(
        '${protokol.name} / ${mod.name}: oynuyor → SABİT → kilit → boşalt',
        () async {
          final h = await s.ayarlariKaydet(
            TeraziAyarlari(
              baglanti: TeraziBaglantiTuru.deneme,
              protokol: protokol,
              mod: mod,
              sorguAraligiMs: 100,
            ),
          );
          expect(h, isNull);
          DenemeTerazisi.agirlikKoy(1.25);
          await bekle(
            () =>
                s.durum.value.veriVar &&
                s.durum.value.tartim.kabulEdilebilir &&
                s.durum.value.tartim.kg == 1.25,
          );
          expect(s.hamGunluk.value, isNotEmpty);

          s.kabulEdildi(1.25);
          expect(s.durum.value.tartim.kabulEdilebilir, isFalse);
          await Future<void>.delayed(const Duration(milliseconds: 400));
          expect(
            s.durum.value.tartim.kabulEdilebilir,
            isFalse,
            reason: 'boşaltılmadan tekrar alınmamalı',
          );
          expect(s.durum.value.tartim.neden, 'Önce teraziyi boşaltın');

          DenemeTerazisi.agirlikKoy(0);
          await bekle(
            () =>
                s.durum.value.tartim.neden == 'Terazi boş' &&
                !s.durum.value.tartim.kilitli,
          );
          DenemeTerazisi.agirlikKoy(0.75);
          await bekle(
            () =>
                s.durum.value.tartim.kabulEdilebilir &&
                s.durum.value.tartim.kg == 0.75,
          );
        },
      );
    }

    test('canlı terazi kapatılınca bağlantı kesilir, durum kapalı', () async {
      await s.ayarlariKaydet(
        const TeraziAyarlari(baglanti: TeraziBaglantiTuru.deneme),
      );
      DenemeTerazisi.agirlikKoy(1);
      await bekle(() => s.durum.value.veriVar);
      await s.ayarlariKaydet(const TeraziAyarlari());
      expect(s.durum.value.baglanti, TeraziBaglantiDurumu.kapali);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(
        s.durum.value.baglanti,
        TeraziBaglantiDurumu.kapali,
        reason: 'geç gelen veri durumu açmamalı',
      );
    });

    test('ağ terazisine bağlanamazsa hata durumu, kasa durmaz', () async {
      // Boş bir porta bağlanmayı dene (dinleyen yok → reddedilir).
      final sunucu = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = sunucu.port;
      await sunucu.close();
      await s.ayarlariKaydet(
        TeraziAyarlari(
          baglanti: TeraziBaglantiTuru.ag,
          agAdres: '127.0.0.1',
          agPort: port,
        ),
      );
      await bekle(() => s.durum.value.baglanti == TeraziBaglantiDurumu.hata);
      expect(s.durum.value.mesaj, contains('bağlanamadı'));
      expect(s.durum.value.veriVar, isFalse);
    });

    test('ağ terazisi: veri gelir, sonra susarsa "cevap yok"', () async {
      final sunucu = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      Socket? istemci;
      sunucu.listen((c) {
        istemci = c;
        c.add('ST,GS,+  2.000kg\r\n'.codeUnits);
      });
      await s.ayarlariKaydet(
        TeraziAyarlari(
          baglanti: TeraziBaglantiTuru.ag,
          agAdres: '127.0.0.1',
          agPort: sunucu.port,
          protokol: TeraziProtokolu.cas,
          zamanAsimiMs: 600,
        ),
      );
      await bekle(
        () => s.durum.value.veriVar && s.durum.value.tartim.kg == 2.0,
      );
      await bekle(
        () => s.durum.value.baglanti == TeraziBaglantiDurumu.cevapYok,
      );
      await istemci?.close();
      await sunucu.close();
    });

    test('geçersiz ayar kaydedilmez', () async {
      final h = await s.ayarlariKaydet(
        const TeraziAyarlari(baglanti: TeraziBaglantiTuru.ag),
      );
      expect(h, isNotNull);
      expect(
        (await TeraziAyarDeposu.yukle()).baglanti,
        TeraziBaglantiTuru.kapali,
      );
    });
  });
}
