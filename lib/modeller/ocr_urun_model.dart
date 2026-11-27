// lib/modeller/ocr_urun_model.dart
// OCR'den çıkan her bir ürün için güven skorlu model
import '../cekirdek/utils/para_utils.dart';

class OcrUrunModel {
  final String? urunAdi;
  final double? miktar;
  final String? birimAdi;
  final double? birimFiyat;
  final double? toplamTutar;
  final double? kdvOrani;
  final double? iskontoOrani;
  final String? kod;

  /// Koli/kasa satırında bir kolinin içindeki adet (AI'nın okuduğu).
  final double? koliIciAdet;

  /// Satırın tüm iskonto TUTARLARININ toplamı (alt satırlardaki "-61,19").
  final double? iskontoTutari;

  /// Faturadaki ayrı "Toplam Adet" (Top.Ad.) sütunu.
  final double? toplamAdet;

  /// Birim fiyat KDV DAHİL yazılmış mı (perakende fiş).
  final bool fiyatKdvDahil;
  double guven; // final değil, sonradan değiştirilebilir

  OcrUrunModel({
    this.urunAdi,
    this.miktar,
    this.birimAdi,
    this.birimFiyat,
    this.toplamTutar,
    this.kdvOrani,
    this.iskontoOrani,
    this.kod,
    this.koliIciAdet,
    this.iskontoTutari,
    this.toplamAdet,
    this.fiyatKdvDahil = false,
    this.guven = 0.0,
  });

  /// JSON'dan dönüştürme
  factory OcrUrunModel.fromJson(Map<String, dynamic> json) {
    return OcrUrunModel(
      urunAdi: json['urun_adi']?.toString(),
      miktar: _toDouble(json['miktar']),
      birimAdi: json['birim_adi']?.toString(),
      birimFiyat: _toDouble(json['birim_fiyat']),
      toplamTutar: _toDouble(json['toplam_tutar']),
      kdvOrani: _toDouble(json['kdv_orani']),
      iskontoOrani: _toDouble(json['iskonto_orani']),
      kod: json['kod']?.toString(),
      koliIciAdet: _toDouble(json['koli_ici_adet']),
      iskontoTutari: _toDouble(json['iskonto_tutari']),
      toplamAdet: _toDouble(json['toplam_adet']),
      fiyatKdvDahil:
          json['fiyat_kdv_dahil'] == true ||
          json['fiyat_kdv_dahil']?.toString().toLowerCase() == 'true',
      guven: _toDouble(json['guven']) ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'urun_adi': urunAdi,
    'miktar': miktar,
    'birim_adi': birimAdi,
    'birim_fiyat': birimFiyat,
    'toplam_tutar': toplamTutar,
    'kdv_orani': kdvOrani,
    'iskonto_orani': iskontoOrani,
    'kod': kod,
    'koli_ici_adet': koliIciAdet,
    'iskonto_tutari': iskontoTutari,
    'toplam_adet': toplamAdet,
    'fiyat_kdv_dahil': fiyatKdvDahil,
    'guven': guven,
  };

  /// Kopyalama metodu (guven güncellemek için)
  OcrUrunModel copyWith({double? guven}) {
    return OcrUrunModel(
      urunAdi: urunAdi,
      miktar: miktar,
      birimAdi: birimAdi,
      birimFiyat: birimFiyat,
      toplamTutar: toplamTutar,
      kdvOrani: kdvOrani,
      iskontoOrani: iskontoOrani,
      kod: kod,
      koliIciAdet: koliIciAdet,
      iskontoTutari: iskontoTutari,
      toplamAdet: toplamAdet,
      fiyatKdvDahil: fiyatKdvDahil,
      guven: guven ?? this.guven,
    );
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) {
      // "2.155,92 TL", "%7,00" → ParaUtils.sayiCoz (CLAUDE.md §3.1). Önceden
      // ',' → '.' yapılıp double.tryParse: "2.155,92" → "2.155.92" → null,
      // fiyat hiç gelmiyordu.
      return ParaUtils.sayiCoz(v.replaceAll(RegExp(r'[^\d.,\-]'), ''));
    }
    return null;
  }
}
