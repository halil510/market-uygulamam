// TEK SEFERLİK CANLI DENEME (normal test takımına girmez: tool/ altında).
// Fatura okuma hattını BU BİLGİSAYARDA uygulamaya girilmiş Gemini anahtarıyla
// gerçekten çalıştırır. Anahtar ekrana YAZILMAZ; gerçek veritabanına
// dokunulmaz (loglar bellekte geçici veritabanına gider).
//
//   flutter test tool/fatura_canli_test.dart --dart-define=FATURA=<yol>
// ignore_for_file: avoid_print, depend_on_referenced_packages, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_secure_storage_windows/flutter_secure_storage_windows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/cekirdek/utils/urun_oneri.dart';
import 'package:market_plus/servisler/ai/ai_model_secici.dart';
import 'package:market_plus/servisler/ai/ai_urun_ekle_servisi.dart';
import 'package:market_plus/servisler/ai/ai_vision_servisi.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CANLI: fatura okuma', () async {
    // Test ortamı internet isteklerini engeller → gerçek ağı aç.
    HttpOverrides.global = null;

    final appDir = '${Platform.environment['APPDATA']}\\BarkoPro\\BarkoPro';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => appDir,
        );
    // Eski (Credential Manager) depo kanalı: boş — taşıma yapılmasın.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
    // Uygulamanın Windows şifreli deposu (DPAPI, aynı kullanıcı).
    FlutterSecureStoragePlatform.instance = FlutterSecureStorageWindows();

    // Masaüstünde seçili özel AI modeli varsa onu da kullan.
    final prefs = File('$appDir\\shared_preferences.json');
    final ayar = <String, Object>{};
    if (prefs.existsSync()) {
      final j = jsonDecode(prefs.readAsStringSync()) as Map<String, dynamic>;
      final m = j['flutter.${AiModelSecici.ayarAnahtari}'];
      if (m is String) ayar[AiModelSecici.ayarAnahtari] = m;
    }
    SharedPreferences.setMockInitialValues(ayar);

    sqfliteFfiInit();
    final gecici = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await gecici.execute(
        'CREATE TABLE app_log (id INTEGER PRIMARY KEY, seviye TEXT, mesaj TEXT, '
        'hata TEXT, yigin TEXT, ek TEXT, zaman TEXT)');
    Veritabani.testVeritabani = gecici;

    const yol = String.fromEnvironment('FATURA');
    print('=== CANLI FATURA DENEMESİ ===');
    print('Dosya: $yol (${File(yol).existsSync() ? '${File(yol).lengthSync()} bayt' : 'YOK'})');
    final v = AiVisionServisi();
    print('Anahtar girilmiş: ${await v.apiKeyVarMi()}');
    print('Model sırası: ${(await AiModelSecici.adaylar()).join(', ')}');

    final sw = Stopwatch()..start();
    final satirlar = await v.faturaFotografindanUrunCikar(File(yol));
    print('Süre: ${sw.elapsed.inSeconds} sn — satır: ${satirlar.length}');
    print('Neden (sonHata): ${v.sonHata ?? '-'}');
    final ai = AiUrunEkleServisi();
    for (final s in satirlar) {
      final m = ai.ocrSatiriniCevir(s);
      print('FORMA: $m');
      final f = faturaFiyatiSatirdan(m);
      print('ADET : ${f.ad} | koli içi ${f.koliIci} (${f.koliIciKaynak}) | '
          'alış ${f.adetFiyati} / KDV dahil ${f.adetFiyatiKdvDahil} | ${f.hesap ?? ''} | ${f.uyari ?? ''}');
    }
    final haritalar = satirlar.map(ai.ocrSatiriniCevir).toList();
    print('ARA TOPLAM: ${v.sonAraToplam} | SAĞLAMA: '
        '${faturaToplamUyarisi(haritalar, v.sonAraToplam) ?? 'tutuyor'}');
    for (final l in await gecici.query('app_log')) {
      print('LOG  : ${l['mesaj']} | ${(l['hata'] ?? '').toString().split('\n').first}');
    }
    print('=== BİTTİ ===');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
