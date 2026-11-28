// DERİN DENETİM #58 (2026-11-28): fatura kesildiği andaki alıcı bilgisi faturaya
// yazılır; cari adı/adresi sonradan değişse de GİB'e gönderilmiş fatura aynı
// bilgiyle okunur. Anlık görüntüsü olmayan eski fatura canlı cariye düşer.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/depolar/fatura_deposu.dart';
import 'package:market_plus/modeller/fatura_model.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import '../helper/test_initializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => '.');
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
  });
  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Veritabani.testVeritabani = null;
    await db.close();
  });

  Future<int> cariEkle() async {
    final id = await db.insert('cari', {
      'unvan': 'ESKİ UNVAN LTD', 'cari_tipi': 'Müşteri',
      'vergi_no': '1234567890', 'vergi_dairesi': 'ESKİ VD',
      'mukellef_durumu': 'e-Fatura', 'is_deleted': 0, 'aktif': 1,
    });
    await db.insert('cari_adres', {
      'cari_id': id, 'adres': 'ESKİ CADDE 1', 'ilce': 'ÇANKAYA', 'il': 'ANKARA',
      'varsayilan': 1,
    });
    return id;
  }

  FaturaModel fatura(int cariId, {bool anlik = true}) => FaturaModel(
        faturaNo: anlik ? 'T-ANLIK-1' : 'T-ESKI-1',
        cariId: cariId,
        cariUnvan: anlik ? 'ESKİ UNVAN LTD' : null,
        cariVergiNo: anlik ? '1234567890' : null,
        cariVergiDairesi: anlik ? 'ESKİ VD' : null,
        cariAdres: anlik ? 'ESKİ CADDE 1 ÇANKAYA / ANKARA - TR' : null,
        cariMukellefDurumu: anlik ? 'e-Fatura' : null,
        tarih: DateTime(2026, 11, 28),
        genelToplam: 100,
        kalanTutar: 100,
      );

  test('cari bilgisi sonradan değişse de fatura kesildiği andaki alıcıyı gösterir',
      () async {
    final cariId = await cariEkle();
    final fid = await FaturaDeposu().ekle(fatura(cariId), const []);

    await db.update('cari', {
      'unvan': 'YENİ UNVAN A.Ş.', 'vergi_dairesi': 'YENİ VD',
      'mukellef_durumu': 'e-Arşiv',
    }, where: 'id = ?', whereArgs: [cariId]);
    await db.update('cari_adres', {'adres': 'YENİ SOKAK 9', 'il': 'İZMİR'},
        where: 'cari_id = ?', whereArgs: [cariId]);

    final f = (await FaturaDeposu().idileGetir(fid))!;
    expect(f.cariUnvan, 'ESKİ UNVAN LTD');
    expect(f.cariVergiDairesi, 'ESKİ VD');
    expect(f.cariMukellefDurumu, 'e-Fatura');
    expect(f.cariAdres, 'ESKİ CADDE 1 ÇANKAYA / ANKARA - TR');

    final liste = await FaturaDeposu().listele();
    expect(liste.first.cariUnvan, 'ESKİ UNVAN LTD');
  });

  test('anlık görüntüsü olmayan eski fatura canlı cariye düşer (davranış değişmez)',
      () async {
    final cariId = await cariEkle();
    final fid = await FaturaDeposu().ekle(fatura(cariId, anlik: false), const []);
    await db.update('cari', {'unvan': 'YENİ UNVAN A.Ş.'},
        where: 'id = ?', whereArgs: [cariId]);

    final f = (await FaturaDeposu().idileGetir(fid))!;
    expect(f.cariUnvan, 'YENİ UNVAN A.Ş.');
    expect(f.cariVergiNo, '1234567890');
  });
}
