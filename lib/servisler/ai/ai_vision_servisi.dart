// lib/servisler/ai/ai_vision_servisi.dart
// SADECE GEMINI KULLANAN VERSİYON – Diğer parse yöntemleri devre dışı

import 'dart:async';
import 'dart:io';
import 'ai_model_secici.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:printing/printing.dart';
import '../../cekirdek/utils/para_utils.dart';
import '../../modeller/ocr_urun_model.dart';
import '../../servisler/log_servisi.dart';

class AiVisionServisi {
  static final AiVisionServisi _i = AiVisionServisi._();
  factory AiVisionServisi() => _i;
  AiVisionServisi._();

  static const _guvenliDepo = FlutterSecureStorage();
  static const _kApiKey = 'gemini_api_key';

  final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  // ---- API Anahtarını yönet ----
  String? _cachedApiKey;

  // 🔴 DÜZELTME: API anahtarı düz metin SharedPreferences'ta
  // saklanıyordu — GİB ve mail kimlik bilgileri (aynı hassasiyet
  // düzeyinde) zaten cihazın güvenli deposunda (Keychain/Keystore)
  // saklanıyor, bu tutarsızdı. Artık güvenli depoya taşındı; eski
  // konumda kayıtlı bir anahtar varsa (geriye dönük uyumluluk için)
  // otomatik olarak göç ettirilip eski konumdan silinir.
  Future<String?> _getApiKey() async {
    if (_cachedApiKey != null && _cachedApiKey!.isNotEmpty) {
      return _cachedApiKey;
    }
    var key = await _guvenliDepo.read(key: _kApiKey);
    if (key == null || key.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final eskiKey = prefs.getString(_kApiKey);
      if (eskiKey != null && eskiKey.isNotEmpty) {
        key = eskiKey;
        await _guvenliDepo.write(key: _kApiKey, value: eskiKey);
        await prefs.remove(_kApiKey);
      }
    }
    if (key != null && key.isNotEmpty) {
      _cachedApiKey = key;
      return key;
    }
    return null;
  }

  /// Aynı Gemini API anahtarı diğer AI özellikleri (sohbet asistanı gibi)
  /// tarafından da kullanılabilsin diye genel erişime açık.
  Future<String?> apiKeyGetir() => _getApiKey();
  Future<bool> apiKeyVarMi() async => (await _getApiKey())?.isNotEmpty ?? false;

  Future<void> setApiKey(String key) async {
    await _guvenliDepo.write(key: _kApiKey, value: key);
    _cachedApiKey = key;
  }

  /// Son fatura okumasının başarısızlık NEDENİ (kullanıcıya gösterilir).
  /// 🔴 ÖNCEDEN her hata (geçersiz anahtar, kota, internet, model yok,
  /// okunamayan fotoğraf) yutuluyor, ekran hep "ürün bulunamadı" diyordu —
  /// kullanıcı neyin yanlış olduğunu bilemiyordu.
  String? sonHata;

  /// Son okunan belgenin alt toplamı (tüm iskontolar sonrası, KDV hariç).
  /// Satırların toplamıyla karşılaştırılır: tutmuyorsa bir satır yanlış
  /// okunmuştur (bulanık fotoğraf) — bkz. faturaToplamUyarisi.
  double? sonAraToplam;

  /// Son Gemini hatası, PDF'i resme çevirip yeniden göndermekle düzelmeyecek
  /// türden mi (zaman aşımı, yoğunluk, anahtar, kota, internet)?
  bool _tekrarAnlamsiz = false;

  /// Google tarafında geçici yoğunluk / bakım (503, 500, overloaded).
  static bool yogunlukHatasi(Object e) => AiModelSecici.yogunlukHatasi(e);

  /// Hata → kullanıcıya anlaşılır neden.
  static String hataNedeni(Object e) {
    final s = e.toString();
    final k = s.toLowerCase();
    if (e is TimeoutException) {
      return 'Gemini zamanında cevap vermedi (internet yavaş olabilir) — tekrar deneyin.';
    }
    if (e is SocketException ||
        k.contains('failed host lookup') ||
        k.contains('socketexception') ||
        k.contains('connection closed') ||
        k.contains('connection refused')) {
      return 'İnternet bağlantısı yok — bağlantıyı kontrol edip tekrar deneyin.';
    }
    if (k.contains('api key not valid') ||
        k.contains('api_key_invalid') ||
        k.contains('invalid api key') ||
        k.contains('api key expired')) {
      return 'Gemini API anahtarı geçersiz. ⋮ menü → "API Anahtarını Değiştir" ile yeni anahtar girin.';
    }
    if (AiModelSecici.kotaHatasi(e)) {
      return 'Gemini kullanım sınırı doldu (ücretsiz kota — tüm modellerde). '
          'Birkaç dakika sonra tekrar deneyin.';
    }
    if (k.contains('permission_denied') ||
        k.contains('403') ||
        k.contains('location is not supported')) {
      return "Gemini bu anahtara izin vermiyor (403). Anahtarı Google AI Studio'da kontrol edin.";
    }
    if (yogunlukHatasi(e)) {
      return 'Gemini sunucuları şu an çok yoğun (Google tarafı, geçici). '
          'Birkaç dakika sonra tekrar deneyin.';
    }
    if (AiModelSecici.modelYokHatasi(e)) return AiModelSecici.tumModellerBasarisizMesaji();
    final ilk = s.split('\n').first;
    return 'AI hatası: ${ilk.length > 140 ? '${ilk.substring(0, 140)}…' : ilk}';
  }

  /// Gemini çağrısı — model kapalı / yoğunsa sıradaki model (ortak yol:
  /// AiModelSecici.uret). ÖNCEDEN yalnız ilk model deneniyordu.
  Future<String> _geminiCagir(String apiKey, List<Content> icerik, Duration sure) =>
      AiModelSecici.uret(apiKey, icerik, sure: sure);

  /// Fatura satırı JSON şeması + okuma kuralları — metin (OCR) ve görsel/PDF
  /// istemlerinin ORTAK kaynağı (önceden iki ayrı kopyaydı).
  ///
  /// 2026-11-27: koli içi adet, toplam adet ve "fiyat KDV dahil mi" alanları
  /// eklendi; adet başına alış ürün formunda faturaFiyatiCoz ile hesaplanır
  /// (AI'ya hesap YAPTIRILMAZ — yalnız faturada yazanı okur, aritmetik Dart'ta).
  static const faturaSatirSemasi = '''
Ürünleri aşağıdaki JSON formatında çıkar:
{
  "ara_toplam": number,
  "urunler": [
    {
      "urun_adi": "string",
      "miktar": number,
      "birim_adi": "string",
      "birim_fiyat": number,
      "iskonto_orani": number,
      "iskonto_tutari": number,
      "toplam_tutar": number,
      "kdv_orani": number,
      "koli_ici_adet": number,
      "toplam_adet": number,
      "fiyat_kdv_dahil": boolean,
      "kod": "string"
    }
  ]
}

Kurallar:
- Tüm sayıları sayı olarak ver; TL, % veya binlik ayıracı koyma ("2.155,92" → 2155.92, "%7,00" → 7).
- birim_adi: faturadaki miktar birimi aynen (Adet, Koli, Kasa, Paket, Kg…). "1Koli" → miktar 1, birim_adi "Koli".
- birim_fiyat: faturada o satırın Birim Fiyat sütununda yazan değer (iskonto UYGULANMAMIŞ), birim_adi başına.
- iskonto_orani: satırdaki iskonto yüzdesi; yoksa 0. Bir ürünün altında ayrı iskonto satırları varsa ("** PROM İSK", "(3+)%4,35 Kolili…", "-201,83" gibi) onlar AYRI ÜRÜN DEĞİLDİR. Bir ürünün altında BİRDEN FAZLA iskonto satırı olabilir: HEPSİNİ o ürünün iskontosu say (ör. 4.639,80 − 201,83 − 1.443,23 = 2.994,74), iskonto_orani = toplam etkin oran.
- iskonto_tutari: o satırın TÜM iskonto TUTARLARININ toplamı, faturada yazdığı gibi (ör. altında "-201,83" ve "-1.443,23" varsa 1645.06; tek iskonto sütunu varsa o tutar). Yoksa 0.
- toplam_tutar: satırın TÜM İSKONTOLAR SONRASI, KDV HARİÇ net tutarı (Mal Hizmet Tutarı / Tutar sütunu; iskonto alt satırlardaysa brüt tutardan hepsini düş).
- kdv_orani: satırdaki KDV yüzdesi (1, 10, 20 …). Satırlarda KDV yoksa belgenin alt toplamındaki tek KDV oranını her satıra yaz; okunamıyorsa null.
- koli_ici_adet: birim Koli/Kasa/Kutu/Balya ise bir kolinin içindeki adet. "Koli İçi Adedi" sütunu, ürün adındaki "1X6" / "1x12" ya da "(12)", "12'li", "12 li", "x24", "24x", "12*1", "12 AD" ya da ayrı bir "Koli İçi" sütunundan oku. Birim Adet/Kg ise veya bulamıyorsan null. Gramaj/hacim (180G, 1L, 500 ML) koli içi adet DEĞİLDİR.
- toplam_adet: faturada ayrı bir toplam adet sütunu (Top.Ad., Toplam Adet) varsa o değer; yoksa null.
- fiyat_kdv_dahil: birim fiyat KDV DAHİL yazılmışsa true (perakende fiş gibi); e-Fatura / normal faturada false.
- urun_adi: faturada yazdığı gibi, koli içi işaretiyle birlikte ("SUCUK 180G (12)").
- kod: satırdaki ürün kodu veya barkod (varsa).
- ara_toplam: belgenin altındaki TÜM İSKONTOLAR DÜŞÜLMÜŞ, KDV HARİÇ toplam (Ara Toplam / Matrah; yoksa Vergiler Dahil Toplam − KDV). Okunamıyorsa null.

Sadece JSON çıktısı ver, başka bir şey yazma. Emin olmadığın alanları null bırak.
''';

  /// Gemini JSON cevabından ürün listesi: {"urunler":[…]} ya da düz liste.
  /// Çözülemeyen cevapta null; "ürün yok" cevabında boş liste.
  /// Gemini cevabındaki belge ara toplamı ({"ara_toplam": …}); yoksa null.
  @visibleForTesting
  static double? araToplamCoz(String jsonStr) {
    try {
      final d = jsonDecode(_jsonTemizle(jsonStr));
      final v = d is Map ? d['ara_toplam'] : null;
      final t = v is num ? v.toDouble() : ParaUtils.sayiCoz(v?.toString());
      return (t != null && t > 0) ? t : null;
    } on FormatException {
      return null; // ürün listesi çözümü hatayı zaten bildirir
    }
  }

  static String _jsonTemizle(String jsonStr) => jsonStr
      .replaceAll(RegExp(r'```json\n?'), '')
      .replaceAll(RegExp(r'\n?```'), '')
      .trim();

  @visibleForTesting
  static List<Map<String, dynamic>>? urunListesiCoz(String jsonStr) {
    final temiz = _jsonTemizle(jsonStr);
    if (temiz.isEmpty) return null;
    final d = jsonDecode(temiz);
    final liste = d is List ? d : (d is Map ? d['urunler'] : null);
    if (liste is! List) return d is Map ? <Map<String, dynamic>>[] : null;
    return liste
        .whereType<Map>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  // ---- ANA METOT (SADECE GEMINI) ----
  Future<List<OcrUrunModel>> faturaFotografindanUrunCikar(dynamic kaynak) async {
    try {
      // 🔴🔴🔴 KRİTİK "EKSİKLİK" DÜZELTMESİ (kullanıcı isteği — "asistanları
      // derinlemesine test et"): Bu dosyanın adı "Vision Servisi" ama
      // GERÇEK Gemini vision (görüntü) yeteneği HİÇ KULLANILMIYORDU —
      // sadece cihaz-üstü OCR (Google ML Kit) ile metin çıkarılıp o metin
      // Gemini'ye gönderiliyordu. OCR boş/anlamsız sonuç verdiğinde
      // (bulanık, eğik, soluk termal yazıcı çıktısı gibi ÇOK yaygın
      // fatura fotoğrafı sorunlarında), Gemini'ye HİÇ ŞANS VERİLMEDEN
      // doğrudan boş liste dönülüyordu — oysa Gemini'nin gerçek görsel
      // anlama yeteneği, OCR'ın tamamen başarısız olduğu bulanık/eğik
      // fotoğraflarda bile genellikle metni okuyabilir.
      //
      // Yeni akış: önce (hızlı, ucuz) cihaz-üstü OCR + metin tabanlı
      // yapılandırma denenir; SONUÇ BOŞ/YETERSİZSE, aynı fotoğraf
      // doğrudan (OCR atlanarak) Gemini'nin görsel girişine gönderilir.
      // Kullanıcı iki kat daha güvenilir bir sonuç alır, hız/maliyet
      // avantajı olan yol çoğu net fotoğrafta zaten yeterli olacaktır.
      sonHata = null;
      sonAraToplam = null;
      _tekrarAnlamsiz = false;
      final apiKey = await _getApiKey();
      if (apiKey == null || apiKey.isEmpty) {
        sonHata = 'Gemini API anahtarı girilmemiş (⋮ menü → "API Anahtarını Değiştir").';
        return [];
      }

      // 0. PDF ise DOĞRUDAN Gemini'ye gönder (Gemini PDF okur: tüm sayfalar,
      // gerçek metin katmanı). ÖNCEDEN yalnız ilk sayfa 200 DPI resme
      // çevrilip gönderiliyordu — çok sayfalı faturanın 2. sayfası hiç
      // okunmuyordu. Olmazsa eski yola (ilk sayfayı resme çevirme) düşülür.
      final pdf = await _pdfBaytlari(kaynak);
      if (pdf != null) {
        final pdfSonuc = await _llmIleIcerikten(pdf, 'application/pdf', apiKey);
        if (pdfSonuc != null && pdfSonuc.isNotEmpty) {
          sonHata = null;
          return pdfSonuc.map((json) => OcrUrunModel.fromJson(json)..guven = 0.9).toList();
        }
        // Zaman aşımı / Google yoğun / anahtar hatası: resme çevirip AYNI
        // yavaş isteği tekrarlamak yalnız beklemeyi ikiye katlar — dur,
        // nedeni göster. (Resim yolu yalnız model PDF'i okuyamadıysa denenir.)
        if (pdfSonuc == null && _tekrarAnlamsiz) return [];
      }

      // 1. Önce (hızlı/ucuz) cihaz-üstü OCR + metin yapılandırma dene
      // 🔴 DÜZELTME (2026-11-26): ML Kit yalnız Android/iOS'ta var. Windows'ta
      // bu çağrı istisna atıyor, en dıştaki catch TÜM işlemi boş listeyle
      // bitiriyordu — Windows'ta "Faturadan Ürün Ekle" hiçbir zaman Gemini
      // görsel analizine ulaşmıyordu. Artık OCR hatası yalnız 1. adımı atlar.
      RecognizedText? ocrResult;
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          ocrResult = await _ocrKoordinatliCikar(kaynak);
        } catch (e, st) {
          LogServisi().hata('Cihaz OCR başarısız — görsel analize geçiliyor', hata: e, yigin: st);
        }
      }
      if (ocrResult != null && ocrResult.text.trim().length >= 8) {
        final hamMetin = ocrResult.text;
        if (kDebugMode) {
          debugPrint('===== OCR HAM METİN =====');
          debugPrint(hamMetin);
          debugPrint('==========================');
        }
        final llmSonuc = await _llmIleYapilandir(hamMetin, apiKey);
        if (llmSonuc != null && llmSonuc.isNotEmpty) {
          return llmSonuc.map((json) => OcrUrunModel.fromJson(json)
            ..guven = 0.95).toList();
        }
      } else if (kDebugMode) {
        debugPrint('OCR metin boş/çok kısa — doğrudan Gemini görsel analizine geçiliyor');
      }

      // 2. OCR başarısız/yetersiz OLDUYSA ya da metinden hiç ürün
      // çıkmadıysa: aynı fotoğrafı DOĞRUDAN Gemini'nin görsel girişine
      // gönder (gerçek vision — OCR'ı tamamen atlar).
      final gorselYolu = await _gorselYoluAl(kaynak);
      if (gorselYolu == null) {
        sonHata ??= 'Dosya okunamadı (resim / PDF açılamadı).';
        return [];
      }
      final gorselSonuc = await _llmIleGorseldenCikar(gorselYolu, apiKey);
      if (gorselSonuc != null && gorselSonuc.isNotEmpty) {
        sonHata = null;
        return gorselSonuc.map((json) => OcrUrunModel.fromJson(json)
          ..guven = 0.85).toList();
      }

      // Hata yoksa Gemini çalıştı ama satır bulamadı → fotoğraf sorunu.
      sonHata ??= 'Fotoğrafta ürün satırı okunamadı. Faturayı düz bir yere koyup, '
          'ışıklı ortamda, tablo kadrajı dolduracak kadar yakından çekin.';
      return [];
    } catch (e, st) {
      LogServisi().hata('Fatura okuma hatası: \n$st', hata: e, yigin: st);
      sonHata = hataNedeni(e);
      return [];
    }
  }

  // ---- OCR'den koordinatlı sonuç al ----
  Future<RecognizedText?> _ocrKoordinatliCikar(dynamic kaynak) async {
    final path = await _gorselYoluAl(kaynak);
    if (path == null) return null;
    final inputImage = InputImage.fromFilePath(path);
    return await _recognizer.processImage(inputImage);
  }

  // ---- GEMINI FALLBACK (Ana yöntem) ----
  Future<List<Map<String, dynamic>>?> _llmIleYapilandir(String hamMetin, String apiKey) async {
    try {

      final prompt = '''
Aşağıda bir faturadan OCR ile okunmuş ham metin var. Bu metni analiz et ve içindeki tüm ürünleri bir JSON listesi olarak çıkar.

Ham metin:
---
$hamMetin
---

$faturaSatirSemasi
''';

      // Zaman aşımı yoktu (ağ takılınca bekleme sonsuzdu); model bulunamazsa
      // sıradaki model denenir (bkz. _geminiCagir).
      final jsonStr = await _geminiCagir(
          apiKey, [Content.text(prompt)], const Duration(seconds: 30));
      if (kDebugMode) debugPrint('===== GEMİNİ YANITI =====\n$jsonStr');
      final liste = urunListesiCoz(jsonStr);
      sonAraToplam = araToplamCoz(jsonStr);
      return liste;
    } catch (e, st) {
      LogServisi().hata('Gemini hatası', hata: e, yigin: st);
      sonHata = hataNedeni(e);
      return null;
    }
  }

  // ---- GEMINI GÖRSEL ANALİZİ (GERÇEK VISION — OCR'sız) ----
  // 🔴🔴🔴 Bu fonksiyon, cihaz-üstü OCR'ın tamamen atlanıp fotoğrafın
  // BİREBİR görüntü verisi olarak Gemini'ye gönderildiği tek yer. Bulanık,
  // eğik, soluk veya küçük punto yazılı faturalar için OCR'dan çok daha
  // güvenilir — Gemini'nin kendi görsel-metin anlama yeteneği, ışık/açı
  // sorunlarını OCR'dan çok daha iyi tolere eder.
  Future<List<Map<String, dynamic>>?> _llmIleGorseldenCikar(String gorselYolu, String apiKey) async {
    final dosya = File(gorselYolu);
    if (!await dosya.exists()) return null;
    final bytes = await dosya.readAsBytes();
    if (bytes.isEmpty) return null;
    final mimeType = gorselYolu.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    return _llmIleIcerikten(bytes, mimeType, apiKey);
  }

  /// PDF kaynağın baytları (PDF değilse null).
  Future<Uint8List?> _pdfBaytlari(dynamic kaynak) async {
    String? path;
    Uint8List? bytes;
    if (kaynak is XFile) {
      path = kaynak.path;
    } else if (kaynak is File) {
      path = kaynak.path;
    } else if (kaynak is PlatformFile) {
      path = kaynak.path;
      if (path == null) bytes = await kaynak.readAsBytes();
    } else if (kaynak is Uint8List) {
      bytes = kaynak;
    }
    if (pdfUzantiliMi(path)) return bytes ?? await File(path!).readAsBytes();
    if (pdfIcerikliMi(bytes)) return bytes;
    return null;
  }

  /// Görsel ya da PDF baytlarını Gemini'ye gönderip ürün satırlarını çıkarır.
  Future<List<Map<String, dynamic>>?> _llmIleIcerikten(
      Uint8List bytes, String mimeType, String apiKey) async {
    try {


      final prompt = '''
Bu bir marketin/dükkanın tedarikçiden aldığı faturanın veya fiş/irsaliyenin
fotoğrafı ya da PDF'idir (birden çok sayfa olabilir — hepsini oku). Dikkatle incele (bulanık, eğik veya soluk olsa
bile elinden geleni yap) ve içindeki TÜM ürün satırlarını bir JSON listesi
olarak çıkar.

$faturaSatirSemasi
Fotoğrafta hiçbir ürün satırı okunamıyorsa {"urunler": []} döndür.
''';

      final content = Content.multi([
        TextPart(prompt),
        DataPart(mimeType, bytes),
      ]);
      // Görsel / çok sayfalı PDF: Google yavaşken 45 sn de yetmedi
      // (2026-11-27 masaüstü canlı test) → 90 sn; aşılırsa sıradaki model
      // bir kez denenir (AiModelSecici.uret).
      final jsonStr = await _geminiCagir(apiKey, [content], const Duration(seconds: 90));
      if (kDebugMode) debugPrint('===== GEMİNİ GÖRSEL YANITI =====\n$jsonStr');
      final liste = urunListesiCoz(jsonStr);
      sonAraToplam = araToplamCoz(jsonStr);
      return liste;
    } catch (e, st) {
      LogServisi().hata('Gemini görsel analizi hatası', hata: e, yigin: st);
      sonHata = hataNedeni(e);
      // Yalnız "model bu içeriği okuyamadı / bozuk cevap" tekrar denemeye
      // değer; zaman aşımı, yoğunluk, anahtar, kota, internet değmez.
      _tekrarAnlamsiz = !(AiModelSecici.modelYokHatasi(e) || e is FormatException);
      return null;
    }
  }

  // ---- YARDIMCI METOTLAR ----
  // 🔴🔴🔴 KÖK NEDEN DÜZELTMESİ (kullanıcı bulgusu — "fatura
  // fotoğrafından textlere düzgün işlemiyor"): Ürün Ekle ekranındaki
  // "Faturadan Ürün Ekle" dosya seçici PDF'e (ve xlsx/xls'e) İZİN
  // VERİYORDU — tedarikçi faturaları gerçek hayatta çok sık PDF
  // olarak gelir. Ama bu fonksiyon PDF/Excel byte'larını DOĞRUDAN
  // "resim" sanıp hem cihaz-üstü OCR'a (ML Kit — sadece gerçek
  // raster görsel formatlarını tanır) hem Gemini'nin görsel girişine
  // "image/jpeg" etiketiyle gönderiyordu. Sonuç: PDF faturalar SESSİZCE
  // hiçbir zaman çalışmıyordu (OCR aşamasında hata fırlatıp doğrudan
  // boş listeye düşülüyordu, görsel yedek yoluna hiç ULAŞILAMIYORDU).
  // Artık: kaynak bir PDF ise, ürünün İLK SAYFASI gerçek bir rastere
  // (PNG) çevrilip AYNI, kanıtlanmış OCR+görsel işlem hattına
  // veriliyor — printing paketi zaten projede (PDF yazdırma için)
  // kullanılıyor, ek bağımlılık gerekmedi.
  /// Dosya yoluna bakarak PDF olup olmadığını belirler — DB/platform
  /// bağımlılığı olmadan izole test edilebilsin diye ayrı bir fonksiyon
  /// (bkz. sync_cakisma_tespit.dart'taki aynı desen).
  static bool pdfUzantiliMi(String? path) =>
      path?.toLowerCase().endsWith('.pdf') ?? false;

  /// Dosya UZANTISI yanlış/eksik olsa bile (ör. bazı dosya seçicilerin
  /// uzantısız geçici kopyaları), gerçek PDF magic-byte imzasına ("%PDF")
  /// bakarak içeriğin PDF olup olmadığını belirler.
  static bool pdfIcerikliMi(Uint8List? bytes) =>
      bytes != null &&
      bytes.length >= 4 &&
      bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46; // "%PDF"

  Future<String?> _gorselYoluAl(dynamic kaynak) async {
    String? path;
    Uint8List? bytes;
    if (kaynak is XFile) {
      path = kaynak.path;
    } else if (kaynak is File) {
      path = kaynak.path;
    } else if (kaynak is PlatformFile) {
      path = kaynak.path;
      // file_picker 13: içerik her zaman readAsBytes() ile (web'de path yok).
      if (path == null) bytes = await kaynak.readAsBytes();
    } else if (kaynak is Uint8List) {
      bytes = kaynak;
    }

    final uzantiPdfMi = pdfUzantiliMi(path);
    bytes ??= (uzantiPdfMi && path != null) ? await File(path).readAsBytes() : null;
    if (uzantiPdfMi || pdfIcerikliMi(bytes)) {
      final pdfBytes = bytes ?? (path != null ? await File(path).readAsBytes() : null);
      if (pdfBytes == null) return null;
      return _pdfIlkSayfayiResmeCevir(pdfBytes);
    }

    if (path != null) return path;
    if (bytes != null) {
      final tmpDir = Directory.systemTemp;
      final tmpFile = File('${tmpDir.path}/ocr_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tmpFile.writeAsBytes(bytes);
      return tmpFile.path;
    }
    return null;
  }

  /// PDF'in ilk sayfasını, mevcut OCR/Gemini görsel hattının işleyebildiği
  /// bir PNG dosyasına çevirir. 200 DPI, hem OCR okunabilirliği hem
  /// makul dosya boyutu için dengeli bir değer.
  Future<String?> _pdfIlkSayfayiResmeCevir(Uint8List pdfBytes) async {
    try {
      await for (final sayfa in Printing.raster(pdfBytes, pages: [0], dpi: 200)) {
        final png = await sayfa.toPng();
        final tmpDir = Directory.systemTemp;
        final tmpFile = File(
            '${tmpDir.path}/ocr_pdf_${DateTime.now().millisecondsSinceEpoch}.png');
        await tmpFile.writeAsBytes(png);
        return tmpFile.path;
      }
      return null;
    } catch (e, st) {
      LogServisi().hata('PDF -> görsel dönüşümü başarısız', hata: e, yigin: st);
      return null;
    }
  }

  void dispose() => _recognizer.close();
}
