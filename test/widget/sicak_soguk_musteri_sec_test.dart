// Sıcak/Soğuk Satış "Müşteri Seç": diyalog, Cariler ekranı hiç açılmamış olsa
// da kayıtlı müşterileri listeler.
//
// Regresyon (telefon turu, 2026-12-01): carilerProvider kendiliğinden kapandığı
// için ref.read(...).musteriler henüz yüklenmemiş BOŞ liste dönüyor, diyalog
// bomboş açılıyordu.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/ekranlar/satis/sicak_soguk_satis_ekrani.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../helper/test_initializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
    await db.insert('cari', {
      'unvan': 'Ayşe Market',
      'cari_tipi': 'Müşteri',
      'aktif': 1,
      'is_deleted': 0,
      'bakiye': 0.0,
    });
  });
  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Veritabani.testVeritabani = null;
    await db.close();
  });

  testWidgets('Müşteri Seç diyaloğu kayıtlı müşteriyi listeler (Cariler açılmadan)', (t) async {
    await t.pumpWidget(const ProviderScope(
      child: MaterialApp(home: SicakSogukSatisEkrani(tip: SatisTipi.soguk)),
    ));
    // Gerçek (ffi) DB sorguları sahte saatte ilerlemez: runAsync ile beklenir.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    await t.tap(find.text('Müşteri Seç'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Ayşe Market'), findsOneWidget);
  });
}
