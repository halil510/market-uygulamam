// AuditLogServisi.eskiKayitlariTemizle: yönetici + şifre doğrulamalı, en az
// 90 gün saklayan, bulutu önce silen audit log temizliği.
//
// GERÇEK AuthServisi + KullaniciDeposu + bellek-içi şema; bulut çağrısı sahte.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/cekirdek/utils/sifre_hash.dart';
import 'package:market_plus/servisler/audit_log_servisi.dart';
import 'package:market_plus/servisler/auth_servisi.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import '../helper/test_initializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  final auth = AuthServisi();
  final servis = AuditLogServisi();

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (_) async => null);
    SharedPreferences.setMockInitialValues({});
    db = await TestVeritabani.olustur();
    Veritabani.testVeritabani = db;
  });
  tearDown(() async {
    await auth.cikisYap();
    Veritabani.testVeritabani = null;
    await db.close();
  });

  Future<void> girisYap(String rol) async {
    final tuz = SifreHash.tuzUret();
    await db.insert('kullanicilar', {
      'kullanici_adi': 'u_$rol',
      'sifre_hash': SifreHash.hashleTuzlu('Sifre123', tuz),
      'tuz': tuz,
      'ad_soyad': 'Test $rol',
      'rol': rol,
      'aktif': 1,
      'is_deleted': 0,
    });
    expect(await auth.girisYap('u_$rol', 'Sifre123'), isTrue);
  }

  Future<void> kayitEkle(int gunOnce) {
    final t = DateTime.now().subtract(Duration(days: gunOnce)).toIso8601String();
    return db.insert('audit_log', {
      'global_id': 'g$gunOnce-${DateTime.now().microsecondsSinceEpoch}',
      'tablo_adi': 'urunler',
      'islem_turu': 'Kayıt/Güncelleme',
      'kullanici_adi': 'x',
      'tarih': t,
      'last_updated': t,
    });
  }

  Future<int> adet(String where) async => Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM audit_log WHERE $where'))!;

  test('yönetici + doğru şifre: eski kayıtlar silinir, yeniler ve temizleme izi kalır', () async {
    await girisYap('admin');
    await kayitEkle(200);
    await kayitEkle(120);
    await kayitEkle(10);
    DateTime? bulutKesim;
    final sonuc = await servis.eskiKayitlariTemizle(
      gunSayisi: 90,
      sifre: 'Sifre123',
      bulutSil: (k) async {
        bulutKesim = k;
        return 7;
      },
    );
    expect(sonuc.yerelSilinen, 2);
    expect(sonuc.bulutSilinen, 7);
    expect(sonuc.bulutDenendi, isTrue);
    expect(bulutKesim, isNotNull);
    expect(await adet("tablo_adi = 'urunler'"), 1, reason: '10 günlük kayıt korunmalı');
    expect(await adet("islem_turu = 'Temizleme'"), 1, reason: 'temizliğin kendisi iz bırakır');
  });

  test('yönetici olmayan kullanıcı temizleyemez, hiçbir kayıt silinmez', () async {
    await girisYap('kasiyer');
    await kayitEkle(200);
    await expectLater(
        servis.eskiKayitlariTemizle(gunSayisi: 90, sifre: 'Sifre123', bulutSil: (_) async => 0),
        throwsException);
    expect(await adet("tablo_adi = 'urunler'"), 1);
  });

  test('yanlış şifre: silinmez, "Başarısız Temizleme" izi düşer', () async {
    await girisYap('admin');
    await kayitEkle(200);
    await expectLater(
        servis.eskiKayitlariTemizle(gunSayisi: 90, sifre: 'yanlis', bulutSil: (_) async => 0),
        throwsException);
    expect(await adet("tablo_adi = 'urunler'"), 1);
    expect(await adet("islem_turu = 'Başarısız Temizleme'"), 1);
  });

  test('90 günden kısa saklama reddedilir', () async {
    await girisYap('admin');
    await kayitEkle(40);
    await expectLater(
        servis.eskiKayitlariTemizle(gunSayisi: 30, sifre: 'Sifre123', bulutSil: (_) async => 0),
        throwsException);
    expect(await adet("tablo_adi = 'urunler'"), 1);
  });

  test('bulut silme başarısızsa yerel kayıtlara dokunulmaz', () async {
    await girisYap('admin');
    await kayitEkle(200);
    await expectLater(
        servis.eskiKayitlariTemizle(
            gunSayisi: 90,
            sifre: 'Sifre123',
            bulutSil: (_) async => throw Exception('ağ yok')),
        throwsException);
    expect(await adet("tablo_adi = 'urunler'"), 1);
    expect(await adet("islem_turu = 'Temizleme'"), 0);
  });
}
