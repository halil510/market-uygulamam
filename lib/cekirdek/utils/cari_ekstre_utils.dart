// lib/cekirdek/utils/cari_ekstre_utils.dart
//
// Cari ekstresinde "satıştan sonraki bakiye" sütununun saf hesabı.
//
// ÖNCEDEN: ekran, açılış anındaki cari bakiyesinden başlayıp yalnız SATIŞ
// toplamlarını çıkararak geriye gidiyordu → tahsilat/iade gibi diğer hareketler
// yok sayılıyor, satıştan sonra panel yenilenince de eski bakiye kalıyordu
// (telefon, 2026-12-01: bakiye 580 iken satır 500 gösteriyordu).
// ŞİMDİ: tüm cari hareketleri tarih sırasıyla toplanır; her satışın kendi
// hareketinden SONRAKİ bakiye döner (cari bakiyesi zaten hareketlerden türer).
import '../../modeller/cari_hareket_model.dart';
import 'para_utils.dart';

/// [hareketler] eskiden yeniye sıralı olmalı. Dönen harita: satış id →
/// o satışın hareketinden sonraki yürüyen bakiye (borç − alacak).
Map<int, double> satisSonrasiBakiyeler(Iterable<CariHareketModel> hareketler) {
  final sonuc = <int, double>{};
  var toplam = 0.0;
  for (final h in hareketler) {
    toplam = ParaUtils.yuvarla(toplam + h.borc - h.alacak);
    if (h.fisTipi == 'Satış' && h.fisId != null) {
      sonuc[h.fisId!] = toplam;
    }
  }
  return sonuc;
}
