// AiServisi: kritik stok ve cari risk, uygulamanın diğer ekranlarıyla AYNI
// tanımı kullanır.
//
// Regresyon (telefon turu, 2026-12-01): Stok Listesi "Kritik" ve Satın Alma
// Önerileri 0 gösterirken Akıllı Analiz "1394 kritik ürün" diyordu — minimum
// stok girilmemiş ürünlere uydurma "5" varsayıyordu. Cari Risk sekmesi de her
// cariye "Limit: ₺0,00 %0" yazıyordu (limit hiç okunmuyordu).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/ai_servisi.dart';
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
  });
  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Veritabani.testVeritabani = null;
    await db.close();
  });

  Future<int> urun(String ad, double stok, double min) => db.insert('urunler', {
        'urun_adi': ad,
        'satis_fiyati': 10.0,
        'stok': stok,
        'minimum_stok': min,
        'birim_adi': 'Adet',
        'kdv_oran': '20',
        'aktif': 1,
        'is_deleted': 0,
      });

  test('kritik stok yalnız kullanıcının girdiği minimuma inenleri sayar', () async {
    await urun('Kritik', 3, 5); // minimum 5, stok 3 → kritik
    await urun('Sağlam', 9, 5); // minimum üstünde
    await urun('MinYok', 3, 0); // minimum girilmemiş → "5" varsayımı YOK
    await urun('MinYokBitmis', 0, 0);
    final ozet = await AiServisi().gunlukOzet();
    expect(ozet['kritik_stok'], 1);
  });

  test('stok önerisi minimum girilmemiş, satışsız ürünleri aday yapmaz', () async {
    await urun('Kritik', 3, 5);
    await urun('MinYok', 3, 0);
    await urun('MinYokBitmis', 0, 0);
    final oneri = await AiServisi().stokOnerisi();
    expect(oneri.map((o) => o['urun_adi']), ['Kritik']);
    expect(oneri.single['minimum_stok'], 5.0);
  });

  test('cari risk gerçek kredi limitini ve doluluğu hesaplar', () async {
    final id = await db.insert('cari', {
      'unvan': 'Limitli',
      'cari_tipi': 'Müşteri',
      'aktif': 1,
      'is_deleted': 0,
      'bakiye': 0.0,
      'limit_tutari': 1000.0,
    });
    await db.insert('cari_hareket', {
      'cari_id': id,
      'tarih': DateTime.now().toIso8601String(),
      'fis_tipi': 'Satış',
      'borc': 750.0,
      'alacak': 0.0,
      'is_deleted': 0,
    });
    final riskler = await AiServisi().cariRisk();
    final r = riskler.firstWhere((x) => x['unvan'] == 'Limitli');
    expect(r['limit_tutari'], 1000.0);
    expect(r['limit_doluluk'], closeTo(75.0, 0.001));
  });
}
