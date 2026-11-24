// lib/widgetlar/cari/cari_excel_ice_aktar_yardimcisi.dart
// Tek sorumluluk: Excel'den cari içe aktarma akışını (dosya seç → işle →
// sonuç/hata dialog'u göster) tek bir yerden sunmak. lib/widgetlar/urun/
// excel_ice_aktar_yardimcisi.dart (ürün) ile AYNI desen — kullanıcı isteği,
// 2026-09-21.
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../servisler/excel_servisi.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';
import '../ortak/ilerleme_penceresi.dart';

class CariExcelIceAktarYardimcisi {
  /// Excel dosyası seçtirir, carileri içe aktarır ve sonucu dialog ile
  /// gösterir. Başarılı olursa [onTamamlandi] çağrılır (liste yenilensin diye).
  static Future<void> iceAktar(BuildContext context, {required VoidCallback onTamamlandi}) async {
    try {
      final dosya = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );
      if (dosya == null) return;
      final Uint8List fileBytes = await dosya.readAsBytes();

      if (!context.mounted) return;
      final ilerleme = IlerlemePenceresi.ac(context,
          baslik: 'Cariler içe alınıyor', asama: 'Excel dosyası okunuyor…');
      CariIceAktarSonuc? sonuc;
      try {
        sonuc = await ExcelServisi().exceldenCarileriBytesIceriAl(fileBytes,
            onIlerleme: (i, n, unvan) =>
                ilerleme.guncelle(i, n, asama: 'Kaydediliyor', ayrinti: unvan));
      } catch (e) {
        ilerleme.kapat();
        if (context.mounted) BildirimServisi.hata(context, 'Excel işleme hatası: $e');
        return;
      } finally {
        // Hata da olsa pencere MUTLAKA kapanır (birden çok çağrı güvenli).
        ilerleme.kapat();
      }
      if (!context.mounted) return;

      if (sonuc.basarili > 0) {
        onTamamlandi();
        if (context.mounted) _sonucDialog(context, sonuc);
      } else {
        if (context.mounted) _hataDialog(context, sonuc);
      }
    } catch (e) {
      // İlerleme penceresi yukarıda her durumda kapatılır; körlemesine pop()
      // YAPILMAZ (pencere zaten kapanmışsa alttaki ekranı kapatırdı).
      if (context.mounted) BildirimServisi.hata(context, 'Hata: $e');
    }
  }

  static void _sonucDialog(BuildContext context, CariIceAktarSonuc sonuc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.check_circle, color: TsRenk.basarili), SizedBox(width: 8),
          Text('İçe Aktarma Tamamlandı'),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _sonucSatiri('Eklenen Cari', sonuc.eklenen, TsRenk.basarili),
          _sonucSatiri('Güncellenen Cari', sonuc.guncellenen, TsRenk.bilgi),
          if (sonuc.acilisBakiyesiYazilan > 0)
            _sonucSatiri('Açılış Bakiyesi Yazılan', sonuc.acilisBakiyesiYazilan, TsRenk.uyari),
          if (sonuc.hatali > 0) _sonucSatiri('Hatalı Satır', sonuc.hatali, TsRenk.hata),
          const SizedBox(height: 8),
          Text('Toplam ${sonuc.toplam} satır işlendi'),
          if (sonuc.acilisBakiyesiYazilan > 0)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: TsRenk.zemin(TsRenk.uyari),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: const Row(children: [
                Icon(Icons.info_outline, color: TsRenk.uyari, size: 16),
                SizedBox(width: 8),
                Expanded(child: Text(
                  'Yeni eklenen carilerin Excel\'deki Borç/Alacak tutarı '
                  '"Açılış Bakiyesi" hareketi olarak işlendi. Zaten kayıtlı '
                  'carilerin bakiyesine dokunulmadı.',
                  style: TextStyle(fontSize: 11),
                )),
              ]),
            ),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }

  static void _hataDialog(BuildContext context, CariIceAktarSonuc? sonuc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.error_outline, color: TsRenk.hata), SizedBox(width: 8),
          Text('İçe Aktarma Başarısız'),
        ]),
        content: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.5),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Hiç cari eklenemedi/güncellenemedi.'),
            if (sonuc != null && sonuc.hatalar.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Hatalar:', style: TextStyle(fontWeight: FontWeight.bold)),
              ...sonuc.hatalar.take(5).map((h) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• ${h.length > 200 ? '${h.substring(0, 200)}…' : h}',
                    style: const TextStyle(fontSize: 12)),
              )),
            ],
          ])),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
      ),
    );
  }

  static Widget _sonucSatiri(String etiket, int sayi, Color renk) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(etiket, style: const TextStyle(fontSize: 14)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
                color: renk.withAlpha(26),
                borderRadius: BorderRadius.circular(12)),
            child: Text('$sayi', style: TextStyle(fontWeight: FontWeight.w700, color: renk)),
          ),
        ]),
      );
}
