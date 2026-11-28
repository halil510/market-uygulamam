// lib/servisler/excel_servisi.dart
import '../cekirdek/utils/dosya_paylasim.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute;
import 'package:excel/excel.dart' hide Border;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../modeller/urun_model.dart';
import '../modeller/satis_model.dart';
import '../modeller/cari_model.dart';
import '../modeller/cari_hareket_model.dart';
import '../depolar/urun_deposu.dart';
import '../depolar/cari_deposu.dart';
import '../depolar/cari_adres_deposu.dart';
import '../depolar/stok_deposu.dart';
import '../depolar/sube_urun_deposu.dart';
import 'aktif_sube_servisi.dart';
import 'auth_servisi.dart';
import 'excel_urun_birlestirici.dart';
import '../servisler/bulut/bulut_manager.dart';
import '../veri/database/veritabani.dart';
import 'package:uuid/uuid.dart';
import '../cekirdek/utils/excel_guvenlik_utils.dart';
import '../cekirdek/utils/para_utils.dart';

part 'excel_servisi_stok_promosyon.dart';
part 'excel_servisi_iade_gunsonu.dart';
part 'excel_servisi_cari.dart';
part 'excel_yardimcilar.dart';

// 🔴 DEEP_AUDIT_REPORT FAZ 5 (Performans, 2026-09-21): Excel.decodeBytes()
// büyük dosyalarda (100.000+ satır) UZUN, TAMAMEN SENKRON bir işlemdir —
// içinde hiç `await` olmadığı için ana thread'i (UI isolate) bu süre
// boyunca tamamen bloke eder (ANR riski). Aşağıdaki satır bazlı içe
// aktarım döngüsü zaten periyodik `await Future.delayed(Duration.zero)`
// ile UI'a nefes aldırıyor (bu yüzden ANR'nin asıl kaynağı O DEĞİL) —
// ama decodeBytes() öncesindeki bu TEK büyük senkron adım öyle. `compute()`
// ile ayrı bir Isolate'e taşınarak ana thread'in dosya boyutundan
// BAĞIMSIZ olarak duyarlı kalması sağlanıyor. `Excel` nesnesi (ve alt
// Sheet/Row/Cell'leri) platform kanalı/closure içermeyen düz Dart
// nesneleri olduğu için isolate sınırından güvenle taşınabiliyor.
Excel _decodeExcelIsolate(List<int> bytes) => Excel.decodeBytes(bytes);

// Aynı gerekçe (yukarı bkz.) encode() için de geçerli — büyük ürün/satış
// kataloglarında serileştirme de uzun, tamamen senkron bir CPU işidir.
List<int>? _encodeExcelIsolate(Excel excel) => excel.encode();

class IceriAktarSonuc {
  final int eklenen;
  final int guncellenen;
  final int hatali;
  final List<String> hatalar;
  final int toplam;
  final int indirimliKaydedilen; // otomatikIndirim=true kaydedilen ürün sayısı
  /// Excel'deki fiyatı mevcut fiyattan DÜŞÜK olduğu için fiyatına
  /// dokunulmayan ürün sayısı (fiyat yalnız artar kuralı).
  final int dusukFiyatKorunan;

  const IceriAktarSonuc({
    required this.eklenen,
    required this.guncellenen,
    required this.hatali,
    required this.hatalar,
    required this.toplam,
    this.indirimliKaydedilen = 0,
    this.dusukFiyatKorunan = 0,
  });

  int get basarili => eklenen + guncellenen;
}

/// Cari Excel içe aktarımı sonucu — IceriAktarSonuc ile aynı şekil,
/// ürüne özgü 'indirimliKaydedilen' yerine cariye özgü
/// 'acilisBakiyesiYazilan' sayacı taşır.
class CariIceAktarSonuc {
  final int eklenen;
  final int guncellenen;
  final int hatali;
  final List<String> hatalar;
  final int toplam;
  final int acilisBakiyesiYazilan;

  const CariIceAktarSonuc({
    required this.eklenen,
    required this.guncellenen,
    required this.hatali,
    required this.hatalar,
    required this.toplam,
    this.acilisBakiyesiYazilan = 0,
  });

  int get basarili => eklenen + guncellenen;
}

class ExcelServisi {
  static final ExcelServisi _instance = ExcelServisi._internal();
  factory ExcelServisi() => _instance;
  ExcelServisi._internal();

  static final Map<String, List<String>> baslikEsleme = {
    'barkod': ['Barkod', 'barkod', 'BARKOD', 'Barkod No', 'Barcode'],
    'kod': ['Kod', 'KOD', 'Ürün Kodu', 'Urun Kodu', 'Product Code'],
    'urunAdi': ['Ürün Adı', 'Urun Adi', 'ÜRÜN ADI', 'Product Name', 'Ürün'],
    'alisFiyat': ['Alış fiyat', 'Alis fiyat', 'Alış Fiyatı', 'Cost'],
    'alisFiyatKdvDahil': ['Alış fiyat kdv dahil', 'Alış KDV Dahil', 'Alis KDV Dahil', 'Alış (KDV Dahil)', 'Alış KDVli', 'Alış Fiyatı KDV Dahil'],
    'satisFiyati': ['Satış fiyatı', 'Satış Fiyatı', 'Satis fiyati', 'SATIŞ FİYATI', 'Satış Fiyat TL', 'Price', 'Fiyat'],
    'birimAdi': ['Birim Adı', 'Birim Adi', 'Unit', 'Birim'],
    'stok': ['Stok', 'STOK', 'Stock', 'Quantity', 'Miktar'],
    'kdvOran': ['KDV Oran', 'Kdv Oran', 'KDV', 'Tax Rate', 'VAT', 'Alış KDV%', 'Alış KDV Oran'],
    'anaGrup': ['Ana Grup', 'ANA GRUP', 'Kategori', 'Category', 'Grup'],
    'aktif': ['Aktif', 'AKTİF', 'Active', 'Durum', 'Status'],
    'marka': ['Marka', 'Brand', 'Marka Adı'],
    'indirimOrani': ['Indirim Oranı', 'İndirim Oranı', 'İndirim Oranı %', 'Indirim Oranı %', 'Indirim %', 'İndirim %', 'Discount Rate'],
    'indirimliFiyat': ['İndirimli Fiyatı', 'Indirimli Fiyat', 'İndirimli Fiyat', 'İnd. Fiyat', 'Discount Price'],
    'eskiFiyat': ['Eski Fiyat', 'Eski fiyat'],
    'eskiFiyatTarih': ['Eski Fiyat Tarih', 'Eski fiyat tarih'],
    'promosyonGrup': ['Promosyon Grup', 'Promosyon grup'],
    'promosyonAktif': ['Promosyon Aktif', 'Promosyon aktif'],
    'receteKatsayi': ['Reçete Katsayı', 'Recete Katsayi'],
    'lotAciklama': ['Lot Açıklama', 'Lot Aciklama'],
    'hacim': ['Hacim'],
    'evrakKontrolAktif': ['Evrak Kontrolü Aktif', 'Evrak Kontrol Aktif'],
    'netAlisFiyat': ['Net Alış Fiyat', 'Net Alis Fiyat'],
    'stokKod':       ['Kod', 'Stok Kodu', 'Barkod', 'Ürün Kodu'],
    'anaMiktar':     ['Ana Miktar', 'Sayılan Miktar', 'Miktar'],
    'depoAdi':       ['DepoAdi', 'Depo Adı', 'Depo'],
    'alan1': ['Alan1', 'Alan 1', 'Marka Kodu', 'Marka_Kodu'],
    'promKod':       ['Stok Kodu', 'Kod', 'Barkod'],
    'minMiktar':     ['Miktar', 'Min Miktar', 'Minimum Miktar'],
    'iskontoOran':   ['Iskonto Oran', 'İskonto Oran', 'İndirim Oranı'],
    'birimFiyat':    ['Birim Fiyat', 'Fiyat'],
    // Cari içe/dışa aktarım (kullanıcının verdiği örnek dosyadaki
    // başlıklarla birebir eşleşir: Cari kod, Ünvan, Adres, Telefon,
    // Borç, Alacak, Bakiye, Cari Türü).
    'cariKodu':      ['Cari kod', 'Cari Kodu', 'Kod', 'Müşteri Kodu', 'Customer Code'],
    'cariUnvan':     ['Ünvan', 'Unvan', 'Cari Adı', 'Cari Unvan', 'Ad Soyad', 'Firma', 'Name'],
    'cariAdres':     ['Adres', 'Address'],
    'cariTelefon':   ['Telefon', 'Tel', 'Phone', 'GSM'],
    'cariBorc':      ['Borç', 'Borc', 'Debit'],
    'cariAlacak':    ['Alacak', 'Credit'],
    'cariBakiye':    ['Bakiye', 'Balance'],
    'cariTuru':      ['Cari Türü', 'Cari Turu', 'Cari Tipi', 'Tip', 'Tür', 'Type'],
  };

  String _normalizeString(String str) {
    return str.toLowerCase()
        .replaceAll('ı', 'i').replaceAll('ğ', 'g').replaceAll('ü', 'u')
        .replaceAll('ş', 's').replaceAll('ö', 'o').replaceAll('ç', 'c')
        .replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
  }

  int _findColumn(Map<String, int> kolonlar, String alanAdi) {
    final alternatifler = baslikEsleme[alanAdi] ?? [alanAdi];
    
    for (final alt in alternatifler) {
      if (kolonlar.containsKey(alt)) return kolonlar[alt]!;
      if (kolonlar.containsKey(alt.toLowerCase())) return kolonlar[alt.toLowerCase()]!;
      
      final altNorm = _normalizeString(alt);
      for (final key in kolonlar.keys) {
        final keyNorm = _normalizeString(key);
        if (keyNorm == altNorm || keyNorm.contains(altNorm)) {
          return kolonlar[key]!;
        }
      }
    }
    return -1;
  }

  double? _parseDouble(dynamic value) => excelSayiAyristir(value);

  bool _parseBoolean(dynamic value, {bool defaultValue = true}) {
    if (value == null) return defaultValue;
    final str = value.toString().toLowerCase().trim();
    if (str == 'doğru' || str == 'dogru' || str == 'true' || str == '1' || 
        str == 'evet' || str == 'aktif') {
      return true;
    }
    if (str == 'yanlış' || str == 'yanlis' || str == 'false' || str == '0' || 
        str == 'hayır' || str == 'pasif') {
      return false;
    }
    return defaultValue;
  }

  String _getCellValue(dynamic cell) {
    if (cell == null) return '';
    final val = cell.value;
    if (val == null) return '';
    if (val is String) return val.trim();
    if (val is num) return val.toString();
    return val.toString().trim();
  }

  double? _getCellDouble(dynamic cell) {
    final str = _getCellValue(cell);
    if (str.isEmpty) return null;
    return _parseDouble(str);
  }

  // ── DIŞA AKTAR ────────────────────────────────────────────────────────
  // Excel dışa verme — DByii ile aynı başlık sırası
  Future<String> urunleriExcelEAktar(List<UrunModel> urunler) async {
    final excel = Excel.createExcel();
    final sheet = excel['Ürünler'];
    excel.delete('Sheet1');

    // DByii başlık sırası (birebir aynı)
    final basliklar = [
      'Id', 'Kod', 'Barkod', 'Barkodlar', 'Ürün Adı', 'Alternatif ürün adı',
      'Birim Adı', 'Net Alış Fiyat', 'Alış fiyat', 'Alış fiyat kdv dahil',
      // 🔴 Derin analizde bulundu (kendi-keşif turu — Excel modülü
      // denetimi): 'Alış fiyat' ile 'Alış fiyat kdv dahil' ayrı
      // sütunlarla net biçimde ayrılmışken, satış fiyatının KDV DAHİL
      // saklandığı (projenin genel kuralı) başlıkta hiç belirtilmiyordu
      // — dışa aktarılan dosyayı düzenleyip geri içe aktaran kullanıcı
      // net fiyat sandığı bir değeri yanlışlıkla KDV dahil kaydedebilirdi.
      // baslikEsleme['satisFiyati'] zaten bu yeni metni de eşleştirir
      // (normalize edilmiş alt-string karşılaştırması), geri içe
      // aktarma BOZULMAZ.
      'Satış fiyatı (KDV Dahil)', 'Stok', 'Stok değeri', 'Toplam Maliyet', 'Toplam Stok',
      'Toplam stok değeri', 'Alış KDV Oran', 'KDV Oran', 'Ana Grup', 'Alt Grup',
      'Aktif', 'Seri no takibi', 'Alan1', 'Alan2', 'Para Birimi',
      'Minimum Stok', 'Maximum Stok', 'Alan3', 'Alan4', 'Renk', 'Beden',
      'Şube', 'Üretici', 'Marka', 'Model', 'Raf numarası', 'Raf ömrü',
      'Plu numarası', 'Puan Oranı', 'Indirim Oranı', 'İndirimli Fiyatı',
      'Lot Takibi', 'Lot No', 'Son alım indirim oran', 'Muhasebe Kodu',
      'En', 'Boy', 'Yükseklik', 'Hacim', 'Ağırlık', 'Eski kodu',
      'Kart Tipi', 'Seri numarası', 'Otomatik Indirim', 'Güncelleme tarihi',
      'Kayıt tarihi', 'Resim yolu', 'Grup Sorumlusu', 'Menşei',
      'Barkod Ölçü Birimi', 'Kar oranı', 'Muafiyet Kodu', 'Resmi Bakiye',
      'Net Alış Vergiler Dahil', 'Fiyat Güncelleme Tarih',
      'Fiyat Güncelleyen Kullanıcı', 'Barkod Yazdırma Tarih',
      'Barkod Yazdıran Kullanıcı', 'Maliyet Güncelleme Tarih',
      'Maliyet Güncelleyen Kullanıcı', 'Maksimum Satır Miktarı',
      'Güncelleyen Kullanıcı', 'Kaydeden Kullanıcı', 'Son Kullanma Tarihi',
      'Evrak Kontrolü Aktif', 'Satış Fiyat TL', 'Lot Açıklama',
      'Eski Fiyat', 'Eski Fiyat Tarih', 'Promosyon Grup',
      'Reçete Katsayı', 'Promosyon Aktif',
    ];

    // Başlık satırı — kalın + mavi arka plan
    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#1A237E'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    );
    for (int i = 0; i < basliklar.length; i++) {
      final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(basliklar[i]);
      cell.cellStyle = headerStyle;
    }

    for (final urun in urunler) {
      final stokDegeri = urun.stok * urun.alisFiyat;
      // Satış fiyatı KDV DAHİL saklanır → kâr oranı da KDV dahil alışa göre
      // (Ürün Listesi'ndeki Kâr % ile aynı: UrunModel.karOrani).
      final karOrani   = urun.karOrani;

      sheet.appendRow([
        IntCellValue(urun.id ?? 0),
        TextCellValue(excelIcinGuvenliMetin(urun.kod)),
        TextCellValue(excelIcinGuvenliMetin(urun.barkod)),
        TextCellValue(excelIcinGuvenliMetin(urun.barkodlar)),
        TextCellValue(excelIcinGuvenliMetin(urun.urunAdi)),
        TextCellValue(excelIcinGuvenliMetin(urun.alternatifUrunAdi)),
        TextCellValue(urun.birimAdi),
        DoubleCellValue(urun.netAlisFiyat),
        DoubleCellValue(urun.alisFiyat),
        DoubleCellValue(urun.alisFiyatKdvDahil),
        DoubleCellValue(urun.satisFiyati),
        DoubleCellValue(urun.stok),
        DoubleCellValue(stokDegeri),
        DoubleCellValue(urun.toplamMaliyet),
        DoubleCellValue(urun.toplamStok),
        DoubleCellValue(urun.toplamStok * urun.alisFiyat),
        DoubleCellValue(urun.alisKdvOran.toDouble()),
        TextCellValue(urun.kdvOran),
        TextCellValue(excelIcinGuvenliMetin(urun.anaGrup)),
        TextCellValue(excelIcinGuvenliMetin(urun.altGrup)),
        TextCellValue(urun.aktif ? 'DOĞRU' : 'YANLIŞ'),
        TextCellValue(urun.seriNoTakibi ? 'DOĞRU' : 'YANLIŞ'),
        TextCellValue(excelIcinGuvenliMetin(urun.alan1)),
        TextCellValue(excelIcinGuvenliMetin(urun.alan2)),
        TextCellValue(urun.paraBirimi),
        DoubleCellValue(urun.minimumStok),
        DoubleCellValue(urun.maksimumStok),
        TextCellValue(excelIcinGuvenliMetin(urun.alan3)),
        TextCellValue(excelIcinGuvenliMetin(urun.alan4)),
        TextCellValue(''),  // Renk
        TextCellValue(''),  // Beden
        TextCellValue(''),  // Şube
        TextCellValue(''),  // Üretici
        TextCellValue(excelIcinGuvenliMetin(urun.marka)),
        TextCellValue(''),  // Model
        TextCellValue(''),  // Raf numarası
        TextCellValue(''),  // Raf ömrü
        TextCellValue(''),  // Plu numarası
        DoubleCellValue(urun.puanOrani),
        DoubleCellValue(urun.indirimOrani),
        DoubleCellValue(urun.indirimliFiyatKayitli),
        TextCellValue(urun.lotTakibi ? 'DOĞRU' : 'YANLIŞ'),
        TextCellValue(excelIcinGuvenliMetin(urun.lotNo)),
        DoubleCellValue(urun.sonAlimIndirimOran),
        TextCellValue(excelIcinGuvenliMetin(urun.muhasebeKodu)),
        DoubleCellValue(urun.en),
        DoubleCellValue(urun.boy),
        DoubleCellValue(urun.yukseklik),
        DoubleCellValue(urun.hacim),
        DoubleCellValue(urun.agirlik),
        TextCellValue(excelIcinGuvenliMetin(urun.eskiKodu)),
        TextCellValue(urun.kartTipi),
        TextCellValue(excelIcinGuvenliMetin(urun.seriNumarasi)),
        TextCellValue(urun.otomatikIndirim ? 'DOĞRU' : 'YANLIŞ'),
        TextCellValue(urun.guncellemeTarihi ?? ''),
        TextCellValue(urun.kayitTarihi ?? ''),
        TextCellValue(excelIcinGuvenliMetin(urun.resimYolu)),
        TextCellValue(''),  // Grup Sorumlusu
        TextCellValue(''),  // Menşei
        TextCellValue(''),  // Barkod Ölçü Birimi
        DoubleCellValue(karOrani.toDouble()),
        TextCellValue(excelIcinGuvenliMetin(urun.muafiyetKodu)),
        DoubleCellValue(urun.resmiBakiye),
        DoubleCellValue(urun.alisFiyatKdvDahil),
        TextCellValue(urun.fiyatGuncellemeTarih ?? ''),
        TextCellValue(urun.fiyatGuncelleyenKullanici ?? ''),
        TextCellValue(urun.barkodYazdirmaTarih ?? ''),
        TextCellValue(urun.barkodYazdiranKullanici ?? ''),
        TextCellValue(urun.maliyetGuncellemeTarih ?? ''),
        TextCellValue(urun.maliyetGuncelleyenKullanici ?? ''),
        const DoubleCellValue(0),  // Maksimum Satır Miktarı
        TextCellValue(urun.guncelleyenKullanici ?? ''),
        TextCellValue(urun.kaydedenKullanici ?? ''),
        TextCellValue(urun.sonKullanmaTarihi ?? ''),
        TextCellValue(urun.evrakKontrolAktif ? 'DOĞRU' : 'YANLIŞ'),
        DoubleCellValue(urun.satisFiyati),  // Satış Fiyat TL
        TextCellValue(excelIcinGuvenliMetin(urun.lotAciklama)),
        DoubleCellValue(urun.eskiFiyat),
        TextCellValue(urun.eskiFiyatTarih?.toIso8601String() ?? ''),
        TextCellValue(excelIcinGuvenliMetin(urun.promosyonGrup)),
        DoubleCellValue(urun.receteKatsayi),
        TextCellValue(urun.promosyonAktif ? 'DOĞRU' : 'YANLIŞ'),
      ]);
    }

    final dir = await getApplicationDocumentsDirectory();
    final yol = '${dir.path}/urunler_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    final bytes = await compute(_encodeExcelIsolate, excel);
    if (bytes != null) {
      await File(yol).writeAsBytes(bytes);
      return yol;
    }
    throw Exception('Excel encode hatası');
  }

  Future<String> urunleriBarkomatikExcelEAktar(List<UrunModel> urunler) async =>
      urunleriExcelEAktar(urunler);

  // ── İÇE AKTAR (CORE) - KDV HESAPLAMALI ─────────────────────────────────
  Future<IceriAktarSonuc> exceldenurunleriBytesIceriAl(
    List<int> bytes, {
    void Function(int islemde, int toplam)? onProgress,
    // Kayıt aşaması (veritabanına yazma) ilerlemesi: (kaydedilen, toplam, ürün adı).
    void Function(int kaydedilen, int toplam, String urunAdi)? onKayitIlerleme,
  }) async {
    final excel = await compute(_decodeExcelIsolate, bytes);
    if (excel.tables.isEmpty) {
      throw Exception('Excel dosyasında sayfa bulunamadı');
    }

    final sheet = excel.tables[excel.tables.keys.first]!;
    if (sheet.rows.length < 2) {
      throw Exception('Excel dosyası en az 2 satır içermeli (başlık + veri)');
    }

    // BAŞLIKLARI OKU
    final headerRow = sheet.rows.first;
    final Map<String, int> kolonlar = {};
    
    for (int i = 0; i < headerRow.length; i++) {
      final cell = headerRow[i];
      final baslik = _getCellValue(cell);
      if (baslik.isNotEmpty) {
        kolonlar[baslik] = i;
        kolonlar[baslik.toLowerCase()] = i;
        kolonlar[_normalizeString(baslik)] = i;
      }
    }

    // ZORUNLU ALANLARI BUL
    final barkodIndex = _findColumn(kolonlar, 'barkod');
    final kodIndex = _findColumn(kolonlar, 'kod');
    final urunAdiIndex = _findColumn(kolonlar, 'urunAdi');
    final satisFiyatIndex = _findColumn(kolonlar, 'satisFiyati');

    if (barkodIndex == -1 && kodIndex == -1) {
      throw Exception('"Barkod" veya "Kod" sütunu bulunamadı');
    }
    if (urunAdiIndex == -1) {
      throw Exception('"Ürün Adı" sütunu bulunamadı');
    }
    if (satisFiyatIndex == -1) {
      throw Exception('"Satış Fiyatı" sütunu bulunamadı');
    }

    // Opsiyonel alanlar
    final alisFiyatIndex = _findColumn(kolonlar, 'alisFiyat');
    final alisFiyatKdvDahilIndex = _findColumn(kolonlar, 'alisFiyatKdvDahil');
    final birimIndex = _findColumn(kolonlar, 'birimAdi');
    final stokIndex = _findColumn(kolonlar, 'stok');
    final kdvIndex = _findColumn(kolonlar, 'kdvOran');
    final kategoriIndex = _findColumn(kolonlar, 'anaGrup');
    final aktifIndex = _findColumn(kolonlar, 'aktif');
    final markaIndex = _findColumn(kolonlar, 'marka');

    // İndirim ve ek sütunlar
    final indirimOraniIndex   = _findColumn(kolonlar, 'indirimOrani');
    final indirimliFiyatIndex = _findColumn(kolonlar, 'indirimliFiyat');
    final alan1Index           = _findColumn(kolonlar, 'alan1');
    final barkodlarIndex       = _findColumn(kolonlar, 'barkodlar');
    final eskiFiyatIndex       = _findColumn(kolonlar, 'eskiFiyat');
    final eskiFiyatTarihIndex  = _findColumn(kolonlar, 'eskiFiyatTarih');
    final promosyonGrupIndex   = _findColumn(kolonlar, 'promosyonGrup');
    final promosyonAktifIndex  = _findColumn(kolonlar, 'promosyonAktif');
    final receteKatsayiIndex   = _findColumn(kolonlar, 'receteKatsayi');
    final lotAciklamaIndex     = _findColumn(kolonlar, 'lotAciklama');
    final hacimIndex           = _findColumn(kolonlar, 'hacim');
    final evrakKontrolIndex    = _findColumn(kolonlar, 'evrakKontrolAktif');
    final netAlisFiyatIndex    = _findColumn(kolonlar, 'netAlisFiyat');

    final depo = UrunDeposu();
    int eklenen = 0, guncellenen = 0, hatali = 0, indirimliKaydedilen = 0, dusukFiyatKorunan = 0;
    final List<String> hataListesi = [];
    final int toplamSatir = sheet.rows.length - 1;
    final bekleyenSatirlar = <({UrunModel urun, int? mevcutId})>[];
    // Aynı mevcut ürün dosyada birden çok satırda geçerse: mevcutId → bekleyen
    // satır sırası. Sonraki satır, ÖNCEKİ satırın sonucuyla karşılaştırılır ve
    // onun yerine geçer (fiyat yalnız artar kuralı dosya içinde de geçerli:
    // 15 sonra 12 gelirse 15 kalır).
    final bekleyenSira = <int, int>{};

    for (int i = 1; i < sheet.rows.length; i++) {
      if (onProgress != null && i % 5 == 0) {
        onProgress(i - 1, toplamSatir);
        await Future.delayed(Duration.zero);
      }

      try {
        final row = sheet.rows[i];
        
        // Boş satır kontrolü
        bool bos = true;
        for (int j = 0; j < row.length; j++) {
          if (_getCellValue(row[j]).isNotEmpty) {
            bos = false;
            break;
          }
        }
        if (bos) continue;

        // ZORUNLU ALANLARI OKU
        final barkod = barkodIndex != -1 ? _getCellValue(row[barkodIndex]) : '';
        final kod = kodIndex != -1 ? _getCellValue(row[kodIndex]) : '';
        final urunAdi = _getCellValue(row[urunAdiIndex]);
        final satisFiyat = _getCellDouble(row[satisFiyatIndex]);

        final gercekKod = kod.isNotEmpty ? kod : barkod;
        if (gercekKod.isEmpty && urunAdi.isEmpty) continue;

        if (urunAdi.isEmpty) {
          hatali++;
          hataListesi.add('Satır ${i + 1}: Ürün Adı boş');
          continue;
        }

        if (satisFiyat == null || satisFiyat <= 0) {
          hatali++;
          hataListesi.add('Satır ${i + 1} ($urunAdi): Satış Fiyatı geçersiz');
          continue;
        }

        // OPSİYONEL ALANLARI OKU
        double alisFiyat = 0;
        double alisFiyatKdvDahil = 0;
        double kdvOran = 18;
        // Market denetimi 2026-11-28: KDV sütunu var ama BU satırda hücre
        // boşsa mevcut ürünün KDV'si sessizce %18'e çekiliyordu. Yalnız
        // satırda GERÇEKTEN yazılı KDV değeri mevcut ürüne uygulanır.
        var kdvBelirtildi = false;

        // KDV oranını oku
        if (kdvIndex != -1) {
          final kdvStr = _getCellValue(row[kdvIndex]);
          var kdvDeger = excelSayiAyristir(kdvStr);
          // Excel'de yüzde biçimli hücre 0.18 saklar → 18'e çevir.
          if (kdvDeger != null && kdvDeger > 0 && kdvDeger < 1) kdvDeger *= 100;
          if (kdvDeger != null && (kdvDeger < 0 || kdvDeger > 100)) {
            hatali++;
            hataListesi.add('Satır ${i + 1} ($urunAdi): KDV oranı 0-100 arasında olmalı');
            continue;
          }
          kdvBelirtildi = kdvDeger != null;
          kdvOran = kdvDeger ?? 18;
        }
        
        // Alış fiyatı (KDV hariç) var mı?
        final alisFiyatVal = alisFiyatIndex != -1 ? _getCellDouble(row[alisFiyatIndex]) : null;
        // KDV'li alış fiyatı var mı?
        final alisKdvliVal = alisFiyatKdvDahilIndex != -1 ? _getCellDouble(row[alisFiyatKdvDahilIndex]) : null;
        
        if (alisKdvliVal != null && alisKdvliVal > 0) {
          // KDV'li alış fiyatı varsa, KDV hariç fiyatı hesapla
          alisFiyatKdvDahil = alisKdvliVal;
          alisFiyat = kdvOran > 0 ? alisKdvliVal / (1 + kdvOran / 100) : alisKdvliVal;
        } else if (alisFiyatVal != null && alisFiyatVal > 0) {
          // KDV hariç alış fiyatı varsa, KDV'li fiyatı hesapla
          alisFiyat = alisFiyatVal;
          alisFiyatKdvDahil = alisFiyatVal * (1 + kdvOran / 100);
        } else {
          // Hiçbiri yoksa varsayılan 0
          alisFiyat = 0;
          alisFiyatKdvDahil = 0;
        }

        // İndirim alanlarını oku
        final indirimVarMi       = indirimOraniIndex != -1 || indirimliFiyatIndex != -1;
        final indirimOraniVal    = indirimOraniIndex != -1 ? _getCellDouble(row[indirimOraniIndex]) ?? 0.0 : 0.0;
        final indirimliFiyatVal  = indirimliFiyatIndex != -1 ? _getCellDouble(row[indirimliFiyatIndex]) ?? 0.0 : 0.0;
        // İskonto oranı 100 ve üstü / negatif olursa kasada negatif ya da
        // sıfır fiyat doğar → satır reddedilir.
        if (indirimOraniVal < 0 || indirimOraniVal >= 100) {
          hatali++;
          hataListesi.add('Satır ${i + 1} ($urunAdi): İndirim oranı 0-100 arasında olmalı');
          continue;
        }
        final alan1Val           = alan1Index != -1 ? _getCellValue(row[alan1Index]) : '';
        final eskiFiyatVal       = eskiFiyatIndex != -1 ? _getCellDouble(row[eskiFiyatIndex]) ?? 0.0 : 0.0;
        final eskiFiyatTarihStr  = eskiFiyatTarihIndex != -1 ? _getCellValue(row[eskiFiyatTarihIndex]) : '';
        final promosyonGrupVal   = promosyonGrupIndex != -1 ? _getCellValue(row[promosyonGrupIndex]) : '';
        final promosyonAktifVal  = promosyonAktifIndex != -1 ? _parseBoolean(_getCellValue(row[promosyonAktifIndex])) : false;
        final receteKatsayiVal   = receteKatsayiIndex != -1 ? _getCellDouble(row[receteKatsayiIndex]) ?? 1.0 : 1.0;
        final lotAciklamaVal     = lotAciklamaIndex != -1 ? _getCellValue(row[lotAciklamaIndex]) : '';
        final hacimVal           = hacimIndex != -1 ? _getCellDouble(row[hacimIndex]) ?? 0.0 : 0.0;
        final evrakKontrolVal    = evrakKontrolIndex != -1 ? _parseBoolean(_getCellValue(row[evrakKontrolIndex])) : false;
        final netAlisFiyatVal    = netAlisFiyatIndex != -1 ? _getCellDouble(row[netAlisFiyatIndex]) ?? 0.0 : 0.0;
        final eskiFiyatTarih     = eskiFiyatTarihStr.isNotEmpty ? excelTarihAyristir(eskiFiyatTarihStr) : null;

        // Mevcut ürünü bul — GÜNCELLEME mi (aşağıdaki kritik düzeltmeye
        // bkz.), yoksa YENİ KAYIT mı olduğunu bilmemiz, satırı nasıl
        // kuracağımızı belirliyor. (İndirim hesabından ÖNCE: indirim,
        // fiyat-yalnız-artar kuralından sonra GEÇERLİ satış fiyatıyla
        // hesaplanmalı.)
        UrunModel? mevcut;
        final aranacakBarkod = barkod.isNotEmpty ? barkod : kod;
        if (aranacakBarkod.isNotEmpty) {
          mevcut = await depo.barkodlaGetirPasifDahil(aranacakBarkod);
        }
        if (mevcut == null && kod.isNotEmpty) {
          mevcut = await depo.kodlaGetir(kod);
        }
        final oncekiSira = mevcut?.id == null ? null : bekleyenSira[mevcut!.id!];
        if (oncekiSira != null) mevcut = bekleyenSatirlar[oncekiSira].urun;

        // 🔴 FİYAT YALNIZ ARTAR (2026-11-24 kullanıcı kuralı): mevcut
        // üründe satış ve alış (KDV hariç + dahil) Excel'deki değer
        // YÜKSEKSE güncellenir, düşük/eşit/boşsa dokunulmaz. Bkz.
        // ExcelUrunBirlestirici.fiyatKarari.
        final alisSutunuVar = alisFiyatIndex != -1 || alisFiyatKdvDahilIndex != -1;
        final ExcelFiyatKarari? fiyatKarari;
        if (mevcut != null) {
          // 🔴 DERİN DENETİM (2026-11-09, #51): KDV sütunu yokken alış
          // fiyatı ürünün KENDİ KDV'si yerine varsayılan %18 ile
          // çevriliyordu (yanlış KDV hariç/dahil alış). Mevcut ürünün oranı
          // kullanılır.
          if (!kdvBelirtildi) {
            final oran = mevcut.alisKdvOran > 0 ? mevcut.alisKdvOran : UrunModel.kdvOranCoz(mevcut.kdvOran);
            if (alisFiyatKdvDahilIndex != -1 && alisFiyatKdvDahil > 0) {
              alisFiyat = ParaUtils.yuvarla(ParaUtils.kdvHaricFiyat(alisFiyatKdvDahil, oran));
            } else if (alisFiyatIndex != -1 && alisFiyat > 0) {
              alisFiyatKdvDahil = ParaUtils.yuvarla(ParaUtils.kdvDahilFiyat(alisFiyat, oran));
            }
          }
          fiyatKarari = ExcelUrunBirlestirici.fiyatKarari(
            mevcut: mevcut,
            satisFiyat: satisFiyat,
            alisFiyat: alisSutunuVar ? alisFiyat : null,
            alisFiyatKdvDahil: alisSutunuVar ? alisFiyatKdvDahil : null,
            alisKdvDahilEsas: alisKdvliVal != null && alisKdvliVal > 0,
            yeniKdvOran: kdvBelirtildi ? kdvOran : null,
          );
          if (fiyatKarari.dusukFiyatKorundu) dusukFiyatKorunan++;
        } else {
          fiyatKarari = null;
        }
        final gecerliSatis = fiyatKarari?.satis ?? satisFiyat;

        // İndirimOranı hesapla (sadece Excel'de indirimle ilgili EN AZ
        // bir sütun varsa — bkz. aşağıdaki GÜNCELLEME notu):
        // - Excel'de oran varsa kullan
        // - Sadece indirimli fiyat varsa → orandan hesapla
        // - İkisi de varsa Excel oranını kullan
        double finalIndirimOrani = 0;
        if (indirimVarMi) {
          if (indirimOraniVal > 0) {
            finalIndirimOrani = indirimOraniVal;
          } else if (indirimliFiyatVal > 0 && gecerliSatis > 0 && indirimliFiyatVal < gecerliSatis) {
            // İndirimli fiyattan oranı hesapla
            finalIndirimOrani = ((gecerliSatis - indirimliFiyatVal) / gecerliSatis) * 100;
          }
        }
        final otomatikInd = finalIndirimOrani > 0;
        if (otomatikInd) indirimliKaydedilen++;

        final birim = birimIndex != -1 ? _getCellValue(row[birimIndex]) : '';
        // 🔴 Derin analizde bulundu: satisFiyat geçersizse satır
        // reddediliyor, alisFiyat geçersizse 0'a çekiliyordu — ama stok
        // için HİÇBİR koruma yoktu; negatif bir stok değeri (yazım
        // hatası, bozuk export) sessizce urunler.stok'a yazılıp stok
        // değeri raporlarını ve negatif-stok varsayımı yapan kodu
        // bozabiliyordu. alisFiyat ile aynı desende 0'a çekiliyor.
        final stokHam = stokIndex != -1 ? _getCellDouble(row[stokIndex]) ?? 0.0 : 0.0;
        final stok = stokHam < 0 ? 0.0 : stokHam;
        final kategori = kategoriIndex != -1 ? _getCellValue(row[kategoriIndex]) : '';
        final aktifRaw = aktifIndex != -1 ? _getCellValue(row[aktifIndex]) : '';
        final marka = markaIndex != -1 ? _getCellValue(row[markaIndex]) : '';

        final UrunModel urun;
        if (mevcut != null && fiyatKarari != null) {
          // 🔴🔴🔴 KRİTİK KÖK NEDEN DÜZELTMESİ (ürün kaydı derin
          // analizi — kullanıcı isteği: "ürün kaydını detaylı incele,
          // excel içeri alma sıkıntısız olsun"): ÖNCEDEN bu GÜNCELLEME
          // dalında da, Excel'de HİÇ OLMAYAN her alan için VARSAYILAN
          // değerlerle sıfırdan bir UrunModel kurulup mevcut ürünün
          // TÜM satırının üzerine YAZILIYORDU. Sonuç — sırf fiyat/stok
          // güncellemek için hazırlanmış, birkaç sütunlu tipik bir
          // tedarikçi Excel'i yeniden içe aktarıldığında, o üründe daha
          // önce ayarlanmış HER ŞEY sessizce SIFIRLANIYORDU:
          //   • global_id YENİ bir UUID'e değişiyordu → bulut senkron
          //     kimliği kopuyor, bir sonraki gönderimde AYNI ürün
          //     bulutta MÜKERRER bir satır olarak beliriyordu.
          //   • qr_menude (QR Menüde Göster) HER ZAMAN false'a
          //     düşüyordu — "QR menüde ürünler kayboldu" şikayetinin
          //     olası kök nedenlerinden biri tam olarak buydu.
          //   • Stok sütunu OLMAYAN bir fiyat-listesi Excel'i, mevcut
          //     STOĞU SIFIRLIYORDU — sessiz, geri alınamaz envanter
          //     kaybı.
          //   • minimum/maksimum stok eşiği, seri/lot takibi, toptan
          //     satış fiyat/koşulları, puan oranı, resim, muhasebe
          //     kodu, PLU, ölçüler (en/boy/yükseklik/ağırlık) ve
          //     onlarca alan daha aynı şekilde varsayılana dönüyordu.
          // Artık GÜNCELLEME'de sıfırdan bir model KURULMUYOR — mevcut
          // kaydın ÜZERİNE, SADECE Excel satırında GERÇEKTEN VAR OLAN
          // (sütunu bulunan) alanlar copyWith ile uygulanıyor; Excel'de
          // olmayan/boş bırakılmış her şey OLDUĞU GİBİ korunuyor —
          // global_id ve qr_menude dahil (bu ikisi hiç parametre
          // olarak verilmiyor, copyWith otomatik olarak mevcut kaydın
          // değerini korur).
          // Fiyatlar: fiyatKarari (yalnız artar) — alış null = dokunma.
          urun = ExcelUrunBirlestirici.guncellemeIcinBirlestir(
            mevcut: mevcut,
            urunAdi: urunAdi,
            satisFiyat: fiyatKarari.satis,
            kod: gercekKod.isNotEmpty ? gercekKod : null,
            barkod: barkod.isNotEmpty ? barkod : (kod.isNotEmpty ? kod : null),
            barkodlar: barkodlarIndex != -1
                ? (row[barkodlarIndex]?.value?.toString().trim().isNotEmpty == true
                    ? row[barkodlarIndex]!.value.toString().trim()
                    : null)
                : null,
            birim: birim.isNotEmpty ? birim : null,
            alisFiyat: fiyatKarari.alis,
            alisFiyatKdvDahil: fiyatKarari.alisKdvDahil,
            stok: stokIndex != -1 ? stok : null,
            kdvOran: kdvBelirtildi ? kdvOran : null,
            anaGrup: kategori.isNotEmpty ? kategori : null,
            aktif: aktifIndex != -1 ? _parseBoolean(aktifRaw, defaultValue: true) : null,
            marka: marka.isNotEmpty ? marka : null,
            alan1: alan1Val.isNotEmpty ? alan1Val : null,
            indirimOrani: indirimVarMi ? finalIndirimOrani : null,
            otomatikIndirim: indirimVarMi ? otomatikInd : null,
            indirimliFiyatKayitli: indirimVarMi ? ((indirimliFiyatVal > 0 && indirimliFiyatVal < gecerliSatis) ? indirimliFiyatVal : 0) : null,
            eskiFiyat: eskiFiyatIndex != -1 ? eskiFiyatVal : null,
            eskiFiyatTarih: eskiFiyatTarih,
            promosyonGrup: promosyonGrupVal.isNotEmpty ? promosyonGrupVal : null,
            promosyonAktif: promosyonAktifIndex != -1 ? promosyonAktifVal : null,
            receteKatsayi: receteKatsayiIndex != -1 ? receteKatsayiVal : null,
            lotAciklama: lotAciklamaVal.isNotEmpty ? lotAciklamaVal : null,
            hacim: hacimIndex != -1 ? hacimVal : null,
            evrakKontrolAktif: evrakKontrolIndex != -1 ? evrakKontrolVal : null,
            netAlisFiyat: netAlisFiyatIndex != -1 ? netAlisFiyatVal : null,
            lastUpdated: DateTime.now().toIso8601String(),
          );
        } else {
          // YENİ KAYIT: bu ürün lokalde hiç yok — kaybedecek eski veri
          // olmadığı için tüm alanlar (Excel'de yoksa makul
          // varsayılanlarla) sıfırdan kuruluyor, eskisi gibi.
          urun = UrunModel(
            id: null,
            kod: gercekKod.isNotEmpty ? gercekKod : null,
            barkod: barkod.isNotEmpty ? barkod : (kod.isNotEmpty ? kod : null),
            barkodlar: barkodlarIndex != -1
                ? (row[barkodlarIndex]?.value?.toString().trim().isNotEmpty == true
                    ? row[barkodlarIndex]!.value.toString().trim()
                    : null)
                : null,
            urunAdi: urunAdi,
            alternatifUrunAdi: null,
            birimAdi: birim.isNotEmpty ? birim : 'Adet',
            alisFiyat: alisFiyat,
            alisFiyatKdvDahil: alisFiyatKdvDahil,
            satisFiyati: satisFiyat,
            stok: stok,
            toplamMaliyet: 0,
            toplamStok: 0,
            alisKdvOran: kdvOran,
            kdvOran: kdvOran.toStringAsFixed(0),
            anaGrup: kategori.isNotEmpty ? kategori : null,
            altGrup: null,
            aktif: _parseBoolean(aktifRaw, defaultValue: true),
            seriNoTakibi: false,
            lotTakibi: false,
            lotNo: null,
            sonKullanmaTarihi: null,
            alan1: alan1Val.isNotEmpty ? alan1Val : null,
            alan2: null,
            alan3: null,
            alan4: null,
            paraBirimi: 'TRY',
            indirimOrani: finalIndirimOrani,
            otomatikIndirim: otomatikInd,
            indirimliFiyatKayitli: (indirimliFiyatVal > 0 && indirimliFiyatVal < gecerliSatis) ? indirimliFiyatVal : 0,
            eskiFiyat: eskiFiyatVal,
            eskiFiyatTarih: eskiFiyatTarih,
            promosyonGrup: promosyonGrupVal.isNotEmpty ? promosyonGrupVal : null,
            promosyonAktif: promosyonAktifVal,
            receteKatsayi: receteKatsayiVal,
            lotAciklama: lotAciklamaVal.isNotEmpty ? lotAciklamaVal : null,
            hacim: hacimVal,
            evrakKontrolAktif: evrakKontrolVal,
            netAlisFiyat: netAlisFiyatVal,
            sonAlimIndirimOran: 0,
            minimumStok: 0,
            maksimumStok: 0,
            maksimumSatirMiktari: 0,
            renk: null,
            beden: null,
            sube: null,
            resimYolu: null,
            uretici: null,
            marka: marka.isNotEmpty ? marka : null,
            model: null,
            grupSorumlusu: null,
            mensei: null,
            rafNumarasi: null,
            rafOmru: null,
            pluNumarasi: null,
            puanOrani: 0,
            muhasebeKodu: null,
            muafiyetKodu: null,
            resmiBakiye: 0,
            barkodOlcuBirimi: null,
            en: 0,
            boy: 0,
            yukseklik: 0,
            agirlik: 0,
            eskiKodu: null,
            kartTipi: 'Standart',
            seriNumarasi: null,
            fiyatGuncellemeTarih: null,
            fiyatGuncelleyenKullanici: null,
            barkodYazdirmaTarih: null,
            barkodYazdiranKullanici: null,
            maliyetGuncellemeTarih: null,
            maliyetGuncelleyenKullanici: null,
            guncellemeTarihi: null,
            kayitTarihi: null,
            guncelleyenKullanici: null,
            kaydedenKullanici: null,
            lastUpdated: DateTime.now().toIso8601String(),
            syncStatus: 'synced',
            isDeleted: false,
          );
        }

        // ÖNCEDEN BURADA HER SATIR İÇİN AYRI AYRI await depo.ekle()/
        // guncelle() ÇAĞRILIYORDU — kullanıcının bildirdiği gibi 4000
        // satırlık bir Excel için bu ÇOK YAVAŞ oluyordu (binlerce ayrı
        // veritabanı işlemi). Artık sadece LİSTEYE ekleniyor, gerçek
        // veritabanı yazma işlemi döngü BİTTİKTEN SONRA TEK bir
        // transaction içinde topluca yapılıyor — büyük bir hız artışı.
        final satir = (urun: urun, mevcutId: mevcut?.id);
        if (oncekiSira != null) {
          bekleyenSatirlar[oncekiSira] = satir;
        } else {
          if (mevcut?.id != null) bekleyenSira[mevcut!.id!] = bekleyenSatirlar.length;
          bekleyenSatirlar.add(satir);
        }
      } catch (e) {
        hatali++;
        hataListesi.add('Satır ${i + 1}: $e');
      }
    }

    // Gerçek veritabanı yazma işlemi burada, TEK bir transaction
    // içinde topluca yapılıyor (bkz. yukarıdaki not).
    if (bekleyenSatirlar.isNotEmpty) {
      final sonuc = await depo.topluEkleGuncelle(bekleyenSatirlar,
          onIlerleme: onKayitIlerleme);
      eklenen = (sonuc['eklenen'] as int?) ?? 0;
      guncellenen = (sonuc['guncellenen'] as int?) ?? 0;
      // bkz. UrunDeposu.topluEkleGuncelle üzerindeki kritik düzeltme
      // notu — transaction içinde sessizce atlanan satırlar artık
      // burada da 'hatalı' sayısına ve listesine yansıtılıyor.
      final topluHatalari = (sonuc['hatalar'] as List?)?.cast<String>() ?? const [];
      hatali += topluHatalari.length;
      hataListesi.addAll(topluHatalari);
    }

    return IceriAktarSonuc(
      eklenen: eklenen,
      guncellenen: guncellenen,
      hatali: hatali,
      hatalar: hataListesi,
      toplam: toplamSatir,
      indirimliKaydedilen: indirimliKaydedilen,
      dusukFiyatKorunan: dusukFiyatKorunan,
    );
  }
}
