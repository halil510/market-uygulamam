// test/servisler/bulut_gid_denetimi_test.dart
//
// 10 Ekim toplu yüklemesinden 80 "İlk Stok" satırı masaüstüne hiç inmedi ve
// kimse fark etmedi (imleç bir kez geçince satır bir daha aranmıyordu).
// Bu test, kimlik KÜMESİ farkına dayalı güvenlik ağını doğrular.
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/bulut/bulut_gid_denetimi.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('saf karar', () {
    test('fark yoksa sıfırlama yok', () {
      final e = BulutGidDenetimi.eksik({'a', 'b'}, {'a', 'b', 'c'}, {});
      expect(e, isEmpty);
      final k = BulutGidDenetimi.karar(e, {});
      expect(k.sifirla, isFalse);
    });

    test('bulutta olup yerelde olmayan satır sıfırlama ister', () {
      final e = BulutGidDenetimi.eksik({'a', 'b', 'x'}, {'a', 'b'}, {});
      expect(e, {'x'});
      final k = BulutGidDenetimi.karar(e, {});
      expect(k.sifirla, isTrue);
      expect(k.saklanacakEksik, {'x'});
    });

    test('sayılar eşit olsa bile kimlik farkı yakalanır (sayım karşılaştırması yakalamazdı)', () {
      // Bulut 3 canlı, yerel 3 satır ama biri bulutta olmayan yerel-kuyruk satırı.
      final e = BulutGidDenetimi.eksik({'a', 'b', 'x'}, {'a', 'b', 'yerel-yeni'}, {});
      expect(e, {'x'});
    });

    test('sıfırlamadan sonra hâlâ eksik olan kalıcı sayılır, tekrar sıfırlatmaz', () {
      final k = BulutGidDenetimi.karar({'x'}, {'x'});
      expect(k.sifirla, isFalse);
      expect(k.yeniKalici, {'x'});
    });

    test('kalıcı kimlikler eksik hesabından çıkarılır', () {
      final e = BulutGidDenetimi.eksik({'a', 'x'}, {'a'}, {'x'});
      expect(e, isEmpty);
    });

    test('kalıcılar sürerken YENİ eksik çıkarsa yalnız yeni için sıfırlanır', () {
      final k = BulutGidDenetimi.karar({'x', 'y'}, {'x'});
      expect(k.sifirla, isTrue);
      expect(k.yeniKalici, {'x'});
      expect(k.saklanacakEksik, {'y'});
    });
  });

  group('calistir (IO enjekte)', () {
    late Set<String> yerel;
    late Set<String> bulut;
    late List<String> sifirlananlar;

    Future<Map<String, int>> kos({bool zorla = true, DateTime? simdi}) =>
        BulutGidDenetimi.calistir(
          bulutGidleri: (t) async => t == 'stok_hareket' ? bulut : <String>{},
          yerelGidleri: (t) async => t == 'stok_hareket' ? yerel : <String>{},
          imleciSifirla: (t) async => sifirlananlar.add(t),
          zorla: zorla,
          simdi: simdi,
        );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      yerel = {'a', 'b'};
      bulut = {'a', 'b', '80-kayip'};
      sifirlananlar = [];
    });

    test('kayıp satır: imleç sıfırlanır; satır inince bir sonraki denetim temiz', () async {
      final s1 = await kos();
      expect(s1, {'stok_hareket': 1});
      expect(sifirlananlar, ['stok_hareket']);

      yerel.add('80-kayip'); // sonraki çekim satırı indirdi
      sifirlananlar.clear();
      final s2 = await kos();
      expect(s2, isEmpty);
      expect(sifirlananlar, isEmpty);
    });

    test('satır sıfırlamadan sonra da inmezse ikinci kez sıfırlanmaz (döngü yok)', () async {
      await kos();
      sifirlananlar.clear();
      final s2 = await kos(); // yerel hâlâ eksik
      expect(s2, isEmpty);
      expect(sifirlananlar, isEmpty);
      final s3 = await kos();
      expect(s3, isEmpty, reason: 'kalıcı işaretli, bir daha sıfırlatmaz');
    });

    test('aralık dolmadan ikinci denetim çalışmaz', () async {
      final t0 = DateTime(2026, 11, 29, 10);
      await kos(zorla: false, simdi: t0);
      sifirlananlar.clear();
      yerel.remove('a');
      final s = await kos(zorla: false, simdi: t0.add(const Duration(hours: 1)));
      expect(s, isEmpty);
      final s2 = await kos(zorla: false, simdi: t0.add(const Duration(hours: 7)));
      expect(s2, {'stok_hareket': 1});
    });

    test('bir tablo hata verirse diğerleri yine denetlenir ve aralık ilerlemez', () async {
      var hataVer = true;
      final sonuc = await BulutGidDenetimi.calistir(
        bulutGidleri: (t) async {
          if (t == 'cari_hareket' && hataVer) throw Exception('ağ');
          return t == 'stok_hareket' ? bulut : <String>{};
        },
        yerelGidleri: (t) async => t == 'stok_hareket' ? yerel : <String>{},
        imleciSifirla: (t) async => sifirlananlar.add(t),
        zorla: false,
        simdi: DateTime(2026, 11, 29, 10),
      );
      expect(sonuc, {'stok_hareket': 1});
      hataVer = false;
      // Aralık ilerlemediği için 1 dk sonra tekrar denenir.
      final p = await SharedPreferences.getInstance();
      expect(p.getInt('mp_gidden_son'), isNull);
    });
  });
}
