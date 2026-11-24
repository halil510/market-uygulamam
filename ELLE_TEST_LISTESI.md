# Elle Test Listesi (Windows kasa PC + telefon)

Her madde: **Yap → Beklenen**. Sorun çıkarsa ekran görüntüsü + tam hata metni gönder.
Veriler deneme verisi olduğu sürece yıkıcı testler serbest.

## A. Hızlı Satış
1. Bir ürün okut, arama kutusuna `*5` yaz, Enter → ürünün miktarı mevcut miktar + 5 olur; kutu temizlenir, odak kutuda kalır.
2. Aynı ürün için art arda `*3`, `*2` → her seferinde eklenir (2 → 5 → 7 …).
3. Sepet boşken `*3` Enter → "Sepet boş" uyarısı.
4. `*0`, `*abc`, `*-2`, `*100000` → "Geçersiz miktar" uyarısı, sepet değişmez.
5. Kg'lı ürün okut, `*0,5` Enter → 0,5 kg eklenir.
6. İki farklı ürün okut, `*2` → yalnız EN ÜSTTEKİ (son okutulan) ürün değişir.
7. Ürünün fiyatına elle indirim uygula, sonra `*2` → indirimli fiyat korunur.
8. Normal barkod okutma, ürün adı arama, F1 (Nakit bitir) ve F12 hâlâ çalışıyor.

## B. Excel İçe/Dışa Aktarma
9. Ürün Excel'ini dışa aktar, aynı dosyayı içe aktar → "güncellenen" sayısı doğru, hata yok.
10. Excel'de bir fiyatı `1,234.50` ve bir başkasını `1.234,50` olarak yaz → ikisi de 1234,50 okunur.
11. KDV sütununa `%18`, `18,0` ve yüzde biçimli hücre (0,18) gir → hepsi 18 olur.
12. "Eski Fiyat Tarih" sütununa `31.12.2025` yaz → tarih okunur.
13. Cari, İade, Promosyon, Günsonu, Stok Sayım Excel'lerini bir kez dışa + içe aktar (bölünmüş dosyalar: hepsi eskisi gibi çalışmalı).

## C. Raporlar
14. Ürün Raporu → Satış sekmesi: bilinen bir günün toplamını Satış Raporu / Gün Sonu ile karşılaştır (ciro aynı, iade farkı hariç).
15. Eski (aylar öncesi) bir satış içeren aralıkta Kâr değeri makul mü (maliyet 0 görünmemeli).
16. Alım sekmesi: kısmi teslim alınan siparişte tutar = teslim edilen miktar × birim fiyat.
17. Arama kutusuna `biskrem`, `cikolata`, büyük harfli `BİSKREM` yaz (Ürün Raporu + Stok Raporu) → aynı ürün bulunur.
18. Şube seçiliyken Ürün Raporu yalnız o şubenin satışını gösterir.

## D. Yazdırma (bölünmüş dosya — mutlaka bir kez dene)
19. Satış fişi yazdır (nakit).
20. Cari tahsilat makbuzu yazdır.
21. Fatura yazdır.
22. Test fişi yazdır.
23. Raf etiketi yazdır (ZPL ve/veya ESC/POS) + kasa çekmecesi aç.

## E. İade (bölünmüş dosya)
24. Fiş kalemi iade et (nakit) → stok artar, kasa düşer.
25. Cari ödeme yöntemiyle iade → cari bakiye azalır.
26. Oturumdaki bir iadeyi sil, bir iadeyi düzenle.
27. Geçmiş fiş iadesini sil → kasa/stok/cari geri döner.

## F. Senkron (bölünmüş sabit tablolar)
28. Ayarlar → Bulut: "Buluta Gönder" → hata yok.
29. İkinci cihazda "Buluttan Al" → ürün/cari/satış sayıları eşit.
30. Aynı kaydı iki cihazda düzenleme → Sync Çakışmaları ekranında sahte çakışma çıkmıyor.

## G. Windows Masaüstü Görünümü
31. 24" ekranda pencere tam ekran açılır; arayüz ölçeği (büyütme) okunaklı, taşma yok.
32. Banka, Borç ve Ürün Kayıt ekranları: F-tuşları, Tab sırası, iki sütunlu ürün formu.
33. Hızlı Satış ödeme pencerelerini yalnızca klavyeyle kullan (Tab/Enter/Esc).

## I. Masalar (Windows masaüstü + telefon)
36. Geniş pencerede **Masalar** → bir masaya tıkla → sayfa değişmez, sağda detay paneli açılır; panelde ürün/adisyon/ödeme butonları taşmadan görünür.
37. Panelde **F2** (ürün ekle), **F3** (adisyon), **F4** (hesap istendi), **F9** (ödeme al), **F5** (liste yenile) çalışıyor.
38. Ürün ekleme ekranında (masaüstü) ürün tıkla → ekran KAPANMAZ, sağdaki adisyon güncellenir; aynı ürün tekrar → miktar artar; −/+ ile miktar değişir; Esc veya "Bitti" ile dön.
39. Arama kutusuna yazıp Esc → önce aramayı temizler; boşken Esc → geri döner (tek sayfa, iki değil).
40. Bir masaya ürün ekle, hepsini sil → masa boş görünür; tekrar ürün ekle → masa **Dolu** olur (önceden boş görünüyordu).
41. Masa **düzenle** (uzun bas): adı/kategoriyi değiştir. Aynı adlı başka masa varsa uyarı verir. Başka cihazda masa açıkken düzenleyince masa boşa dönmez.
42. **Ödeme**: ödeme penceresi açıkken başka cihazdan masaya ürün ekle → ödeme "Sipariş değişti, hiçbir ödeme alınmadı" diye reddedilir; ekran yenilenir, tutarı kontrol edip tekrar ödenir.
43. **Masa taşı**: "Hesap istendi" durumundaki dolu masaya taşımak birleştirme onayı ister.
44. **Rezervasyon**: aynı masaya 19:00 varken 20:00 veya 18:30 → "Bu saat için masa dolu" uyarısı; 21:00 → kabul edilir.
45. Telefon: masa kartına tıkla → tam sayfa detay (eski davranış).

## J. Kamera ile barkod (telefon — mobile_scanner 7.5.0, 2026-11-24)
46. Hızlı Satış → kamera: normal EAN-13 ürün okut → bip + sepete eklenir; elini çerçevede beklet → ikinci kez EKLENMEZ; çıkarıp tekrar göster → eklenir.
47. Yan yana iki ürün, biri çerçevenin ORTASINDA → ortadaki eklenir (kenardaki değil).
48. Koli (ITF-14, 14 hane) okut → koli barkodu kayıtlıysa bulunur; koliyi eğik / yarım göster → YANLIŞ ürün eklenmez (hiçbir şey olmaz ya da "bulunamadı").
49. Terazi etiketi (20–29 ile başlayan) okut → doğru ürün + doğru kg.
50. Kamera açıkken telefonu ana ekrana al, 10 sn bekle, geri dön → kamera kendiliğinden çalışır (donmuş görüntü yok). Aynısını Barkod Tara penceresinde dene.
51. Kamera izni hiç verilmemiş telefonda kamerayı aç → izin sorulur; "İzin verme" de → hata ekranı + "Ayarları Aç"; izin diyaloğu tekrar tekrar AÇILMAZ.
52. Ödeme / indirim penceresi açıkken uygulamayı arka plana al ve geri dön → pencere kapanana kadar kamera başlamaz; kapanınca başlar.
53. Barkod Tara penceresi: yeşil çerçevenin DIŞINDAKİ barkod okunmaz, içindeki okunur. Kamera düğmesine hızlıca çift dokun → TEK pencere açılır.
54. iPhone varsa: ABD ürünü (UPC-A, 12 hane kayıtlı) okut → Alım, Etiket, Stok sayım ekranlarında da bulunur.
55. Ayarlar → Senkron → QR ile bağlan: sunucu QR'ı okununca bağlanır; ürün barkodu gösterilirse hiçbir şey olmaz.
56. (2026-11-24) Kamera düğmesi arama kutusunun yanında, hepsi "Barkod Tara" penceresini açar: Mal Alımı, Etiket Yazdır, Sipariş Al, Toptan Satış (bayi seçince), Toptan Satış Ürünleri, Fiyat Grubu, Depo Transferi, QR Menü Ürünleri. Okutunca: QR menü → ürün menüye eklenir (zaten varsa "zaten listede"); Alım/Etiket/Toptan satış → ürün eklenir; Sipariş Al → kalem penceresi; Depo Transferi → miktar penceresi; Toptan ürün listesi / Fiyat grubu → arama kutusuna yazılır. Aynı ürünü Etiket'te iki kez okut → adet 2.
57. (2026-11-24) Hızlı Satış: kamera düğmesi arama kutusunun yanında, Hızlı Tuşlar (yıldırım) üst çubukta. Kamerayı ✕ ile kapat → yeniden açınca sorunsuz çalışır.

## K. Ortada onay, ilerleme penceresi, cari alt çubuk (2026-11-24)
58. Ürün düzenle → Kaydet: ekranın ORTASINDA yeşil ✓ "Ürün güncellendi" çıkar, ~1 sn'de kendiliğinden kaybolur, ekran kapanır. Aynısı: ürün ekle, cari ekle/güncelle, tahsilat/ödeme, mal alımı, toptan satış, fatura, irsaliye, gider, sipariş, banka/hesap/kart, kullanıcı, firma bilgileri.
59. Onay görünürken altındaki düğmeye bas → basılır (onay ekranı kilitlemez).
60. Hızlı Satış'ta okutma / silme / iptal / yazıcı bağlantısı → eskisi gibi ALTTA kısa bildirim (ortası kapanmaz). Hatalar her zaman altta, kırmızı.
61. Ürün listesi → Excel'den içe al (büyük dosya, 1000+ satır): pencerede çubuk + "1.240 / 3.000 · %41" + "Satırlar kontrol ediliyor" sonra "Kaydediliyor — <ürün adı>"; geri tuşu pencereyi kapatmaz; bitince sonuç penceresi. Ayarlar → Excel'den ürün al ve Cari listesi → Excel'den içe al da aynı.
62. Bozuk / yanlış Excel seç → ilerleme penceresi kapanır, kırmızı hata; altındaki ekran (Ürün listesi / Ayarlar) KAPANMAZ.
63. Cari listesi → bir cariye dokun: altta yan yana "Hareket Ekle" ve "Tahsilat / Ödeme" düğmeleri; listenin son satırını örtmez. Hareket ekleyip dönünce bakiye/hareketler yenilenir.

## H. Güvenlik (senin tarafında)
34. Supabase service anahtarını yenile (sohbete yapıştırılmıştı).
35. İşletme hesabı SQL adımlarının sonucunu kontrol et (giriş çalışıyor mu).
