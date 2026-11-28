// GERÇEK ExcelServisi.exceldenurunleriBytesIceriAl: market denetimi 2026-11-28.
//  • KDV sütunu var ama satırda hücre boşsa mevcut ürünün KDV'si ezilmez.
//  • KDV 0-100 dışı, indirim oranı 0-100 dışı satır reddedilir.
import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:market_plus/servisler/excel_servisi.dart';
import 'package:market_plus/veri/database/veritabani.dart';
import '../helper/test_initializer.dart';

List<int> _xlsx(List<List<Object?>> satirlar) {
  final ex = Excel.createExcel();
  final sh = ex[ex.getDefaultSheet()!];
  for (final s in satirlar) {
    sh.appendRow(s.map<CellValue?>((v) {
      if (v == null) return null;
      if (v is num) return DoubleCellValue(v.toDouble());
      return TextCellValue(v.toString());
    }).toList());
  }
  return ex.encode()!;
}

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

  const baslik = ['Barkod', 'Ürün Adı', 'Satış Fiyatı', 'KDV Oran', 'İndirim Oranı'];

  Future<int> urunEkle(String barkod, {String kdv = '1'}) => db.insert('urunler', {
        'urun_adi': 'Ekmek', 'barkod': barkod, 'satis_fiyati': 10.0,
        'stok': 5.0, 'birim_adi': 'Adet', 'kdv_oran': kdv,
        'alis_kdv_oran': double.parse(kdv), 'aktif': 1, 'is_deleted': 0,
      });

  test('KDV hücresi boş satırda mevcut ürünün KDV\'si %18\'e ezilmez', () async {
    final id = await urunEkle('8690001', kdv: '1');
    final sonuc = await ExcelServisi().exceldenurunleriBytesIceriAl(_xlsx([
      baslik,
      ['8690001', 'Ekmek', 12.0, null, null],
    ]));
    expect(sonuc.guncellenen, 1);
    final u = (await db.query('urunler', where: 'id = ?', whereArgs: [id])).first;
    expect(u['kdv_oran'].toString(), '1');
  });

  test('KDV hücresi doluysa mevcut ürüne uygulanır', () async {
    final id = await urunEkle('8690002', kdv: '1');
    await ExcelServisi().exceldenurunleriBytesIceriAl(_xlsx([
      baslik,
      ['8690002', 'Ekmek', 12.0, 10.0, null],
    ]));
    final u = (await db.query('urunler', where: 'id = ?', whereArgs: [id])).first;
    expect(u['kdv_oran'].toString(), '10');
  });

  test('KDV 180 ve indirim oranı 150 olan satırlar reddedilir', () async {
    final sonuc = await ExcelServisi().exceldenurunleriBytesIceriAl(_xlsx([
      baslik,
      ['8690003', 'Süt', 20.0, 180.0, null],
      ['8690004', 'Yoğurt', 20.0, 8.0, 150.0],
      ['8690005', 'Peynir', 20.0, 8.0, 10.0],
    ]));
    expect(sonuc.hatali, 2);
    expect(sonuc.eklenen, 1);
    final var3 = await db.query('urunler', where: 'barkod = ?', whereArgs: ['8690003']);
    expect(var3, isEmpty);
  });
}
