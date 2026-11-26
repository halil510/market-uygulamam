# Terazi Altyapısı — Etiketli + Canlı (2026-11-26)

Durum: **KURULDU** (cihazsız; deneme terazisi ve testlerle doğrulandı). Gerçek terazi alınınca
yalnız Ayarlar → Terazi'den bağlantı seçilip denenir; kod değişikliği gerekmemesi hedeflendi.

## 1. Kullanım (terazi alınınca)

**Etiketli terazi (reyon: manav, şarküteri):**
1. Terazide her ürüne bir ürün kodu verin (ör. 123). Uygulamada ürün kartının **barkod** alanına
   aynı kodu yazın (`00123` ya da `123` — ikisi de bulunur), birimi **KG** yapın.
2. Ayarlar → **Terazi Ayarları** → "Etiketli Terazi": terazi etikete ne basıyor?
   - Önek (çoğunlukla 27, 28 ya da 20–29), ürün kodu hanesi (çoğunlukla 5), değer: **ağırlık** ya da **fiyat**.
   - "Etiket dene" kutusuna gerçek bir etiketi okutun → kod, ağırlık/tutar ve eşleşen ürün görünür.
3. Kaydet. Kasa, iade, mal alımı etiketi bu biçimle çözer.

**Canlı terazi (kasada, kabloyla):**
1. Ayarlar → Terazi Ayarları → "Canlı Terazi":
   - Bağlantı: **Seri port (COM)** (Windows, RS-232 ya da USB çevirici) · **USB (OTG)** (Android) ·
     **Ağ (TCP)** (Ethernet'li terazi / seri→Ethernet çevirici) · **Deneme terazisi** (cihazsız).
   - Port, hız (çoğunlukla 9600), veri biti / eşlik / dur biti (çoğunlukla 8-N-1) — terazinin kılavuzundan.
   - Protokol: **CAS**, **Mettler Toledo 8217** ya da **Genel** (bilinmeyen marka).
   - Çalışma şekli: terazi kendisi sürekli yolluyorsa **Sürekli**, istenince cevaplıyorsa **Sorgu**.
2. **Kaydet ve Bağlan** → "Canlı Durum" kartında ağırlık görünmeli. Görünmüyorsa **Ham veri**
   kutusuna bakın: terazinin gönderdiği her şey orada (yazı + onaltılık). Hiç veri yoksa port/hız/kablo;
   veri var ama ağırlık yoksa protokol yanlış. Ham veriyi Claude'a gönderin → profil eklenir.
3. Kasada birimi KG / GRAM olan ürün okutulunca miktar penceresinin üstünde canlı ağırlık şeridi çıkar;
   SABİT olunca miktar kutusu dolar, kasiyer **Ekle / Enter**.
4. İade (Ürün Ara) ve Mal Alımı'nda KG ürünün miktar kutusunda **⚖ Teraziden al** düğmesi var.

## 2. Sıfır hata kuralları (kodda zorunlu, testli)

| Kural | Nerede |
|---|---|
| Yalnız SABİT ağırlık (terazinin ST bilgisi ya da art arda 3 aynı okuma) | `TartimDegerlendirici` |
| ≥ en az tartım (varsayılan 0,020 kg), ≤ kapasite; aşırı yük / eksi reddedilir | `TartimDegerlendirici` |
| **Sıfıra dönüş kilidi**: eklenen tartım, terazi boşalmadan tekrar alınmaz | `TartimDegerlendirici`, `TeraziServisi.kabulEdildi` |
| Otomatik sepete ekleme YOK — kasiyer onaylar; elle yazınca terazi kutuya dokunmaz | kasa kg penceresi |
| Cevap yoksa (varsayılan 2 sn) kasa elle girişe düşer; kopunca 5 sn'de bir yeniden bağlanır | `TeraziServisi` |
| Pound (lb) çerçevesi reddedilir (yanlış kg olmasın) | `TeraziCozucu` |
| Fiyatlı etikette ağırlık = tutar ÷ ürün kg fiyatı; fiyat 0 ise eklenmez | `TartimBarkodSonuc.gramHesapla` |
| Birimi ADET olan ürüne terazi etiketi → sormadan eklenmez | kasa |
| Hızlı İade (adet) tartılı ürünü kabul etmez → Ürün Ara sekmesi | iade |

Yasal not: ticari satışta onaylı (M işaretli) terazi zorunludur; uygulama terazinin ölçtüğünü taşır.

## 3. Kod yapısı

```
lib/cekirdek/terazi/                 (saf Dart, cihazsız test edilir)
  terazi_okuma.dart                  TartimOkuma
  terazi_protokolleri.dart           TeraziCozucu: genel / CAS (ENQ-ACK-DC1) / Toledo 8217 (W)
  tartim_degerlendirici.dart         sabitlik, sınırlar, sıfıra dönüş kilidi
  etiket_barkod_bicimi.dart          etiketli barkod biçimi (önek, kod hanesi, ağırlık/fiyat)
lib/cekirdek/utils/terazi_yardimci.dart   ürün kodu adayları, birim → miktar, miktarYuvarla
lib/servisler/terazi/
  terazi_ayarlari.dart               ayarlar (SharedPreferences, CİHAZA ÖZEL — DB/Supabase yok)
  terazi_servisi.dart                tekil servis: bağlan, yeniden bağlan, durum, ham günlük
  baglanti/windows_seri_port.dart    COM — kernel32 FFI (yeni eklenti YOK)
  baglanti/usb_seri_baglanti.dart    Android OTG — mevcut usb_serial paketi
  baglanti/tcp_baglanti.dart         ağ terazisi
  baglanti/deneme_terazisi.dart      cihazsız simülatör (ayar ekranı + testler)
lib/widgetlar/terazi/                canli_tartim_seridi.dart, terazi_al_dugmesi.dart
lib/ekranlar/ayarlar/terazi_ayar_ekrani.dart   rota /ayarlar/terazi (yetki: ayarlar)
```
Açılış: `ana.dart` → `TeraziServisi().baslat()` (güvenli adım; bağlanamazsa açılış beklemez).
Testler: `test/terazi/` + `test/depolar/terazi_urun_test.dart`.

## 4. Yeni marka eklemek

Ham veri günlüğünden çerçeve biçimi alınır → `TeraziProtokolu`'na değer + `TeraziCozucu`'ya çözüm
(gerekirse `sorguKomutu`) + `test/terazi/terazi_cekirdek_test.dart`'a gerçek çerçeveyle test.

## 5. Kapsam dışı (ayrı iş)

- Teraziye ürün/fiyat yükleme (PLU aktarımı): marka SDK'sı gerekir.
- Gerçek cihazla doğrulama: CAS / Toledo çerçeve biçimleri yaygın belgelerden; ilk gerçek terazide
  ham veriyle teyit edilmeli.
