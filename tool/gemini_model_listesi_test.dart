// TEK SEFERLİK: bu bilgisayardaki Gemini anahtarıyla hangi modellerin şu an
// ÇALIŞTIĞINI sorar (anahtar ekrana yazılmaz).
//   flutter test tool/gemini_model_listesi_test.dart
// ignore_for_file: avoid_print, depend_on_referenced_packages, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_secure_storage_windows/flutter_secure_storage_windows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:market_plus/servisler/ai/ai_vision_servisi.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CANLI: Gemini modelleri', () async {
    HttpOverrides.global = null;
    final appDir = '${Platform.environment['APPDATA']}\\BarkoPro\\BarkoPro';
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => appDir);
    m.setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    FlutterSecureStoragePlatform.instance = FlutterSecureStorageWindows();
    SharedPreferences.setMockInitialValues({});

    final key = await AiVisionServisi().apiKeyGetir();
    expect(key, isNotNull);

    final r = await http.get(Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?pageSize=200&key=$key'));
    print('ListModels HTTP ${r.statusCode}');
    final modeller = <String>[];
    if (r.statusCode == 200) {
      for (final x in (jsonDecode(r.body)['models'] as List)) {
        final ad = (x['name'] as String).replaceFirst('models/', '');
        final yontem = (x['supportedGenerationMethods'] as List?)?.cast<String>() ?? [];
        if (yontem.contains('generateContent') && ad.contains('flash')) modeller.add(ad);
      }
    } else {
      print(r.body.split('\n').take(6).join('\n'));
    }
    print('generateContent destekleyen flash modeller: ${modeller.join(', ')}');

    final denenecek = {
      'gemini-2.5-flash-lite', 'gemini-2.5-flash', 'gemini-flash-latest',
      'gemini-flash-lite-latest', 'gemini-2.0-flash', 'gemini-3.8-flash',
      ...modeller.where((x) => !x.contains('preview') && !x.contains('exp') && !x.contains('tts') && !x.contains('image') && !x.contains('live')).take(8),
    };
    for (final ad in denenecek) {
      try {
        final g = GenerativeModel(model: ad, apiKey: key!);
        final c = await g.generateContent([Content.text('Sadece "tamam" yaz.')])
            .timeout(const Duration(seconds: 20));
        print('ÇALIŞIYOR  $ad → ${c.text?.trim()}');
      } catch (e) {
        print('HATA       $ad → ${e.toString().split('\n').first.substring(0, e.toString().split('\n').first.length.clamp(0, 110))}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
