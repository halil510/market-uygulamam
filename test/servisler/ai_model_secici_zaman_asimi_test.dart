// AiModelSecici.uret — zaman aşımında sıradaki model BİR KEZ denenir.
// Masaüstü canlı test 2026-11-27: Google yavaşken fatura görseli ilk modelde
// 45 sn'yi aştı; TimeoutException doğrudan fırlatılıyor, kullanıcı hiçbir
// sonuç alamıyordu.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/ai/ai_model_secici.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const kisa = Duration(milliseconds: 50);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AiModelSecici.modelKaydet(''); // ayar yok, çalışan model unutulsun
  });
  tearDown(() => AiModelSecici.testCagrisi = null);

  test(
    'ilk model zaman aşımına uğrarsa ikinci model denenir ve sonucu döner',
    () async {
      final denenen = <String>[];
      AiModelSecici.testCagrisi = (m) {
        denenen.add(m);
        if (denenen.length == 1) {
          return Completer<String>().future; // hiç bitmez
        }
        return Future.value('{"urunler": []}');
      };
      final sonuc = await AiModelSecici.uret('anahtar', const [], sure: kisa);
      expect(sonuc, '{"urunler": []}');
      expect(denenen.length, 2);
    },
  );

  test(
    'ikinci zaman aşımında durur (bekleme en çok 2 × süre), hata fırlatır',
    () async {
      var sayac = 0;
      AiModelSecici.testCagrisi = (_) {
        sayac++;
        return Completer<String>().future;
      };
      await expectLater(
        AiModelSecici.uret('anahtar', const [], sure: kisa),
        throwsA(isA<TimeoutException>()),
      );
      expect(sayac, 2);
    },
  );

  test('anahtar geçersiz gibi model dışı hata hemen fırlatılır (sıradaki denenmez)', () async {
    var sayac = 0;
    AiModelSecici.testCagrisi = (_) {
      sayac++;
      return Future.error(Exception('API key not valid'));
    };
    await expectLater(
      AiModelSecici.uret('anahtar', const [], sure: kisa),
      throwsException,
    );
    expect(sayac, 1);
  });

  test(
    'kota (429) bir modelde dolunca sıradaki model denenir (kota model başına)',
    () async {
      final denenen = <String>[];
      AiModelSecici.testCagrisi = (m) {
        denenen.add(m);
        if (denenen.length == 1) {
          return Future.error(
            Exception('[429] RESOURCE_EXHAUSTED: Quota exceeded for model'),
          );
        }
        return Future.value('ok');
      };
      expect(await AiModelSecici.uret('anahtar', const [], sure: kisa), 'ok');
      expect(denenen.length, 2);
    },
  );

  test(
    'model kapalıysa (404) sıradakine geçilir — eski davranış korunur',
    () async {
      final denenen = <String>[];
      AiModelSecici.testCagrisi = (m) {
        denenen.add(m);
        if (denenen.length < 3) {
          return Future.error(Exception('[404] model is not found'));
        }
        return Future.value('ok');
      };
      expect(await AiModelSecici.uret('anahtar', const [], sure: kisa), 'ok');
      expect(denenen.length, 3);
    },
  );
}
