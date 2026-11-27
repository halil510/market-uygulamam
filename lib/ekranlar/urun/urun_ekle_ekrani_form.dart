// ignore_for_file: invalid_use_of_protected_member
//
// NEDEN: bu dosya extension ile _UrunEkleEkraniState'e metod ekliyor —
// setState() gerçekten kendi State sınıfının üzerinde çağrılıyor, ama
// analizci extension içinden çağrıyı "korumalı üyeye dışarıdan erişim"
// sayıyor (bkz. iade_ekrani_hizli.dart'taki aynı, doğrulanmış not).
// lib/ekranlar/urun/urun_ekle_ekrani_form.dart
//
// urun_ekle_ekrani.dart'ın parçası (part/part of) — dosya çok büyümüştü
// (2075 satır), _UrunEkleEkraniState'in özel (lifecycle olmayan) metodları
// sorumluluk alanına göre 3 dosyaya bölündü. Davranış BİREBİR AYNI —
// extension mekanizması Dart'ta bir sınıfa DIŞARIDAN instance metodu
// eklemenin standart yolu (aynı iade_ekrani.dart'taki desen); private
// alanlara erişim aynı kütüphane (part/part of) içinde sorunsuz çalışır.
// Bu dosya: form doldurma, fiyat/KDV/indirim hesaplama, Gemini API
// anahtarı, dropdown yükleme, resim seçme/kamera OCR, barkod tarama,
// fatura fotoğrafından ürün çıkarma.
part of 'urun_ekle_ekrani.dart';

extension _UrunEkleFormExt on _UrunEkleEkraniState {
  void _listenerlariEkle() {
    _c['alisFiyat']?.addListener(_alisFiyatHesapla);
    _c['alisKdvOran']?.addListener(_alisKdvOranHesapla);
    _c['alisFiyatKdvDahil']?.addListener(_alisKdvliFiyatHesapla);
    _c['satisFiyati']?.addListener(_karHesapla);
    _c['satisFiyati']?.addListener(_satisFiyatiDegistiIndirimSifirla);
    _c['indirimOrani']?.addListener(_indirimHesapla);
    _c['indirimliFiyat']?.addListener(_indirimTersHesapla);
  }

  void _initControllers() {
    final keys = [
      'kod', 'barkod', 'barkodlar', 'urunAdi', 'altUrunAdi',
      'alisFiyat', 'alisFiyatKdvDahil', 'alisKdvOran', 'satisFiyati',
      'indirimOrani', 'indirimliFiyat', 'karOrani',
      'stok', 'minimumStok', 'maksimumStok',
      'marka', 'uretici', 'model', 'rafNo', 'pluNo',
      'alan1', 'alan2', 'alan3', 'alan4',
      'renk', 'beden', 'en', 'boy', 'yukseklik', 'agirlik',
      'muhasebeKodu',
      // Kullanıcı isteği: "toptan satış — Ülker gibi firmaların
      // kullandığı profesyonel sistem."
      'toptanFiyat', 'koliIciMiktar',
    ];
    for (final key in keys) {
      _c[key] = TextEditingController();
    }
    _c['stok']?.text = '0';
    _c['alisKdvOran']?.text = '18';
  }

  Future<void> _geminiApiAnahtarDialogu() async {
    final TextEditingController controller = TextEditingController();
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.key, color: TsRenk.uyari),
            SizedBox(width: 8),
            Text('Gemini API Anahtarı'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ücretsiz anahtar almak için Google AI Studio\'ya gidin:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () => launchUrl(
                Uri.parse('https://aistudio.google.com/apikey'),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text(
                'https://aistudio.google.com/apikey',
                style: TextStyle(color: TsRenk.bilgi, decoration: TextDecoration.underline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'API Anahtarını Yapıştır',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              obscureText: true,
            ),
            const SizedBox(height: 8),
            Text(
              'Anahtar gizli kalacak ve cihazda saklanacaktır.',
              style: TextStyle(fontSize: 10, color: context.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              BildirimServisi.uyari(context, 'Gemini anahtarı olmadan OCR daha az başarılı olabilir.');
            },
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () async {
              final key = controller.text.trim();
              if (key.isEmpty) {
                BildirimServisi.uyari(context, 'Lütfen geçerli bir anahtar girin.');
                return;
              }
              await AiVisionServisi().setApiKey(key);
              if (!mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              BildirimServisi.basari(context, 'API anahtarı başarıyla kaydedildi!');
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  Future<void> _yukleDropdownlar() async {
    if (_dropdownlarYuklendi || _ilkYuklemeYapildi) return;
    _ilkYuklemeYapildi = true;
    try {
      final birimler = await BirimEkrani.birimListesiGetir();
      if (!mounted) return;
      final urunler  = await _depo.tumunuGetir();
      if (!mounted) return;
      final anaGruplar = urunler.map((u) => u.anaGrup).where((g) => g != null && g.isNotEmpty).cast<String>().toSet().toList()..sort();
      final alan1lar = urunler.map((u) => u.alan1).where((a) => a != null && a.isNotEmpty).cast<String>().toSet().toList()..sort();
      final altGruplar = urunler.map((u) => u.altGrup).where((g) => g != null && g.isNotEmpty).cast<String>().toSet().toList()..sort();
      if (mounted) {
        setState(() {
          _birimler   = birimler;
          _anaGruplar = anaGruplar;
          _alan1lar   = alan1lar;
          _altGruplar = altGruplar;
          _tumUrunler = urunler;
          if (!birimler.contains(_birim) && birimler.isNotEmpty) _birim = birimler.first;
          _dropdownlarYuklendi = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _dropdownlarYuklendi = true);
    }
  }

  void _doldur(UrunModel u) {
    _dolduruluyor = true;
    _c['kod']?.text           = u.kod ?? '';
    _c['barkod']?.text        = u.barkod ?? '';
    _c['barkodlar']?.text     = u.barkodlar ?? '';
    _c['urunAdi']?.text       = u.urunAdi;
    _c['altUrunAdi']?.text    = u.alternatifUrunAdi ?? '';
    _c['alisFiyat']?.text     = u.alisFiyat > 0 ? u.alisFiyat.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '') : '';
    _c['alisFiyatKdvDahil']?.text = u.alisFiyatKdvDahil > 0 ? u.alisFiyatKdvDahil.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '') : '';
    _c['alisKdvOran']?.text   = u.alisKdvOran.toStringAsFixed(0);
    _c['satisFiyati']?.text   = u.satisFiyati.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    _c['indirimOrani']?.text  = u.indirimOrani > 0 ? u.indirimOrani.toStringAsFixed(2) : '';
    _c['indirimliFiyat']?.text = u.indirimliFiyat > 0 ? u.indirimliFiyat.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '') : '';
    _c['karOrani']?.text      = u.karOrani > 0 ? u.karOrani.toStringAsFixed(2) : '';
    // 🔴 DERİN DENETİM (2026-11-09, #48): birime göre (KG değilse 0 hane)
    // yuvarlanıyordu — adet ürününde 2,5 stok '3' görünüp kaydedilince
    // (yalnız ad değişse bile) sahte 'Manuel Düzeltme' hareketi doğuyordu.
    // Değerin kendi ondalığı korunur (en çok 3 hane, sondaki sıfırlar atılır).
    _c['stok']?.text          = u.stok == u.stok.roundToDouble()
        ? u.stok.toStringAsFixed(0)
        : u.stok.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    _c['minimumStok']?.text   = u.minimumStok > 0 ? u.minimumStok.toStringAsFixed(0) : '';
    _c['maksimumStok']?.text  = u.maksimumStok > 0 ? u.maksimumStok.toStringAsFixed(0) : '';
    _c['marka']?.text         = u.marka ?? '';
    _c['uretici']?.text       = u.uretici ?? '';
    _c['model']?.text         = u.model ?? '';
    _c['rafNo']?.text         = u.rafNumarasi ?? '';
    _c['alan1']?.text         = u.alan1 ?? '';
    _c['alan2']?.text         = u.alan2 ?? '';
    _c['renk']?.text          = u.renk ?? '';
    _c['beden']?.text         = u.beden ?? '';
    _c['en']?.text            = u.en > 0 ? u.en.toString() : '';
    _c['boy']?.text           = u.boy > 0 ? u.boy.toString() : '';
    _c['agirlik']?.text       = u.agirlik > 0 ? u.agirlik.toString() : '';
    _c['muhasebeKodu']?.text  = u.muhasebeKodu ?? '';
    _birim      = u.birimAdi.isNotEmpty ? u.birimAdi : 'ADET';
    _paraBirimi = u.paraBirimi;
    _kdvOran    = u.kdvOran;
    _alisKdvOran = u.alisKdvOran.toStringAsFixed(0);
    _anaGrup    = u.anaGrup?.isNotEmpty == true ? u.anaGrup : null;
    _altGrup    = u.altGrup?.isNotEmpty == true ? u.altGrup : null;
    _c['toptanFiyat']?.text = u.toptanFiyat > 0 ? u.toptanFiyat.toStringAsFixed(2) : '';
    _c['koliIciMiktar']?.text = u.koliIciMiktar > 0 ? u.koliIciMiktar.toStringAsFixed(0) : '';
    _koliBirimAdi = u.koliBirimAdi;
    _satisBirimiTipi = u.satisBirimiTipi;
    _lotTakibi  = u.lotTakibi;
    _seriTakibi = u.seriNoTakibi;
    _otomatikInd = u.otomatikIndirim;
    _aktif      = u.aktif;
    _kgModu     = u.birimAdi == 'KG' || u.birimAdi == 'GR' || u.birimAdi == 'LİTRE';
    if (u.resimYolu != null && u.resimYolu!.isNotEmpty && File(u.resimYolu!).existsSync()) {
      _mevcutResimYolu = u.resimYolu;
      _secilenResim = File(u.resimYolu!);
    }
    // Düzenlenen ürünün birimi/KDV'si bilinçli seçimdir — öneri üstüne yazmaz.
    _birimElle = true;
    _kdvElle = true;
    _dolduruluyor = false;
  }

  // ---- KDV HESAPLAMALARI ----
  void _alisFiyatHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final alisHam = ParaUtils.sayiCoz(_c['alisFiyat']?.text) ?? 0;
    final alisKdvOranDeger = ParaUtils.sayiCoz(_c['alisKdvOran']?.text ?? '') ?? 0;
    if (alisHam > 0) {
      final alisKdvli = alisHam * (1 + alisKdvOranDeger / 100);
      _c['alisFiyatKdvDahil']?.text = alisKdvli.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    } else {
      _c['alisFiyatKdvDahil']?.text = '0';
    }
    _karHesapla();
    _hesaplamaCalisiyor = false;
  }

  void _alisKdvOranHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final alisHam = ParaUtils.sayiCoz(_c['alisFiyat']?.text) ?? 0;
    final alisKdvOranDeger = ParaUtils.sayiCoz(_c['alisKdvOran']?.text ?? '') ?? 0;
    final alisKdvli = ParaUtils.sayiCoz(_c['alisFiyatKdvDahil']?.text) ?? 0;
    if (alisHam > 0) {
      final yeniKdvli = alisHam * (1 + alisKdvOranDeger / 100);
      _c['alisFiyatKdvDahil']?.text = yeniKdvli.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    } else if (alisKdvli > 0) {
      final yeniAlis = alisKdvli / (1 + alisKdvOranDeger / 100);
      _c['alisFiyat']?.text = yeniAlis.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    }
    _karHesapla();
    _hesaplamaCalisiyor = false;
  }

  void _alisKdvliFiyatHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final alisKdvli = ParaUtils.sayiCoz(_c['alisFiyatKdvDahil']?.text) ?? 0;
    final alisKdvOranDeger = ParaUtils.sayiCoz(_c['alisKdvOran']?.text ?? '') ?? 0;
    if (alisKdvli > 0 && alisKdvOranDeger > 0) {
      final alisHam = alisKdvli / (1 + alisKdvOranDeger / 100);
      _c['alisFiyat']?.text = alisHam.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    } else if (alisKdvli > 0) {
      _c['alisFiyat']?.text = alisKdvli.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    } else {
      _c['alisFiyat']?.text = '0';
    }
    _karHesapla();
    _hesaplamaCalisiyor = false;
  }

  void _karHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final alisKdvli = ParaUtils.sayiCoz(_c['alisFiyatKdvDahil']?.text) ?? 0;
    final satis = ParaUtils.sayiCoz(_c['satisFiyati']?.text) ?? 0;
    if (satis > 0 && alisKdvli > 0) {
      final kar = ParaUtils.karOrani(alisKdvli, satis);
      _c['karOrani']?.text = kar.toStringAsFixed(2);
    } else if (satis > 0 && alisKdvli == 0) {
      _c['karOrani']?.text = '100';
    } else {
      _c['karOrani']?.text = '0';
    }
    _hesaplamaCalisiyor = false;
  }

  // 🔴 DÜZELTME (kullanıcı bulgusu — "satış fiyat değiştiğinde indirimli
  // fiyat eski kalıyor, hızlı satışta o eski indirimi yansıtıyor"): satış
  // fiyatı bu üründe daha önce girilmiş bir indirimli fiyat/oranla
  // BİRLİKTE kaydedilmişti. Satış fiyatı düzenlenirken indirim alanları
  // hiç sıfırlanmıyordu — indirimliFiyat (mutlak, kayıtlı) satır DB'ye
  // AYNEN kaydediliyor ve sepet_provider._fiyatHesapla() bunu satış
  // fiyatından bağımsız, koşulsuz uyguluyordu (satış fiyatı 100→150
  // olsa bile ürün hâlâ eski 85'ten satılabiliyordu).
  //
  // Artık satış fiyatı değiştiğinde indirim alanları BOŞALTILIYOR —
  // kullanıcı yeni fiyat için indirim istiyorsa BİLİNÇLİ OLARAK yeniden
  // girmeli. Bu, profesyonel ERP'lerin çoğunun izlediği güvenli
  // yaklaşımdır (fiyat değişince eski indirim sessizce miras kalmaz).
  void _satisFiyatiDegistiIndirimSifirla() {
    if (_hesaplamaCalisiyor || _dolduruluyor) return;
    final oranDolu = (_c['indirimOrani']?.text.trim().isNotEmpty ?? false);
    final fiyatDolu = (_c['indirimliFiyat']?.text.trim().isNotEmpty ?? false);
    if (!oranDolu && !fiyatDolu) return;
    _hesaplamaCalisiyor = true;
    _c['indirimOrani']?.text = '';
    _c['indirimliFiyat']?.text = '';
    _hesaplamaCalisiyor = false;
  }

  void _indirimHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final satis = ParaUtils.sayiCoz(_c['satisFiyati']?.text) ?? 0;
    final oran  = ParaUtils.sayiCoz(_c['indirimOrani']?.text ?? '') ?? 0;
    // %100 ve üzeri oran indirimli fiyatı sıfır/eksi yapıyordu (ör. %150
    // yazım hatası → "İndirimli Fiyat negatif olamaz"); böyle bir oran
    // hesaba katılmaz, kaydederken açık uyarı verilir.
    if (satis > 0 && oran > 0 && oran < 100) {
      final indirimli = satis * (1 - oran / 100);
      _c['indirimliFiyat']?.text = indirimli.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    } else if (satis > 0) {
      _c['indirimliFiyat']?.text = satis.toStringAsFixed(3).replaceFirst(RegExp(r'0$'), '');
    }
    _hesaplamaCalisiyor = false;
  }

  void _indirimTersHesapla() {
    if (_hesaplamaCalisiyor) return;
    _hesaplamaCalisiyor = true;
    final satis = ParaUtils.sayiCoz(_c['satisFiyati']?.text) ?? 0;
    final indirimli = ParaUtils.sayiCoz(_c['indirimliFiyat']?.text) ?? 0;
    if (satis > 0 && indirimli > 0 && indirimli < satis) {
      final oran = ((satis - indirimli) / satis) * 100;
      _c['indirimOrani']?.text = oran.toStringAsFixed(2);
    } else if (satis > 0 && indirimli == satis) {
      _c['indirimOrani']?.text = '0';
    }
    _hesaplamaCalisiyor = false;
  }

  // ---- RESİM YÖNETİMİ ----
  Future<Directory> _resimDizini() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/urun_resimleri');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _resimSec() async {
    final kaynak = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!Platform.isWindows)
          ListTile(
            leading: const Icon(Icons.camera_alt, color: AppRenkler.primary),
            title: const Text('Kameradan Çek'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library, color: AppRenkler.primary),
            title: const Text('Galeriden Seç'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          if (_secilenResim != null || _mevcutResimYolu != null)
            ListTile(
              leading: const Icon(Icons.delete, color: TsRenk.hata),
              title: const Text('Resmi Kaldır', style: TextStyle(color: TsRenk.hata)),
              onTap: () {
                setState(() { _secilenResim = null; _mevcutResimYolu = null; });
                Navigator.pop(context);
              },
            ),
        ]),
      ),
    );
    if (kaynak == null) return;
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: kaynak,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (xFile != null) {
      final dir = await _resimDizini();
      final dosyaAdi = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final hedef = File('${dir.path}/$dosyaAdi');
      await File(xFile.path).copy(hedef.path);
      if (!mounted) return;
      setState(() {
        _secilenResim = hedef;
        _mevcutResimYolu = hedef.path;
      });

      // Ürün adı henüz boşsa, seçilen ürün fotoğrafından bilgi çıkarmayı dene
      if ((_c['urunAdi']?.text ?? '').trim().isEmpty) {
        await _urunFotografindanDoldur(hedef);
      }
    }
  }

  // ==========================================================================
  // ÜRÜN DOLDURMA (AI'lı ve AI'sız) — 2026-11-26 derin denetim
  // ==========================================================================
  // ÖNCEDEN 4 ayrı yerde (ürün fotoğrafı / kamera / barkod / fatura) kopya
  // kod vardı ve şu hatalar oluyordu:
  //  • Faturadaki birim fiyat (tedarikçi ALIŞ fiyatı, KDV hariç) SATIŞ
  //    fiyatına yazılıyordu → ürün maliyetine satılabiliyordu.
  //  • Faturada kod yoksa okutulmuş barkod '' ile siliniyordu; kod varsa
  //    tedarikçinin stok kodu barkod diye yazılıyordu.
  //  • KDV "18.0" diye yazılıyor, ekrandaki KDV kutusu ise eski oranda
  //    kalıyordu (ürün KDV'si ile görünen farklı); KDV yoksa sessizce %18.
  //  • Birim tanımlı birimlerle eşlenmiyordu ("Adet" ↔ "ADET").
  //  • Marka "Alan 1"e yazılıyordu (Excel ve sesli komut "Marka"ya yazar).
  //  • AI yokken grup önerisi neredeyse her ürüne "Diğer" diyordu.
  // Artık hepsi tek yoldan, aşağıdaki kurallarla yazılır.

  String? _metin(Object? v) {
    final t = v?.toString().trim() ?? '';
    return (t.isEmpty || t.toLowerCase() == 'null') ? null : t;
  }

  bool _bosAlan(String k) => (_c[k]?.text.trim() ?? '').isEmpty;

  /// Mağazanın kayıtlı yazımını kullan ("süt ürünleri" → "Süt Ürünleri").
  String _listedekiYazim(String v, List<String> liste) {
    final n = aramaNormalize(v);
    for (final g in liste) {
      if (aramaNormalize(g) == n) return g;
    }
    return v;
  }

  /// Ürün KDV'si ile ekrandaki KDV kutusunu BİRLİKTE yazar (yalnız geçerli oran).
  bool _kdvUygula(num? oran) {
    final s = kdvMetni(oran);
    if (s == null) return false;
    _kdvOran = s;
    _alisKdvOran = s;
    _c['alisKdvOran']?.text = s; // dinleyici KDV dahil alışı yeniden hesaplar
    return true;
  }

  /// Birimi TANIMLI birimlerden birine eşleyip yazar; eşleşmezse yazmaz.
  String? _birimUygula(String? ham) {
    final b = birimEsle(
      ham,
      _birimler.isNotEmpty
          ? _birimler
          : const ['ADET', 'KG', 'GR', 'LİTRE', 'ML', 'PAKET', 'KOLİ', 'METRE'],
    );
    if (b == null) return null;
    _birim = b;
    _kgModu = b == 'KG' || b == 'GR' || b == 'LİTRE' || b == 'ML';
    return b;
  }

  static String _sayiMetni(double v) =>
      v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  /// AI / fatura bilgisini forma yazar. Kurallar (sıfır hata):
  ///  • Boş / 0 / null değer hiçbir alanı SİLMEZ.
  ///  • [sadeceBos]: kullanıcının doldurduğu alanların üstüne yazılmaz.
  ///  • Fiyat yalnız [alisAl] ise ve ALIŞ (KDV hariç) alanına yazılır —
  ///    satış fiyatına ASLA yazılmaz, onu kullanıcı belirler.
  ///  • Barkod yalnız geçerli EAN/UPC ise, barkod kutusu boşsa ve başka bir
  ///    ürüne kayıtlı değilse yazılır.
  ///  • KDV yalnız geçerli oranlardan, birim yalnız tanımlı birimlerden.
  Future<({List<String> yazilan, List<String> uyari})> _aiBilgiUygula(
    Map<String, dynamic> b, {
    required bool sadeceBos,
    bool alisAl = false,
  }) async {
    final yazilan = <String>[];
    final uyari = <String>[];

    // Barkod (veritabanı denetimi önce — await)
    final kodHam = _metin(b['barkod']) ?? _metin(b['kod']);
    String? yeniBarkod;
    if (kodHam != null && _bosAlan('barkod')) {
      final rakam = kodHam.replaceAll(RegExp(r'\s'), '');
      if (gtinGecerli(rakam)) {
        final sahibi = await _depo.barkodlaGetirPasifDahil(rakam);
        if (sahibi != null && sahibi.id != widget.duzenlenecekUrun?.id) {
          uyari.add('Barkod $rakam zaten "${sahibi.urunAdi}" ürününde kayıtlı — yazılmadı');
        } else {
          yeniBarkod = rakam;
        }
      } else {
        uyari.add('Faturadaki kod "$kodHam" barkod değil (stok kodu) — barkod kutusuna yazılmadı');
      }
    }
    if (!mounted) return (yazilan: yazilan, uyari: uyari);

    if (!sadeceBos) _aiDoldurulanAlanlar.clear();

    // Fatura satırı: adet başına NET alış (KDV hariç + dahil), koli içi adet
    // (toplam adet sütunu / AI / addaki "(12)") ve koli birimi ayrıştırılır
    // (bkz. faturaFiyatiCoz). KDV 0 "okunamadı" sayılır.
    final ff = alisAl ? faturaFiyatiSatirdan(b) : null;

    final ad = ff?.ad ?? _metin(b['urun_adi']);
    if (ad != null && (!sadeceBos || _bosAlan('urunAdi'))) {
      _urunAdiGuncelle(ad);
      yazilan.add('Ad');
    }

    final ana = _metin(b['ana_grup']);
    if (ana != null && aramaNormalize(ana) != 'diger' && (!sadeceBos || _anaGrup == null)) {
      _anaGrup = _listedekiYazim(ana, _anaGruplar);
      _aiDoldurulanAlanlar.add('ana_grup');
      yazilan.add('Grup: $_anaGrup');
    }
    final alt = _metin(b['alt_grup']);
    if (alt != null && (!sadeceBos || _altGrup == null)) {
      _altGrup = _listedekiYazim(alt, _altGruplar);
      yazilan.add('Alt grup: $_altGrup');
    }

    final marka = _metin(b['marka']) ?? _metin(b['alan1']);
    if (marka != null && _bosAlan('marka')) {
      _c['marka']?.text = marka;
      yazilan.add('Marka: $marka');
    }

    // KDV: 0 "okunamadı" sayılır (AI'ya "emin değilsen 0 bırak" deniyor).
    final kdv = b['kdv_orani'];
    if (kdv is num && kdv > 0 && (!sadeceBos || !_kdvElle)) {
      if (_kdvUygula(kdv)) {
        yazilan.add('KDV %$_kdvOran');
      } else {
        uyari.add('Okunan KDV %$kdv geçersiz — KDV\'yi seçin');
      }
    }

    final birimHam = _metin(b['birim_adi']);
    if (ff != null && ff.koliMi) {
      // Koli fatura birimidir, ürünün satış birimi değil: birime dokunulmaz,
      // koli içi adet toptan alanına yazılır.
      if (ff.koliIci != null) {
        _satisBirimiTipi = 'adet';
        _koliBirimAdi = aramaNormalize(birimHam ?? '').startsWith('kas') ? 'Kasa' : 'Koli';
        _c['koliIciMiktar']?.text = '${ff.koliIci}';
        yazilan.add('$_koliBirimAdi içi: ${ff.koliIci} adet');
      }
    } else if (birimHam != null && (!sadeceBos || !_birimElle)) {
      final bb = _birimUygula(birimHam);
      if (bb != null) {
        yazilan.add('Birim: $bb');
      } else {
        uyari.add('"$birimHam" birimi tanımlı değil — birimi seçin');
      }
    }

    if (ff != null) _faturaAlisiYaz(ff, yazilan, uyari, sadeceBos: sadeceBos);

    if (yeniBarkod != null) {
      _c['barkod']!.text = yeniBarkod;
      yazilan.add('Barkod');
    }
    if (_bosAlan('kod') && !_bosAlan('barkod')) {
      _c['kod']!.text = _c['barkod']!.text.trim();
    }
    return (yazilan: yazilan, uyari: uyari);
  }

  /// Faturadan hesaplanan ADET başına alışı forma yazar: KDV hariç ve KDV
  /// dahil alış birlikte, dinleyiciler KAPALIYKEN (birbirini yeniden
  /// hesaplayıp 167,08'i 167,079'a çevirmesin), sonra kâr hesaplanır.
  void _faturaAlisiYaz(
    FaturaFiyati ff,
    List<String> yazilan,
    List<String> uyari, {
    required bool sadeceBos,
  }) {
    if (ff.uyari != null) uyari.add(ff.uyari!);
    if (sadeceBos && !_bosAlan('alisFiyat')) return;
    final haric = ff.adetFiyati;
    final dahil = ff.adetFiyatiKdvDahil;
    if ((haric ?? 0) <= 0 && (dahil ?? 0) <= 0) return;

    // Formdaki alış KDV'si fatura KDV'sinden farklıysa (kullanıcı elle
    // seçmiş) KDV dahil alış FORMUN oranıyla hesaplanır, kullanıcı uyarılır.
    final formKdv = ParaUtils.sayiCoz(_c['alisKdvOran']?.text) ?? 0;
    final faturaKdv = ff.kdvOrani;
    final ayniKdv = faturaKdv != null && (formKdv - faturaKdv).abs() < 0.001;

    _hesaplamaCalisiyor = true;
    try {
      if (haric != null && haric > 0) {
        _c['alisFiyat']?.text = _sayiMetni(haric);
        final kdvli = ayniKdv && dahil != null
            ? dahil
            : ParaUtils.yuvarla(ParaUtils.kdvDahilFiyat(haric, formKdv));
        _c['alisFiyatKdvDahil']?.text = _sayiMetni(kdvli);
      } else {
        // Fiyat KDV dahil yazılmış ama KDV oranı okunamamış: KDV dahil alış
        // yazılır, KDV hariç formun oranıyla geri hesaplanır.
        final kdvli = dahil!;
        _c['alisFiyatKdvDahil']?.text = _sayiMetni(kdvli);
        _c['alisFiyat']?.text = _sayiMetni(
            ParaUtils.yuvarla(ParaUtils.kdvHaricFiyat(kdvli, formKdv)));
      }
    } finally {
      _hesaplamaCalisiyor = false;
    }
    _karHesapla();

    final adet = ff.koliIci != null ? ', 1 adet' : '';
    yazilan.add('Alış (KDV hariç$adet): '
        '${ParaUtils.formatla(ParaUtils.sayiCoz(_c['alisFiyat']?.text) ?? 0)}');
    yazilan.add('Alış (KDV dahil %${_sayiMetni(formKdv)}$adet): '
        '${ParaUtils.formatla(ParaUtils.sayiCoz(_c['alisFiyatKdvDahil']?.text) ?? 0)}');
    if (ff.hesap != null) {
      final kaynak = switch (ff.koliIciKaynak) {
        'toplam adet' => ' (koli içi: faturadaki toplam adetten)',
        'fatura' => ' (koli içi: faturadan okundu)',
        'ad' => ' (koli içi: ürün adından)',
        _ => '',
      };
      yazilan.add('Hesap: ${ff.hesap}$kaynak');
    }
    if (faturaKdv == null) {
      uyari.add('Faturadan KDV okunamadı — alış KDV dahil %${_sayiMetni(formKdv)} ile '
          "hesaplandı, KDV'yi kontrol edin");
    } else if (!ayniKdv) {
      uyari.add('Faturadaki KDV %${_sayiMetni(faturaKdv)}, formdaki %${_sayiMetni(formKdv)} — '
          'KDV dahil alış formdaki orana göre yazıldı, kontrol edin');
    }
  }

  /// Grup / marka / birim / KDV önerisi. Önce mağazanın KENDİ benzer
  /// ürünleri (AI'sız, internetsiz); grup ya da marka bulunamazsa ve [aiIle]
  /// ise AI'ya sorulur. [zorla]: kullanıcı açıkça istedi → mevcut grubun
  /// üstüne yazar. Birim ve KDV yalnız YENİ üründe ve kullanıcı elle
  /// seçmediyse önerilir.
  Future<List<String>> _oneriUygula(
    String ad, {
    bool aiIle = false,
    bool zorla = false,
    bool birimKdv = true,
  }) async {
    final yazilan = <String>[];
    if (ad.trim().isEmpty) return yazilan;
    final o = UrunOneriMotoru.oner(
      ad,
      _tumUrunler,
      haricId: widget.duzenlenecekUrun?.id,
    );
    var ai = const <String, String>{};
    if (aiIle && (o.anaGrup == null || (o.marka == null && _bosAlan('marka')))) {
      ai = await _ai.urunKategoriOner(ad);
      if (!mounted) return yazilan;
    }

    final ana = o.anaGrup ?? _metin(ai['ana_grup']);
    if (ana != null && aramaNormalize(ana) != 'diger' && (zorla || _anaGrup == null)) {
      _anaGrup = _listedekiYazim(ana, _anaGruplar);
      _aiDoldurulanAlanlar.add('ana_grup');
      yazilan.add('Grup: $_anaGrup');
      if (o.anaGrup != null && o.altGrup != null && (zorla || _altGrup == null)) {
        _altGrup = o.altGrup;
        yazilan.add('Alt grup: ${o.altGrup}');
      }
    }

    final marka = o.marka ?? _metin(ai['alan1']);
    if (marka != null && _bosAlan('marka')) {
      _c['marka']?.text = marka;
      yazilan.add('Marka: $marka');
    }

    if (birimKdv && widget.duzenlenecekUrun == null) {
      if (o.birim != null && !_birimElle && o.birim != _birim) {
        final bb = _birimUygula(o.birim);
        if (bb != null) yazilan.add('Birim: $bb');
      }
      if (o.kdv != null && !_kdvElle && o.kdv != _alisKdvOran) {
        if (_kdvUygula(num.parse(o.kdv!))) yazilan.add('KDV %${o.kdv}');
      }
    }
    return yazilan;
  }

  /// Ürün adı kutusundan çıkınca (YENİ üründe): mükerrer ad uyarısı +
  /// boş grup / marka alanlarına benzer ürünlerden öneri. AI'sız, anında.
  /// Birim ve KDV burada YAZILMAZ, yalnız hatırlatılır: odak "Kaydet"e
  /// basılırken de kayar — para/stok etkileyen alan kullanıcı görmeden
  /// değişip kaydedilmesin.
  Future<void> _adDegistiOtomatikOner() async {
    if (widget.duzenlenecekUrun != null || !_dropdownlarYuklendi) return;
    final ad = _c['urunAdi']?.text.trim() ?? '';
    if (ad.isEmpty || ad == _sonOneriAdi) return;
    _sonOneriAdi = ad;

    final ayni = UrunOneriMotoru.ayniAdli(ad, _tumUrunler);
    final yazilan = await _oneriUygula(ad, birimKdv: false);
    if (!mounted) return;
    final o = UrunOneriMotoru.oner(ad, _tumUrunler);
    final ipucu = <String>[
      if (o.kdv != null && !_kdvElle && o.kdv != _alisKdvOran) 'benzerlerinde KDV %${o.kdv}',
      if (o.birim != null && !_birimElle && o.birim != _birim) 'birim ${o.birim}',
    ];
    setState(() {});
    if (ayni != null) {
      BildirimServisi.uyari(
        context,
        'Bu adla kayıtlı ürün var: "${ayni.urunAdi}"'
        '${(ayni.barkod ?? '').isNotEmpty ? ' (barkod ${ayni.barkod})' : ''}. '
        'Aynı ürünü ikinci kez açmayın.',
      );
    } else if (yazilan.isNotEmpty || ipucu.isNotEmpty) {
      final parcalar = [
        if (yazilan.isNotEmpty) 'Benzer ürünlerden: ${yazilan.join(' • ')}',
        if (ipucu.isNotEmpty) 'Kontrol edin: ${ipucu.join(', ')}',
      ];
      BildirimServisi.bilgi(context, parcalar.join('. '));
    }
  }

  /// Doldurma sonucunu TEK bildirimle gösterir.
  void _doldurmaSonucu(String kaynak, List<String> yazilan, List<String> uyari) {
    if (!mounted) return;
    if (yazilan.isEmpty && uyari.isEmpty) {
      BildirimServisi.uyari(context, '$kaynak bilgi çıkarılamadı — bilgileri elle girin.');
      return;
    }
    final ozet = yazilan.isEmpty ? '' : '$kaynak dolduruldu: ${yazilan.join(' • ')}.';
    if (uyari.isNotEmpty) {
      BildirimServisi.uyari(context, '$ozet ${uyari.join(' • ')}'.trim());
    } else {
      BildirimServisi.basari(context, '$ozet Kontrol edin.');
    }
  }

  /// AI özellikleri anahtarsız çalışmaz — sessizce "bulunamadı" demek yerine
  /// nedenini söyle.
  Future<bool> _aiAnahtariVarMi() async {
    if (await AiVisionServisi().apiKeyVarMi()) return true;
    if (mounted) {
      BildirimServisi.uyari(
        context,
        'Bu özellik için Gemini API anahtarı gerekli: sağ üstteki ⋮ menü → '
        '"API Anahtarını Değiştir".',
      );
    }
    return false;
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _bekleSnack(String metin, int sn) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Expanded(child: Text(metin)),
        ]),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: sn),
      ));

  /// Ürün resmi seçilince (ad boşsa) — ambalajdan ad/marka/birim.
  /// Fiyat ALINMAZ: ambalaj/raf fotoğrafındaki fiyatın alış mı satış mı
  /// olduğu bilinemez.
  Future<void> _urunFotografindanDoldur(File resim) async {
    if (!mounted) return;
    // Anahtar yoksa sessiz geç: kullanıcı yalnız resim eklemek istemiş olabilir.
    if (!await AiVisionServisi().apiKeyVarMi() || !mounted) return;
    final scaffold = ScaffoldMessenger.of(context);
    _bekleSnack('Ürün fotoğrafı analiz ediliyor...', 30);
    final bilgi = await _ai.urunFotografindanBilgiCikar(resim);
    scaffold.removeCurrentSnackBar();
    if (!mounted || bilgi.isEmpty) return;

    final s = await _aiBilgiUygula(bilgi, sadeceBos: true);
    if (!mounted) return;
    final o = await _oneriUygula(_c['urunAdi']?.text.trim() ?? '');
    if (!mounted) return;
    setState(() {});
    _doldurmaSonucu('Fotoğraftan', [...s.yazilan, ...o], s.uyari);
  }

  /// Seçilen fatura satırını forma yazar (fatura KDV'si ve birimi gerçek
  /// bilgidir → yerel önerinin önüne geçer; grup/marka öneriden gelir).
  Future<void> _faturaSatiriniUygula(
    Map<String, dynamic> satir,
    String kaynak, {
    String? belgeUyarisi,
    String? belgeBilgisi,
  }) async {
    final s = await _aiBilgiUygula(satir, sadeceBos: false, alisAl: true);
    if (!mounted) return;
    final o = await _oneriUygula(_c['urunAdi']?.text.trim() ?? '', aiIle: true);
    if (!mounted) return;
    setState(() {});
    _doldurmaSonucu(
      kaynak,
      [...s.yazilan, ...o, ?belgeBilgisi],
      [
        ?belgeUyarisi,
        ...s.uyari,
        if (_bosAlan('satisFiyati')) 'Satış fiyatını girin',
      ],
    );
  }

  /// Fatura okuma sonucu: tek satırsa doğrudan, çoksa seçtirip forma yazar.
  /// Satır toplamı faturanın ara toplamıyla tutmuyorsa (yanlış okunmuş
  /// satır) hem seçim penceresinde hem doldurma bildiriminde uyarılır.
  Future<void> _faturaSonucunuIsle(List<Map<String, dynamic>> urunler, String kaynak) async {
    final belgeUyarisi = faturaToplamUyarisi(urunler, _ai.sonAraToplam);
    // Toplam ilk okumada tutmadı, ikinci okuma tuttu → kullanıcıya söylenir.
    final belgeBilgisi = _ai.sonOkumaTekrarlandi && belgeUyarisi == null
        ? 'Fatura toplamı ilk okumada tutmadı — ikinci kez okundu, toplam tutuyor'
        : null;
    final secilen = urunler.length == 1
        ? urunler.first
        : await _faturaUrunSecDialog(urunler, belgeUyarisi: belgeUyarisi);
    if (secilen == null || !mounted) return;
    await _faturaSatiriniUygula(
      secilen,
      kaynak,
      belgeUyarisi: belgeUyarisi,
      belgeBilgisi: belgeBilgisi,
    );
  }

  // ---- KAMERA İLE FATURA / ÜRÜN OKU (AI) ----
  Future<void> _kameraIleOku() async {
    // Kilit İLK await'ten önce (CLAUDE.md §5.6).
    if (_faturaOkunuyor) return;
    _faturaOkunuyor = true;
    try {
      await _kameraIleOkuKilitli();
    } finally {
      _faturaOkunuyor = false;
    }
  }

  Future<void> _kameraIleOkuKilitli() async {
    if (!await _aiAnahtariVarMi()) return;
    final picker = ImagePicker();
    final XFile? resim = await picker.pickImage(
      source: ImageSource.camera,
      // Fatura yazısı küçük: 1200 px / %80'de satırlar okunamıyordu.
      maxWidth: 2200,
      maxHeight: 2200,
      imageQuality: 90,
    );
    if (resim == null || !mounted) return;

    final scaffold = ScaffoldMessenger.of(context);
    // Gösterge işlem bitince kodla kapatılır; süre yalnız üst sınır (önceden
    // 40-60 sn'de kendiliğinden kapanıyor, okuma sürerken "bir şey olmadı"
    // sanılıyordu — 2026-11-27 canlı test).
    _bekleSnack('Fatura okunuyor (AI)… Google yoğunsa 1-2 dk sürebilir', 240);
    final urunler = await _ai.faturaUrunleriCikar(resim);
    scaffold.removeCurrentSnackBar();

    if (!mounted) return;
    if (urunler.isEmpty) {
      BildirimServisi.uyari(context,
          _ai.sonFaturaHatasi ?? 'Resimden ürün bilgisi çıkarılamadı. Barkod okutun veya elle girin.');
      return;
    }
    await _faturaSonucunuIsle(urunler, 'Resimden');
  }

  // ---- BARKOD TARA ----
  Future<void> _barkodTara() async {
    final ham = await _barkodSrv.barkodTara(context);
    final b = ham?.trim() ?? '';
    if (b.isEmpty || !mounted) return;

    // 1. Önce DB'de ara — pasif ürünler dahil (pasif ürünün barkodu "boşta"
    // sanılıp kaydederken UNIQUE hatasına düşülmesin).
    final mevcutUrun = await _depo.barkodlaGetirPasifDahil(b);
    if (!mounted) return;
    if (mevcutUrun != null) {
      if (mevcutUrun.id != null && mevcutUrun.id == widget.duzenlenecekUrun?.id) {
        BildirimServisi.bilgi(context, 'Bu barkod zaten bu ürüne kayıtlı.');
        return;
      }
      // 🔴 ÖNCEDEN form bu ürünle dolduruluyordu ama ekran YENİ ÜRÜN /
      // BAŞKA ÜRÜN modunda kalıyordu: kaydet → aynı barkodla ikinci ürün
      // (UNIQUE hatası) ya da düzenlenen ürünün üstüne başka ürünün
      // bilgileri yazılıyordu. Artık o ürün kendi düzenleme ekranında açılır.
      await _kayitliBarkodDiyalogu(mevcutUrun);
      return;
    }

    setState(() {
      _c['barkod']!.text = b;
      if (_bosAlan('kod')) _c['kod']!.text = b;
    });

    // 2. Ad zaten yazılmışsa AI'ya sorulmaz (kullanıcının yazdığı bozulmaz).
    if (!_bosAlan('urunAdi')) return;
    if (!await AiVisionServisi().apiKeyVarMi()) {
      if (mounted) BildirimServisi.bilgi(context, 'Yeni barkod — ürün bilgilerini girin.');
      return;
    }
    if (!mounted) return;
    final scaffold = ScaffoldMessenger.of(context);
    _bekleSnack('AI ile ürün bilgisi aranıyor...', 12);
    final bilgi = await _ai.urunBilgisiCikar(b);
    scaffold.removeCurrentSnackBar();
    if (!mounted) return;
    final ad = _metin(bilgi['urun_adi']);
    if (ad == null) {
      BildirimServisi.bilgi(context, 'Barkod tanınmadı — ürün bilgilerini girin.');
      return;
    }
    // AI'nin grup / birim TAHMİNİ yerine mağazanın kendi benzer ürünleri
    // bir şey söylüyorsa o kullanılır (grup adları mağazanınkiyle aynı olur).
    final yerel = UrunOneriMotoru.oner(ad, _tumUrunler);
    final girdi = Map<String, dynamic>.of(bilgi);
    if (yerel.anaGrup != null) girdi..remove('ana_grup')..remove('alt_grup');
    if (yerel.birim != null) girdi.remove('birim_adi');
    final s = await _aiBilgiUygula(girdi, sadeceBos: true);
    if (!mounted) return;
    final o = await _oneriUygula(ad);
    if (!mounted) return;
    setState(() {});
    _doldurmaSonucu('AI ile', [...s.yazilan, ...o], s.uyari);
  }

  Future<void> _kayitliBarkodDiyalogu(UrunModel u) async {
    final duzenleme = widget.duzenlenecekUrun != null;
    final ac = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.inventory_2_outlined),
        title: const Text('Bu barkod kayıtlı'),
        content: Text(
          '"${u.urunAdi}"${u.aktif ? '' : ' (pasif)'} ürününe kayıtlı.\n'
          'Aynı barkodla ikinci ürün açılamaz. O ürünü açıp düzenlemek ister misiniz?'
          '${duzenleme ? '\n\nBu ekrandaki kaydedilmemiş değişiklikler kapanır.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Ürünü Aç'),
          ),
        ],
      ),
    );
    if (ac == true && mounted) context.pushReplacement('/urun/ekle', extra: u);
  }

  // ---- FATURADAN ÜRÜN EKLE (AI DESTEKLİ) ----
  Future<void> _faturadanUrunEkle() async {
    // Kilit İLK await'ten önce (CLAUDE.md §5.6).
    if (_faturaOkunuyor) return;
    _faturaOkunuyor = true;
    try {
      await _faturadanUrunEkleKilitli();
    } finally {
      _faturaOkunuyor = false;
    }
  }

  Future<void> _faturadanUrunEkleKilitli() async {
    if (!await _aiAnahtariVarMi()) return;
    // Excel burada seçtirilmez: görsel hattı yalnız resim / PDF okur.
    final dosya = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (dosya == null || !mounted) return;
    final scaffold = ScaffoldMessenger.of(context);
    _bekleSnack('Fatura okunuyor (AI)… Google yoğunsa 1-2 dk sürebilir', 240);
    final urunler = await _ai.faturaUrunleriCikar(dosya);
    scaffold.removeCurrentSnackBar();

    if (!mounted) return;
    if (urunler.isEmpty) {
      BildirimServisi.uyari(context, _ai.sonFaturaHatasi ?? 'Ürün bulunamadı veya fatura okunamadı.');
      return;
    }
    await _faturaSonucunuIsle(urunler, 'Faturadan');
  }

}
