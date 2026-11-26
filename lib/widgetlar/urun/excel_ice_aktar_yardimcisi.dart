// lib/widgetlar/urun/excel_ice_aktar_yardimcisi.dart
// Tek sorumluluk: Excel'den ürün içe aktarma akışını (dosya seç → işle →
// sonuç/hata dialog'u göster) tek bir yerden sunmak. Ayarlar ekranındaki
// orijinal akışla aynı mantık — kod tekrarını önlemek için buraya taşındı.
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../servisler/excel_servisi.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';
import '../ortak/ilerleme_penceresi.dart';

class ExcelIceAktarYardimcisi {
  /// Excel/CSV dosyası seçtirir, ürünleri içe aktarır ve sonucu dialog ile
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
      final sonuc = await urunleriIlerlemeyleIceAl(context, fileBytes);
      if (sonuc == null || !context.mounted) return;

      if ((sonuc.eklenen + sonuc.guncellenen) > 0) {
        onTamamlandi();
        if (context.mounted) _sonucDialog(context, sonuc);
      } else {
        if (context.mounted) _hataDialog(context, sonuc);
      }
    } catch (e) {
      // İlerleme penceresi urunleriIlerlemeyleIceAl içinde her durumda
      // kapatılır; burada körlemesine pop() YAPILMAZ (önceden yapılıyordu →
      // pencere zaten kapanmışsa alttaki ekran kapanabiliyordu).
      if (context.mounted) BildirimServisi.hata(context, 'Hata: $e');
    }
  }

  /// Ürün Excel'ini ilerleme penceresiyle içe alır (Ürün listesi ve Ayarlar
  /// ekranı ortak kullanır). Pencere hata da olsa MUTLAKA kapanır. Hata
  /// olursa kullanıcıya gösterilir ve null döner.
  static Future<IceriAktarSonuc?> urunleriIlerlemeyleIceAl(
      BuildContext context, List<int> fileBytes) async {
    final ilerleme = IlerlemePenceresi.ac(context,
        baslik: 'Ürünler içe alınıyor', asama: 'Excel dosyası okunuyor…');
    try {
      return await ExcelServisi().exceldenurunleriBytesIceriAl(
        fileBytes,
        onProgress: (i, n) =>
            ilerleme.guncelle(i, n, asama: 'Satırlar kontrol ediliyor'),
        onKayitIlerleme: (i, n, ad) =>
            ilerleme.guncelle(i, n, asama: 'Kaydediliyor', ayrinti: ad),
      );
    } catch (e) {
      ilerleme.kapat();
      if (context.mounted) BildirimServisi.hata(context, 'Excel işleme hatası: $e');
      return null;
    } finally {
      ilerleme.kapat();
    }
  }

  static void _sonucDialog(BuildContext context, IceriAktarSonuc sonuc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.check_circle, color: TsRenk.basarili), SizedBox(width: 8),
          Text('İçe Aktarma Tamamlandı'),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _sonucSatiri('Eklenen Ürün', sonuc.eklenen, TsRenk.basarili),
          _sonucSatiri('Güncellenen Ürün', sonuc.guncellenen, TsRenk.bilgi),
          if (sonuc.indirimliKaydedilen > 0)
            _sonucSatiri('Otomatik İndirimli', sonuc.indirimliKaydedilen, TsRenk.uyari),
          if (sonuc.dusukFiyatKorunan > 0)
            _sonucSatiri('Fiyatı Korunan', sonuc.dusukFiyatKorunan, TsRenk.bilgi),
          if (sonuc.hatali > 0) _sonucSatiri('Hatalı Satır', sonuc.hatali, TsRenk.hata),
          const SizedBox(height: 8),
          Text('Toplam ${sonuc.toplam} satır işlendi'),
          if (sonuc.dusukFiyatKorunan > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${sonuc.dusukFiyatKorunan} üründe Excel fiyatı mevcut fiyattan düşük '
                'olduğu için fiyata dokunulmadı (fiyat yalnız artar).',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          if (sonuc.indirimliKaydedilen > 0)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: TsRenk.zemin(TsRenk.uyari),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(children: [
                const Icon(Icons.local_offer, color: TsRenk.uyari, size: 16),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  '${sonuc.indirimliKaydedilen} üründe otomatik indirim aktif edildi. '
                  'Hızlı satışta barkod okutunca indirimli fiyat uygulanır.',
                  style: const TextStyle(fontSize: 11),
                )),
              ]),
            ),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }

  static void _hataDialog(BuildContext context, IceriAktarSonuc? sonuc) {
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
            const Text('Hiç ürün eklenemedi.'),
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
