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
61. Ürün listesi → Excel'den içe al (büyük dosya, 1000+ satır): pencerede çubuk + "1.240 / 3.000 · %41" + "Satırlar kontrol ediliyor" sonra "Kaydediliyor" + altında ürün adı; uzun ürün adında pencere büyüyüp küçülmez (ad "…" ile kesilir); geri tuşu pencereyi kapatmaz; bitince sonuç penceresi. Ayarlar → Excel'den ürün al ve Cari listesi → Excel'den içe al da aynı.
62. Bozuk / yanlış Excel seç → ilerleme penceresi kapanır, kırmızı hata; altındaki ekran (Ürün listesi / Ayarlar) KAPANMAZ.
63. Cari listesi → bir cariye dokun: altta yan yana "Hareket Ekle" ve "Tahsilat / Ödeme" düğmeleri; listenin son satırını örtmez. Hareket ekleyip dönünce bakiye/hareketler yenilenir.
64. (2026-11-24) Excel'den ürün al — FİYAT YALNIZ ARTAR: A ürünü listede satış 10 TL. Excel'de 12 → 12 olur; 8 → 10 kalır; 10 → değişmez. Aynısı Alış ve Alış KDV dahil için. Sonuç penceresinde "Fiyatı Korunan: N" ve açıklama çıkar. Fiyat dışı alanlar (ad, stok, KDV, kategori) eskisi gibi güncellenir. Yeni ürün Excel fiyatıyla eklenir.
65. (2026-11-24) Ürün listesi (telefon): uzun adlı ürün (ör. "BORNOVA TOZ ŞEKER … 3 KG") adı 2 satıra kadar TAM görünür; aynı başlayan iki ürün ayırt edilir. Fiyat + kâr sağda, Alış kesilmeden görünür; grup etiketi solda, ⓘ / barkod / yazıcı düğmeleri sağ altta. Taşma (sarı-siyah şerit) yok.

## L. Terazi etiketi (2026-11-26)
66. Peynir ürününün barkod alanına SIFIRSIZ "123", birim KG yaz. Terazide 00123 koduyla tart, etiketi kasada okut → Peynir doğru kg ile sepete girer (önceden "Ürün Bulunamadı" çıkıyordu). Aynısını Mal Alımı ve İade → Ürün Ara'da dene.
67. Aynı peyniri iki kez tart (ör. 0,350 + 0,425) ve ikisini de okut → tek satır, miktar tam 0,775 (0,7749999 gibi küsurat yok), tutar doğru.
68. Terazide sistemde OLMAYAN bir kodla (ör. 00999) etiket bas, kasada okut → "Terazi Ürünü Kayıtlı Değil — kod 00999, ağırlık …" penceresi. "Ürün Ekle" de → ürün formunda barkod alanında 00999 yazar (13 haneli barkod DEĞİL). Birimi KG seçip kaydet → ürün tartılan ağırlıkla sepete girer.
69. Birimi ADET olan bir ürünün barkoduna terazi kodu yaz, terazi etiketini okut → "Birim Uyuşmuyor" penceresi, tutar gösterilir. "Vazgeç" → sepete bir şey girmez. "0,450 Olarak Ekle" → girer.
70. İade → Hızlı İade sekmesinde terazi etiketi ya da birimi KG olan ürün okut → EKLENMEZ, kırmızı uyarı: "tartılı ürün — Ürün Ara sekmesini kullanın". Ürün Ara sekmesinde aynı etiket → miktar kutusu 0,450 dolu gelir.
71. Birimi GRAM olan ürüne terazi etiketi okut → miktar 450 (gram) girer, kg değil.
72. Mal Alımı'nda aynı ürünü iki kez okut → miktar kutusunda 2 YAZAR (önceden kutu 1 kalıyor, kaydedilen 2 oluyordu).

## M. Terazi altyapısı — cihazsız deneme (2026-11-26)
73. Menü → Terazi Ayarları açılır (Yazıcı Ayarları'nın altında). Etiket dene kutusuna bir terazi etiketi okut → "Çöz": ürün kodu, ağırlık ve eşleşen ürün adı görünür; ürün yoksa "barkod alanına 00123 yazın" der. Önekleri "27, 28" yapıp 21 ile başlayan etiketi dene → "terazi öneki değil".
74. Değer türünü "Fiyat (kuruş)" yap, Kaydet. Fiyatlı etiket (ör. 45,00 TL, ürün 100 TL/kg) okut → sepete 0,450 kg girer. Sonra "Ağırlık"a geri al, Kaydet (yoksa ağırlıklı etiketler yanlış çözülür!).
75. Bağlantı: Deneme terazisi → Kaydet ve Bağlan → Canlı Durum "Bağlı — veri geliyor", ham veri akıyor. "1,250 Koy" → kısa süre sarı "Ürün oynuyor", sonra yeşil "SABİT 1,250 kg".
76. Kasada birimi KG ürün okut → pencerenin üstünde canlı şerit; miktar kutusu 1,250 dolar; Enter → sepete 1,250. Aynı ürünü tekrar okut → şerit "Önce teraziyi boşaltın", kutu BOŞ kalır (çift satış yok). Ayarlardan "Boşalt", sonra yeniden "Koy" → yeni tartım gelir.
77. Kg penceresinde elle 2 yaz → terazi değişse de kutu 2 kalır. Bağlantıyı "Kapalı" yap → şerit hiç çıkmaz, pencere eskisi gibi.
78. Protokolü CAS / Toledo, şekli Sürekli / Sorgu yapıp tekrar dene → hepsinde ağırlık gelir. Deneme terazisindeyken Ağ seçip yanlış IP yaz → "bağlanamadı", kasa elle girişle çalışmaya devam eder.
79. İade → Ürün Ara: KG ürün seç → miktar kutusunda ⚖ düğmesi; basınca sabit ağırlık yazar. Mal Alımı KG kalemde de aynı.
80. (Terazi alınınca) Gerçek terazi: COM / USB / Ağ seç, kılavuzdaki hız ve parite; ham veride çerçeveler görünmeli. Ağırlık gelmiyorsa ham veriyi gönder.

## N. Ürün kaydet — doldurma (2026-11-26)
81. Yeni Ürün → Ana Grup'a harf harf yeni grup yaz → imleç kutuda kalır (önceden Satış Fiyatı'na atlıyordu). "Süt" yazıp Enter → "Süt Ürünleri"ne DÖNÜŞMEZ.
82. Yeni Ürün → ad yaz (ör. "Ülker Fındıklı Gofret"), kutudan çık → grup / marka benzer ürünlerden dolar, "Benzer ürünlerden: …" yazar; KDV/birim DEĞİŞMEZ, yalnız "Kontrol edin: benzerlerinde KDV %1" der. Kayıtlı bir ürünün adını aynen yaz → "Bu adla kayıtlı ürün var" uyarısı.
83. Kategori → "Grup Öner" → grup (ve yeni üründe birim/KDV) önerilir, ne yazıldığı bildirilir.
84. Barkod okut (Barkod kutusundaki tarayıcı): kayıtlı bir ürünün barkodu → "Bu barkod kayıtlı — Ürünü Aç" sorar; Aç → o ürünün düzenleme ekranı. Yeni barkod → yalnız barkod/kod yazılır (anahtar yoksa "Yeni barkod — bilgileri girin").
85. (Gemini anahtarı varken) ⋮ → Faturadan Ürün Ekle → listede alış fiyatı ve KDV görünür, satıra dokununca o ürün yüklenir: fiyat ALIŞ (KDV hariç) kutusuna gider, Satış Fiyatı boş kalır ("Satış fiyatını girin"), birim tanımlı birimlerden, KDV kutusu faturadaki oran. Faturadaki stok kodu barkod kutusuna YAZILMAZ. Windows'ta da çalışmalı.
86. Anahtar yokken Faturadan / Kamera → "Gemini API anahtarı gerekli" der.
87. (2026-11-27) Faturadan Ürün Ekle → koli satırlı fatura (ör. "SUCUK 180G (12)", 1 Koli, 2.155,92 ₺, %7 isk., KDV %1) → listede "→ 12 adet: 1 adet ₺167,08 (KDV dahil ₺168,75)" yazar. Satıra dokun → Alış (KDV hariç) 167,08, Alış (KDV Dahil) 168,75, Alış KDV %1, "1 Koli Kaç Adet?" 12, ad "(12)" olmadan; bildirimde "Hesap: ₺2.155,92 − %7 isk. = ₺2.005,01 ÷ 12 adet = ₺167,08". Birim ADET kalır (Koli yazılmaz).
88. Koli içi adedi hiçbir yerde yazmayan koli satırı → alış YAZILMAZ, "koli içi adet okunamadı, 1 adetin alış fiyatını elle girin" uyarısı. Fiş (KDV dahil fiyatlı) okutunca KDV hariç alış geri hesaplanır.

89. (2026-11-27) Faturadan Ürün Ekle → hatalar/fatura kokakola.jpeg (zincir iskontolu, Kasa, KDV yalnız altta %10) → 6 satır; ör. CC PET 1L: 5 Kasa → 1 adet ₺49,91, KDV dahil ₺54,90, koli içi 12; FANTA 2L: ₺64,40 / ₺70,84, koli içi 6. Listede iskonto "%35,46" gibi virgüllü görünür.
90. Satırlardan biri yanlış okunursa seçim penceresinin üstünde turuncu "Okunan satırların toplamı …, faturanın ara toplamı … — bir satır yanlış okunmuş olabilir" uyarısı çıkar, doldurma bildiriminde de tekrar eder.
91. Okuma sürerken "Fatura okunuyor (AI)… 1-2 dk sürebilir" göstergesi sonuç gelene kadar kaybolmaz; bu sırada ⋮ → Faturadan Ürün Ekle'ye tekrar basmak ikinci okuma başlatmaz. Google yavaş / kota dolu ise sıradaki model kendiliğinden denenir.

92. Okumada bir satır yanlış gelirse (bulanık fotoğraf) uygulama faturayı kendiliğinden bir kez daha okur; düzelirse bildirimde "Fatura toplamı ilk okumada tutmadı — ikinci kez okundu" yazar. Hâlâ şüpheli satır varsa listede o satırın altında "⚠ … uyuşmuyor / miktar … okundu" görünür.
93. Ürün ADI bulanık fotoğrafta yanlış okunabilir (ör. "CC PET 1L" → "COCA COLA 2,5 LT"): fiyatlar doğru olsa da kaydetmeden önce adı faturayla karşılaştır.

## N. Ekran taraması düzeltmeleri (2026-11-28)
94. Hızlı Satış → ödeme → Nakit: toplam 100 ₺ iken Alınan Tutar'a 50 yaz → pencere KAPANMAZ, "Alınan tutar eksik (50,00 ₺)…" yazısı çıkar (Enter'a basınca da aynı). 0 yaz → aynı. Boş bırakıp Tamam → tam tutar. 150 yaz → para üstü 50, satış kaydolur. "Para Üstü Hesapla" ile banknot seçince yazı kaybolur.
95. 1500 ₺'lik satışta Alınan Tutar'a "1.500" yaz → tek noktalı yazım 1,5 sayılır, eksik uyarısı çıkar (artık sessizce eksik kasa yazılmaz). "1500" veya "1500,00" kabul edilir.
96. İade → müşteri iadesi: İskonto % alanına 100 ya da 150 yaz, Kaydet → "İskonto % 0 ile 100 arasında olmalı" uyarısı, kayıt yapılmaz. 10 yazınca normal kaydolur.
97. Vardiya Kapat: Sayım kutusunu tamamen sil → "Kapat" düğmesi pasif olur (önceden 0 sayılıp kasanın tamamı "eksik" yazılıyordu). Bir sayı yazınca açılır. Aynı vardiyayı başka kasadan zaten kapatmışsan "Bu vardiya zaten kapatılmış" hatası çıkar, eski sayım ezilmez.
98. Mal Alımı: bir kalemin Miktar kutusunu boşalt → Kaydet → "…: geçerli bir miktar girin" uyarısı (önceden eski miktarla kaydediyordu). Fiyat kutusunu boşaltınca da aynı. Sipariş Oluştur ekranında da aynı.
99. Ürün Ekle/Düzenle: Satış Fiyatı'na 0 ya da yalnız "," yaz, Kaydet → "Satış fiyatı 0'dan büyük olmalı" uyarısı. DİKKAT: fiyatsız (0 ₺) kayıtlı eski bir ürünü düzenlerken de fiyat girmen gerekir.
100. Stok Sayımı → Uygula'ya (ve Depo Transferi → Onayla'ya) hızlıca iki kez bas → işlem yalnız bir kez çalışır. Kredi Kartı Ekle → Kaydet çift basışta tek kart açar.

## O. Cari / satış / fatura taraması (2026-11-28, 2. tur)
101. Hızlı Satış'ta sepeti askıya al, sonra o fişteki bir ürünü Ürünler'den sil, askıdan fişi yükle → sepet kalan ürünlerle dolar, "Bulunamayan ürünler sepete EKLENMEDİ: …" uyarısı çıkar. Fiş ancak yükleme bitince askıdan düşer.
102. İade → bir iade satırını düzenle: İskonto 150 yaz → "iskonto 0-100 arasında olmalı" uyarısı, kayıt değişmez. Miktar 0 yaz → aynı.
103. Toptan → Fiyat Grupları → grup ekle/düzenle: Varsayılan İskonto 100 ya da 150 → "0 ile 100 arasında olmalı" uyarısı.
104. Cari Ekle: Ünvan'a yalnız boşluk yaz → "Zorunlu alan". Kredi Limiti'ne -500 yaz → "negatif olamaz". Vade'ye -5 → hata.
105. Kullanıcı Ekle: şifreye 4 boşluk yaz → "En az 4 karakter". Kullanıcıyı düzenlerken şifre kutusu boşsa şifre DEĞİŞMEZ; 1-3 karakter yazarsan uyarı çıkar.
106. Fatura Ekle: kalem eklemeden Kaydet → "Faturaya en az bir kalem ekleyin". Bir kalemde miktar 0 ya da iskonto 100/150 → uyarı. Kaydet'e hızlı iki kez bas → tek fatura.
107. Rezervasyon Al → Kaydet'e hızlı iki kez bas → tek rezervasyon. Satış Detayı → İptal Et'e hızlı iki kez bas → tek iptal. Askıdaki fişi sil → "silindi" yalnız gerçekten silinince çıkar.
108. Bir tahsilatı Cari Hareketler'den sil. Yapay zekâ asistanına "bu ay tahsilat ne kadar?" ve "son cari hareketler" diye sor → silinen tahsilat toplama/listeye GİRMEZ. "Kasada ne kadar var?" cevabı, Kasa ekranındaki güncel bakiye ile AYNI olmalı (AI Panel özetindeki kasa rakamı da).
109. Excel ile ürün içe aktar (fiyat güncelleme dosyası): KDV sütunu olsun ama bir ürünün KDV hücresini BOŞ bırak → o ürünün KDV'si değişmez (önceden %18 oluyordu). KDV hücresine 180, İndirim Oranı'na 150 yazılan satırlar "KDV oranı 0-100 / İndirim oranı 0-100 arasında olmalı" diye hatalı listesine düşer, diğer satırlar aktarılır. Excel'den promosyon aktarırken iskonto oranı 100+ ya da minimum miktar 0 olan satır hatalı sayılır ve ürünün eski promosyonu SİLİNMEZ.
110. (ÖNCE Supabase SQL Editor'de `supabase_tam_sema.sql` içindeki faturalar `alici_*` 5 ALTER satırını çalıştır, SONRA uygulamayı güncelle.) Bir satışı faturalandır → faturayı aç, alıcı ünvanı/adresini not et. Cariler'den o carinin ünvanını ya da adresini değiştir. Faturayı yeniden aç / PDF yazdır / GİB XML önizle → hâlâ KESİLDİĞİ ANDAKİ ünvan ve adres görünür. Güncelleme öncesi kesilmiş eski faturalar canlı cari bilgisiyle görünmeye devam eder. Bulut senkronu çalışıyorsa faturalar "gönderilemedi" hatası vermemeli.

## H. Güvenlik (senin tarafında)
34. Supabase service anahtarını yenile (sohbete yapıştırılmıştı).
35. İşletme hesabı SQL adımlarının sonucunu kontrol et (giriş çalışıyor mu).
