// Regresyon: çekmede kasa/stok hareketinin referans_id'si (polimorfik, zorunlu
// DEĞİL) çözülemeyince alan silinip satır bağlantısız ekleniyordu ve sonraki
// turlar "Değişiklik yok" diyerek bir daha onarmıyordu (MKP2026220000006).
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/servisler/kolon_haritalama.dart';
import 'package:market_plus/servisler/supabase_sync_servisi.dart';

void main() {
  group('polimorfikReferansBeklesinMi', () {
    test('ebeveyn bulutta var, ilk denemede → satır BEKLETİLİR', () {
      expect(polimorfikReferansBeklesinMi(oncekiDeneme: 0, ebeveynKaliciYok: false), isTrue);
      expect(polimorfikReferansBeklesinMi(oncekiDeneme: 3, ebeveynKaliciYok: false), isTrue);
    });

    test('ebeveyn bulutta kalıcı yoksa bekletilmez (sonsuz döngü yok)', () {
      expect(polimorfikReferansBeklesinMi(oncekiDeneme: 0, ebeveynKaliciYok: true), isFalse);
    });

    test('4 tur beklendiyse bekletilmez, satır kaybolmaz', () {
      expect(polimorfikReferansBeklesinMi(oncekiDeneme: 4, ebeveynKaliciYok: false), isFalse);
    });
  });

  group('KolonHaritalama.polimorfikKolonMu', () {
    test('hareket tablolarının referans sütunu polimorfik', () {
      expect(KolonHaritalama.polimorfikKolonMu('kasa_hareketleri', 'referans_id'), isTrue);
      expect(KolonHaritalama.polimorfikKolonMu('stok_hareket', 'referans_id'), isTrue);
      expect(KolonHaritalama.polimorfikKolonMu('cari_hareket', 'fis_id'), isTrue);
    });

    test('sabit FK sütunları ve başka tablolar polimorfik DEĞİL (davranış değişmez)', () {
      expect(KolonHaritalama.polimorfikKolonMu('satis_kalem', 'satis_id'), isFalse);
      expect(KolonHaritalama.polimorfikKolonMu('kasa_hareketleri', 'sube_id'), isFalse);
      expect(KolonHaritalama.polimorfikKolonMu('urunler', 'referans_id'), isFalse);
    });
  });
}
