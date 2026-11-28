// lib/cekirdek/utils/nakit_alinti.dart
//
// Hızlı Satış "Nakit Ödeme" penceresinde kasiyerin yazdığı "alınan tutar"ın
// doğrulanması (tek kaynak — ekran ve test aynı kuralı kullanır).
//
// 🔴 DÜZELTME (market denetimi 2026-11-28): önceden eksik ya da 0 tutar
// yazılınca satış TAM tutarla kaydediliyor, kasaya yalnız yazılan tutar
// (0 ise hiçbir hareket) giriyordu → kasa açığı. Ayrıca "1.500" gibi tek
// noktalı yazım 1,5 sayıldığı için sessizce eksik kalıyordu.
import 'para_utils.dart';

class NakitAlintiSonucu {
  /// Geçerliyse alınan tutar (boş bırakılırsa satış toplamı).
  final double? tutar;

  /// Geçersizse kasiyere gösterilecek açıklama.
  final String? hata;

  const NakitAlintiSonucu.gecerli(double this.tutar) : hata = null;
  const NakitAlintiSonucu.hatali(String this.hata) : tutar = null;

  bool get gecerli => tutar != null;
}

NakitAlintiSonucu nakitAlintiDogrula(String metin, double toplam) {
  final txt = metin.trim();
  final val = txt.isEmpty ? toplam : ParaUtils.sayiCoz(txt);
  if (val == null) {
    return const NakitAlintiSonucu.hatali('Geçerli bir tutar yazın.');
  }
  if (ParaUtils.yuvarla(val) < ParaUtils.yuvarla(toplam)) {
    return NakitAlintiSonucu.hatali(
        'Alınan tutar eksik (${ParaUtils.formatla(toplam - val)}). '
        'Kısmi ödeme için "Karma" veya "Cari" seçin.');
  }
  return NakitAlintiSonucu.gecerli(ParaUtils.yuvarla(val));
}
