// ignore_for_file: invalid_use_of_protected_member
//
// NEDEN: bu dosya extension ile _HizliSatisEkraniState'e metod ekliyor —
// setState() gerçekten kendi State sınıfının üzerinde çağrılıyor, ama
// analizci extension içinden çağrıyı "korumalı üyeye dışarıdan erişim"
// sayıyor (bkz. iade_ekrani_hizli.dart'taki aynı, doğrulanmış not).
// lib/ekranlar/satis/hizli_satis_ekrani_barkod.dart
//
// hizli_satis_ekrani.dart'ın parçası (part/part of) — dosya çok
// büyümüştü (1855 satır, uygulamanın ana SATIŞ/KASA ekranı), davranış
// BİREBİR AYNI kalacak şekilde sorumluluk alanına göre 3 dosyaya
// bölündü. Bu dosya: barkod okuma/işleme, PLU, hızlı tuş, fiş geri
// çağırma, kg'lı ürün ekleme, arama, sepete akıllı ekleme, kamera.
part of 'hizli_satis_ekrani.dart';

extension _HizliSatisBarkodExt on _HizliSatisEkraniState {
  // ── İşlem Kontrol ───────────────────────────────────────────────────────────
  void _islemBasladi() {
    _islemAktif = true;
    if (_kameraAcik) _scanDurdur();
  }

  void _islemBitti() {
    _islemAktif = false;
    _dialogAcik = false;
    if (_kameraAcik && mounted) _scanBaslat();
    _kuyruktakiBarkodlariIsle();
  }

  // 🔴 start()/stop() Future döndürür. Önceki `try { _scanCtrl.start(); }
  // catch` sarmalı yalnız SENKRON hataları yakalıyordu; kamera izni yok /
  // kamera meşgul gibi asenkron hatalar yakalanmadan (Sentry'ye "unhandled
  // exception" olarak) düşüyordu. Hata kullanıcıya zaten kamera panelinin
  // hata ekranından gösterilir.
  void _scanBaslat() {
    unawaited(kameraBaslat(_scanCtrl,
        yer: 'hızlı satış', halaIsteniyor: () => mounted && _kameraAcik));
  }

  void _scanDurdur() {
    unawaited(kameraDurdur(_scanCtrl, yer: 'hızlı satış'));
  }

  // ── Barkod Kontrol ───────────────────────────────────────────────────────────
  // Teşhis: okutulan barkod neden işlenmedi? (yalnız debug konsolu)
  void _barkodAtlandi(String neden, String barkod) {
    if (!kDebugMode) return;
    debugPrint('[BARKOD] $neden → "$barkod" | islemAktif=$_islemAktif '
        'dialogAcik=$_dialogAcik kilitli=$_scannerKilitli '
        'isleniyor=$_barkodIsleniyor kuyruk=${_barkodKuyrugu.length}');
  }

  Future<void> _barkodOkutIsle(String barkod) async {
    if (_islemAktif || _dialogAcik) {
      _barkodAtlandi('kuyruğa alındı (işlem/diyalog açık)', barkod);
      _barkodKuyrugu.add(barkod);
      _kuyruktakiBarkodlariIsle();
      return;
    }
    if (_sonIslenenBarkod == barkod && _sonIslenenZaman != null &&
        DateTime.now().difference(_sonIslenenZaman!) <
            _HizliSatisEkraniState._ayniBarkodMinAralik) {
      _barkodAtlandi('aynı barkod çok kısa aralıkta, yok sayıldı', barkod);
      return;
    }
    if (_scannerKilitli || _barkodIsleniyor) {
      _barkodAtlandi('kuyruğa alındı (kilit/işleniyor)', barkod);
      _barkodKuyrugu.add(barkod);
      _kuyruktakiBarkodlariIsle();
      return;
    }
    await _barkodIsle(barkod);
  }

  Future<void> _barkodIsle(String barkod) async {
    _barkodIsleniyor = true;
    _sonIslenenBarkod = barkod;
    _sonIslenenZaman = DateTime.now();
    _scannerKilitli = true;
    _scannerKilitAcmaTimer = Timer(const Duration(milliseconds: 300), () {
      _scannerKilitli = false;
      _kuyruktakiBarkodlariIsle();
    });
    _bipSes();
    try {
      await _barkodIleEkle(barkod);
    } catch (e, st) {
      LogServisi().hata('Barkod işleme hatası', hata: e, yigin: st);
      if (mounted) {
        BildirimServisi.hata(context, 'Ürün eklenemedi: $barkod bulunamadı veya bir hata oluştu');
      }
    } finally {
      _barkodIsleniyor = false;
    }
  }

  void _kuyruktakiBarkodlariIsle() {
    _barkodIslemeTimer?.cancel();
    // Ekran kapandıktan sonra (ör. satış kaydı sürerken çıkıldı, finally →
    // _islemBitti) yeni zamanlayıcı kurulmaz: dispose() onu iptal edemez ve
    // kapanmış ekranın ref'i kullanılırdı.
    if (!mounted || _barkodKuyrugu.isEmpty || _islemAktif || _dialogAcik) return;
    _barkodIslemeTimer = Timer(const Duration(milliseconds: 150), () async {
      if (!mounted) return;
      if (_barkodKuyrugu.isNotEmpty && !_islemAktif && !_dialogAcik && !_barkodIsleniyor) {
        final barkod = _barkodKuyrugu.removeFirst();
        await _barkodIsle(barkod);
        if (_barkodKuyrugu.isNotEmpty) _kuyruktakiBarkodlariIsle();
      }
    });
  }

  void _bipSes() {
    if (_islemAktif || _dialogAcik) return;
    _player.stop().then((_) {
      _player.play(AssetSource('sounds/bip.mp3'), volume: 0.5);
    }).catchError((_) {});
    Vibration.hasVibrator().then((has) {
      if (has) Vibration.vibrate(duration: 50);
    }).catchError((_) {});
  }

  // ── PLU / Barkod İşleme ──────────────────────────────────────────────────────
  Future<void> _pluAc() async {
    try {  
      _araFocus.unfocus();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        useRootNavigator: true,
        builder: (sheetCtx) => PluEkrani(
          onUrunSec: (urun) {
            ref.read(sepetProvider.notifier).ekleAsync(urun);
            Navigator.pop(sheetCtx);
          },
        ),
      );
    } catch (e) {
      if (kDebugMode) if (mounted) debugPrint('Hata: $e');
    }
  }

  // ── 🆕 HIZLI TUŞ (FAVORİ ÜRÜN) PANELİ ────────────────────────────────────────
  Future<void> _hizliTusAc() async {
    var tekrarAc = true;
    while (tekrarAc && mounted) {
      tekrarAc = false;
      try {
        if (!mounted) return;
        _araFocus.unfocus();
        final sonuc = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useRootNavigator: true,
          builder: (sheetCtx) => HizliTusPaneli(
            onUrunSec: (urun) async {
              Navigator.pop(sheetCtx, 'secildi');
              if (!mounted) return;
              if (_kgBirimMi(urun.birimAdi)) {
                await _kgIleEkle(urun);
              } else {
                await ref.read(sepetProvider.notifier).ekleAsync(urun);
              }
              if (!mounted) return;
              _bipSes();
              if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
            },
            onDuzenle: () => Navigator.pop(sheetCtx, 'duzenle'),
          ),
        );

        if (sonuc == 'duzenle' && mounted) {
          await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const HizliTusYonetimEkrani()),
          );
          tekrarAc = true;
        }
      } catch (e) {
        if (kDebugMode) if (mounted) debugPrint('Hızlı tuş hatası: $e');
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  // 🆕 FİŞ BARKODU TANIMA
  static final _fisNoDeseni = RegExp(r'^(MKP|CRI|MSA)\d{13}$');
  bool _fisBarkoduMu(String b) => _fisNoDeseni.hasMatch(b.toUpperCase());

  // ══════════════════════════════════════════════════════════════════════
  // 🆕 FİŞ GERİ ÇAĞIRMA
  Future<void> _fisGeriCagir(String fisNo) async {
    try {
      final satis = await _satisDepo.fisNoIleGetir(fisNo);
      if (!mounted) return;

      if (satis == null) {
        BildirimServisi.uyari(context,
            'Fiş bulunamadı veya iptal edilmiş: $fisNo');
        return;
      }

      final mevcutSepet = ref.read(sepetProvider).kalemler;
      if (mevcutSepet.isNotEmpty) {
        final devam = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            title: const Row(children: [
              Icon(Icons.warning_amber_rounded, color: TsRenk.uyari),
              SizedBox(width: 8),
              Expanded(child: Text('Sepet Dolu', style: TextStyle(fontSize: 15))),
            ]),
            content: Text(
              'Sepetinizde ${mevcutSepet.length} ürün var.\n\n'
              'Fiş geri çağrılırsa bu ürünler SİLİNECEK.',
              style: const TextStyle(fontSize: 13),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Vazgeç')),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: TsRenk.uyari),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sepeti Boşalt, Devam Et'),
              ),
            ],
          ),
        );
        if (devam != true || !mounted) return;
      }

      final onay = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(Icons.receipt_long_rounded, color: TsRenk.primary),
            SizedBox(width: 8),
            Expanded(child: Text('Fiş Bulundu', style: TextStyle(fontSize: 15))),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fisOzetSatiri('Fiş No', satis.fisNo ?? '-'),
              _fisOzetSatiri('Tarih',
                  DateFormat('dd.MM.yyyy HH:mm').format(satis.tarih)),
              if ((satis.cariAdi ?? '').isNotEmpty)
                _fisOzetSatiri('Cari', satis.cariAdi!),
              _fisOzetSatiri('Ürün', '${satis.kalemler.length} kalem'),
              _fisOzetSatiri('Tutar', ParaUtils.formatla(satis.genelToplam)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: TsRenk.zemin(TsRenk.uyari),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: TsRenk.uyari),
                ),
                child: const Row(children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: TsRenk.uyari),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Fişin ürünleri sepete yüklenecek. Miktar '
                      'değiştirebilir, kalem silebilir, yeni ürün '
                      'ekleyebilirsiniz.\n\n'
                      'Tamamladığınızda FİŞ GÜNCELLENECEK — müşterideki '
                      'basılı fiş ile sistemdeki kayıt farklı olacaktır.',
                      style: TextStyle(
                          fontSize: 12, color: TsRenk.uyari),
                    ),
                  ),
                ]),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç')),
            FilledButton.icon(
              icon: const Icon(Icons.edit_rounded, size: 18),
              onPressed: () => Navigator.pop(ctx, true),
              label: const Text('Fişi Düzenle'),
            ),
          ],
        ),
      );
      if (onay != true || !mounted) return;

      // 🔴 DÜZELTME (kritik — derin denetimde bulundu): fiş geri çağrılıp
      // "Tamamla" ile güncellenince kalemler/tutar SESSİZCE değişiyordu —
      // bu satış için zaten bir fatura kesilmişse, basılı/GİB'e gönderilmiş
      // faturayla sistemdeki kayıt burada diverjans yaşayabiliyordu.
      // Codebase'in her yerinde uygulanan "faturalandırılmış bir satış
      // doğrudan düzenlenemez" kuralı bu girişte hiç kontrol edilmiyordu.
      final faturaId = await FaturalandirmaServisi.mevcutFaturaId(satisId: satis.id);
      if (faturaId != null) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(children: [
              Icon(Icons.info_outline, color: TsRenk.uyari),
              SizedBox(width: 8),
              Expanded(child: Text('Bu Satış Faturalandırılmış')),
            ]),
            content: const Text(
                'Bu fiş için zaten bir fatura kesilmiş — kalemleri/tutarı '
                'değiştirmek üzere geri çağrılamaz. Düzeltme yapmak için '
                'Satış Detayı\'ndan "İade Et" ile ters kayıt oluşturun.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
            ],
          ),
        );
        return;
      }

      ref.read(sepetProvider.notifier).temizle();

      // Cari satışsa müşteri de sepete yüklenir (ekranda görünür): kasiyer
      // ödemeyi Nakit'e çevirirken müşteriyi kaldırabilir ya da bırakabilir.
      // Kalemlerden ÖNCE seçilir; kalemler fişteki fiyatla (fiyatOverride)
      // eklendiği için müşteri fiyatlaması eski satış fiyatlarını bozmaz.
      if (satis.cariId != null) {
        final cari = await _cariDepo.idileGetir(satis.cariId!);
        if (cari != null) {
          ref.read(sepetProvider.notifier).musteriSec(cari);
        }
      }

      final bulunamayan = <String>[];
      for (final k in satis.kalemler) {
        final urun = await _urunDepo.idileGetir(k.urunId);
        if (urun == null) {
          bulunamayan.add(k.urunAdi);
          continue;
        }
        ref.read(sepetProvider.notifier).ekle(
          urun,
          miktar: k.miktar,
          fiyatOverride: k.birimFiyat,
        );
      }
      if (!mounted) return;

      setState(() {
        _guncellenenSatis = satis;
      });

      if (bulunamayan.isNotEmpty) {
        BildirimServisi.uyari(context,
            '${bulunamayan.length} ürün artık kayıtlı değil ve sepete '
            'yüklenemedi: ${bulunamayan.take(3).join(", ")}'
            '${bulunamayan.length > 3 ? "…" : ""}');
      } else {
        BildirimServisi.basari(context,
            'Fiş ${satis.fisNo} sepete yüklendi — düzeltme yapıp '
            'veya ürün ekleyip tamamlayın');
      }
    } catch (e) {
      if (mounted) BildirimServisi.hata(context, 'Fiş çağrılamadı: $e');
    }
  }

  Widget _fisOzetSatiri(String etiket, String deger) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(
            width: 62,
            child: Text('$etiket:',
                style: TextStyle(
                    fontSize: 12, color: context.textSecondary)),
          ),
          Expanded(
            child: Text(deger,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Future<void> _barkodIleEkle(String barkod) async {
    if (!mounted) return;
    // Okuyucu sonekleri (CR/LF/TAB/GS) ve boşluklar temizlenir.
    final b = BarkodServisi.normalizeEt(barkod);
    if (b.isEmpty) return;

    if (_fisBarkoduMu(b)) {
      await _fisGeriCagir(b.toUpperCase());
      return;
    }

    // 🔴 DÜZELTME (Madde 34 — Barkod/POS denetimi, 2026-09-20): burada
    // ÖNCEDEN barkod_servisi.dart'taki KANONİK tartimBarkodCoz()'un
    // BAĞIMSIZ, kontrol basamağı doğrulaması OLMAYAN bir kopyası vardı.
    // Sonuç: bozuk/hatalı bir taramadan gelen (ör. tarayıcı bir hane
    // yanlış okudu) 13 haneli, prefix 20-29 ile başlayan HERHANGİ bir
    // dizi, EAN-13 kontrol basamağı hiç doğrulanmadan ağırlık/ürün kodu
    // olarak GÜVENİLİYOR ve doğrudan sepete ekleniyordu — bu miktar
    // stok_hareket/kasa/cari'yi gerçek bir satışta etkiler. Artık
    // BarkodServisi.tartimBarkodCoz() kullanılıyor (ean13Gecerli()
    // kontrolü dahil) — geçersiz kontrol basamaklı bir tarama artık
    // SESSİZCE kabul edilmiyor, aşağıdaki normal barkod arama yoluna
    // düşüyor (muhtemelen "Ürün Bulunamadı" — bu, YANLIŞ bir miktarı
    // sessizce kabul etmekten çok daha güvenli bir başarısızlık şekli).
    // Terazi ürün kodu "00123" ya da sıfırsız "123" kayıtlı olabilir
    // (UrunDeposu.teraziUrunuGetir — alım/iade ile AYNI kural).
    TartimBarkodSonuc? tartim;
    if (b.length == 13) {
      tartim = BarkodServisi.tartimBarkodCoz(b);
      if (tartim != null) {
        final urun = await _urunDepo.teraziUrunuGetir(tartim.urunKodu);
        if (!mounted) return;
        if (urun != null) {
          await _teraziUrunuEkle(urun, tartim);
          return;
        }
      }
    }

    // 🔴 EKLENDİ (Madde 34 — Barkod/POS denetimi, 2026-09-20): GS1-128/
    // GS1-DataMatrix çözücü (barkod_servisi.dart gs1128Coz/barkodTurunuBul)
    // ZATEN yazılmıştı ama HİÇ ÇAĞRILMIYORDU — gerçek bir GS1 barkodu
    // (ör. "(01)08691234567890(17)261231(10)LOT123") literal bir dize
    // olarak urunler.barkod'a karşı aranıyordu, hiçbir zaman eşleşmez ve
    // "Ürün Bulunamadı" verirdi. Artık AI(01) (GTIN) ayıklanıp aranıyor
    // — GTIN-14, EAN-13 kökenli ürünlerde baştaki dolgu sıfırıyla
    // birlikte 14 hane olduğundan, hem tam GTIN hem son-13-hane (EAN-13
    // karşılığı) denenir.
    if (BarkodServisi.barkodTurunuBul(b) == BarkodTuru.gs1128) {
      final ai = BarkodServisi.gs1128Coz(b);
      final gtin = ai['AI_01'] ?? ai['AI_02'];
      if (gtin != null && gtin.isNotEmpty) {
        final gs1Urun = await _urunBarkodlaBul(gtin, gtin14Kok: true);
        if (!mounted) return;
        if (gs1Urun != null) {
          if (_kgBirimMi(gs1Urun.birimAdi)) {
            await _kgIleEkle(gs1Urun);
          } else {
            await ref.read(sepetProvider.notifier).ekleAsync(gs1Urun);
          }
          Future.microtask(() {
            if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
          });
          return;
        }
      }
    }

    // UPC-A (12 hane) ↔ EAN-13 (başına 0) eşdeğerliği dahil denenir.
    final urun = await _urunBarkodlaBul(b);
    if (!mounted) return;
    if (urun != null) {
      if (_kgBirimMi(urun.birimAdi)) {
        await _kgIleEkle(urun);
      } else {
        await ref.read(sepetProvider.notifier).ekleAsync(urun);
      }
      Future.microtask(() {
        if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
      });
      return;
    }
    if (!mounted) return;
    // 🔴 Bu iletişim kutusu açıkken kamera çalışmaya devam ediyordu: aynı
    // bilinmeyen barkod kuyruğa tekrar tekrar ekleniyor, diyalog kapanınca
    // arka arkaya birden fazla "Ürün Bulunamadı" penceresi açılıyordu.
    // Diğer tüm diyaloglardaki gibi kamera durdurulur, işlem kilitlenir.
    // Kısa hata sesi + çift titreşim (diyalog açılmadan hemen önce).
    BarkodServisi().hataBildir();
    // Terazi barkodu: ağırlığı da içeren 13 haneli barkodla ürün AÇILMAZ
    // (bir sonraki tartımda ağırlık değişir, ürün bir daha bulunmazdı) —
    // terazi ürün koduyla açılır.
    final t = tartim;
    await _kilitliDiyalog(() => t != null
        ? _teraziUrunuBulunamadiAkisi(t)
        : _urunBulunamadiAkisi(b));
  }

  /// Barkod akışında diyalog açarken kamera/kuyruk kilidi. Diyalog kapanınca
  /// kuyruk, son-barkod ve kilit durumu sıfırlanır.
  Future<void> _kilitliDiyalog(Future<void> Function() akis) async {
    _barkodKuyrugu.clear();
    _islemBasladi();
    try {
      await akis();
    } finally {
      // Diyalog açıkken biriken (aynı bilinmeyen barkodun) tekrarları atılır;
      // aksi halde "Hayır"dan sonra aynı pencere yeniden açılır ya da kuyruk
      // yüzünden sonraki okutmalar yutulurdu. Tekrar okutma serbest kalsın
      // diye son-barkod/kilit durumu da sıfırlanır.
      _barkodKuyrugu.clear();
      _sonIslenenBarkod = null;
      _sonIslenenZaman = null;
      _scannerKilitli = false;
      _islemBitti();
      // Windows: diyalogdan dönünce arama kutusu "odakta görünür" ama metin
      // girişi bağlantısı kopuk kalabiliyor → USB okuyucunun yazdığı karakterler
      // kutuya ulaşmıyor, DonanimBarkodDinleyici de "kutu odakta" diye karışmıyor
      // (iki yol da çalışmaz). Odak bir kare boyunca bırakılıp geri verilerek
      // bağlantı yeniden kurulur. Mobilde okuma kamerayla olduğu için gerekmez.
      if (mounted && Platform.isWindows) {
        _araFocus.unfocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _araFocus.requestFocus();
        });
      }
    }
  }

  static String _kgMetni(double kg) =>
      kg.toStringAsFixed(3).replaceAll('.', ',');

  /// Terazi barkodundan gelen ürünü ağırlığıyla sepete ekler. Miktar ürünün
  /// birimine göre: KG → 0,450; GRAM → 450. Birim ağırlık değilse (adet,
  /// litre…) SORMADAN eklenmez — önceden "0,450 adet" sessizce giriyordu.
  ///
  /// Fiyatlı etikette (Ayarlar → Terazi) ağırlık = etiket tutarı ÷ ürünün
  /// kg fiyatı; ürün fiyatı 0 ise hesaplanamaz → eklenmez.
  Future<void> _teraziUrunuEkle(UrunModel urun, TartimBarkodSonuc tartim) async {
    final gram = tartim.gramHesapla(urun.indirimliFiyat);
    if (gram == null) {
      BarkodServisi().hataBildir();
      BildirimServisi.hata(context,
          '${urun.urunAdi}: etiket ${ParaUtils.formatla(tartim.etiketTutari ?? 0)} '
          'ama ürünün satış fiyatı yok — ağırlık hesaplanamadı');
      return;
    }
    final kg = gram / 1000.0;
    var miktar = teraziMiktari(urun.birimAdi, gram);
    if (miktar == null) {
      BarkodServisi().hataBildir();
      bool? ekle;
      await _kilitliDiyalog(() async {
        if (!mounted) return;
        ekle = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(children: [
              Icon(Icons.scale_rounded, color: TsRenk.uyari),
              SizedBox(width: 8),
              Expanded(child: Text('Birim Uyuşmuyor', style: TextStyle(fontSize: 15))),
            ]),
            content: Text(
                '${urun.urunAdi}\n\n'
                'Terazi ${_kgMetni(kg)} kg tarttı ama bu ürünün birimi '
                '"${urun.birimAdi}".\n\n'
                'Eklerseniz ${_kgMetni(kg)} ${urun.birimAdi} × '
                '${ParaUtils.formatla(urun.indirimliFiyat)} = '
                '${ParaUtils.formatla(ParaUtils.yuvarla(kg * urun.indirimliFiyat))} olur.\n\n'
                'Doğrusu: ürün kartında birimi KG yapın.',
                style: const TextStyle(fontSize: 13)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('${_kgMetni(kg)} Olarak Ekle'),
              ),
            ],
          ),
        );
      });
      if (ekle != true || !mounted) return;
      miktar = miktarYuvarla(kg);
    }
    await ref.read(sepetProvider.notifier).ekleAsync(urun, miktar: miktar);
    if (!mounted) return;
    Future.microtask(() {
      if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
    });
  }

  /// Terazi barkodu okundu ama ürün kodu hiçbir üründe yok. Ürün, TERAZİ
  /// ÜRÜN KODUYLA (ör. 00123) açılır — tam 13 haneli barkodla değil.
  Future<void> _teraziUrunuBulunamadiAkisi(TartimBarkodSonuc tartim) async {
    final kayitYap = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.scale_rounded, color: TsRenk.uyari),
          SizedBox(width: 8),
          Expanded(child: Text('Terazi Ürünü Kayıtlı Değil', style: TextStyle(fontSize: 15))),
        ]),
        content: Text(
            'Terazi ürün kodu: ${tartim.urunKodu}\n'
            '${tartim.fiyatli ? 'Etiket tutarı: ${ParaUtils.formatla(tartim.etiketTutari!)}' : 'Ağırlık: ${_kgMetni(tartim.miktarKg)} kg'}\n\n'
            'Bu kodla ürün yok. Ürün kartının BARKOD alanına '
            '${tartim.urunKodu} yazılmalı, birimi KG olmalı.\n\n'
            'Şimdi eklemek ister misiniz?',
            style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hayır'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ürün Ekle'),
          ),
        ],
      ),
    );
    if (kayitYap != true || !mounted) return;
    final eklendi = await context.push<bool>(
      '/urun/ekle',
      extra: {'barkod': tartim.urunKodu, 'kaynak': 'hizli_satis'},
    );
    if (eklendi != true || !mounted) return;
    final yeniUrun = await _urunDepo.teraziUrunuGetir(tartim.urunKodu);
    if (yeniUrun == null || !mounted) return;
    final gram = tartim.gramHesapla(yeniUrun.indirimliFiyat);
    final miktar = gram == null ? null : teraziMiktari(yeniUrun.birimAdi, gram);
    if (gram == null || miktar == null) {
      BildirimServisi.uyari(context,
          '${yeniUrun.urunAdi} kaydedildi ama birimi "${yeniUrun.birimAdi}" ya da '
          'fiyatı uygun değil — birimi KG yapıp etiketi tekrar okutun');
      return;
    }
    await ref.read(sepetProvider.notifier).ekleAsync(yeniUrun, miktar: miktar);
    if (!mounted) return;
    BildirimServisi.basari(context,
        '${yeniUrun.urunAdi} ${_kgMetni(gram / 1000.0)} kg sepete eklendi');
    Future.microtask(() {
      if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
    });
  }

  /// "Ürün bulunamadı → şimdi ekleyelim mi?" akışı.
  Future<void> _urunBulunamadiAkisi(String b) async {
    final kayitYap = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.search_off_rounded, color: TsRenk.uyari),
          SizedBox(width: 8),
          Text('Ürün Bulunamadı', style: TextStyle(fontSize: 15)),
        ]),
        content: Text('$b\n\nBu barkodla ürün kaydı yok.\nŞimdi eklemek ister misiniz?',
            style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hayır'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ürün Ekle'),
          ),
        ],
      ),
    );
    if (kayitYap != true || !mounted) return;
    final eklendi = await context.push<bool>(
      '/urun/ekle',
      extra: {'barkod': b, 'kaynak': 'hizli_satis'},
    );
    if (!mounted) return;
    if (eklendi == true) {
      final yeniUrun = await _urunDepo.barkodlaGetir(b);
      if (!mounted) return;
      if (yeniUrun != null) {
        ref.read(sepetProvider.notifier).ekle(yeniUrun);
        BildirimServisi.basari(context, '${yeniUrun.urunAdi} sepete eklendi');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_sepetScroll.hasClients) {
            _sepetScroll.animateTo(0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut);
          }
        });
      }
    }
  }

  /// Barkodu eşdeğer biçimleriyle sırayla arar (UPC-A ↔ EAN-13, GTIN-14).
  /// iOS UPC-A'yı 13 hane, Android 12 hane döndürür; ürün depoda hangisiyle
  /// kayıtlıysa bulunur. [gtin14Kok]: 14 haneli GTIN'in ilk hanesi atılmış
  /// (EAN-13 kökü) hali de denenir.
  Future<UrunModel?> _urunBarkodlaBul(String barkod,
      {bool gtin14Kok = false}) async {
    // barkodlaGetir eşdeğerleri (UPC-A ↔ EAN-13, 0 ile başlayan GTIN-14)
    // artık KENDİSİ dener — burada tekrar açmak sorgu sayısını katlıyordu.
    final urun = await _urunDepo.barkodlaGetir(barkod);
    if (urun != null) return urun;
    // GS1 AI(01) GTIN-14'ünün göstergesi 0 değilse (ör. 1 = koli) eşdeğer
    // üretilmez; GS1 yolu yine de EAN-13 kökünü dener (önceki davranış).
    if (gtin14Kok && barkod.length == 14 && !barkod.startsWith('0')) {
      return _urunDepo.barkodlaGetir(barkod.substring(1));
    }
    return null;
  }

  bool _kgBirimMi(String birimAdi) {
    final b = birimAdi.toLowerCase()
        .replaceAll('ı', 'i').replaceAll('İ'.toLowerCase(), 'i');
    return b == 'kg' || b == 'kilogram' || b == 'gr' || b == 'gram' ||
        b == 'lt' || b == 'litre' || b == 'ml' || b == 'mt' || b == 'metre';
  }

  Future<void> _kgIleEkle(UrunModel urun) async {
    if (!mounted) return;
    _dialogAcik = true;
    _islemAktif = true;
    if (_kameraAcik) _scanDurdur();

    final ctrl = TextEditingController();
    double m = 0;

    // Canlı terazi (Ayarlar → Terazi): KG / GRAM birimli üründe sabit ağırlık
    // miktar kutusuna kendiliğinden yazılır; kasiyer Ekle / Enter ile onaylar.
    // Kasiyer elle yazarsa terazi artık kutuya dokunmaz. Terazi yoksa /
    // cevap vermiyorsa pencere eskisi gibi elle girişle çalışır.
    final tBirim = teraziBirimi(urun.birimAdi);
    final canliTerazi = CanliTartimSeridi.etkin && tBirim != TeraziBirimi.uyumsuz;
    var elleYazildi = false;
    double? teraziDegeri; // kutuya teraziden yazılan değer (ürün biriminde)
    double? kabulKg; // eklenirse teraziye bildirilecek ağırlık (sıfıra dönüş kilidi)

    void ekle(BuildContext ctx) {
      final mv = ParaUtils.sayiCoz(ctrl.text);
      if (mv == null || mv <= 0) return;
      kabulKg = (teraziDegeri != null && (mv - teraziDegeri!).abs() < 1e-9)
          ? (tBirim == TeraziBirimi.gram ? mv / 1000.0 : mv)
          : null;
      _dialogAcik = false;
      _islemAktif = false;
      Navigator.pop(ctx, mv);
    }

    final miktar = await showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: [
            const Icon(Icons.scale_rounded, color: TsRenk.uyari),
            const SizedBox(width: 8),
            Expanded(child: Text(urun.urunAdi,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (canliTerazi)
              CanliTartimSeridi(
                gram: tBirim == TeraziBirimi.gram,
                onSabit: (kg) {
                  if (elleYazildi) return;
                  final deger = tBirim == TeraziBirimi.gram
                      ? (kg * 1000).roundToDouble()
                      : miktarYuvarla(kg);
                  teraziDegeri = deger;
                  m = deger;
                  ctrl.text = tBirim == TeraziBirimi.gram
                      ? deger.toStringAsFixed(0)
                      : deger.toStringAsFixed(3).replaceAll('.', ',');
                  ss(() {});
                },
              ),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(
                labelText: 'Miktar (${urun.birimAdi})',
                prefixIcon: const Icon(Icons.scale_rounded, color: TsRenk.uyari),
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) {
                elleYazildi = true;
                teraziDegeri = null;
                m = ParaUtils.sayiCoz(v) ?? 0;
                ss(() {});
              },
              onSubmitted: canliTerazi ? (_) => ekle(ctx) : null,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: m > 0 ? TsRenk.zemin(TsRenk.basarili) : TsRenk.arkaplan(ctx),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: m > 0 ? TsRenk.basarili : TsRenk.ayirac(ctx)),
              ),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  // 🔴 DÜZELTME (hızlı satış derin analizi, 2026-09-14):
                  // '\$' (kaçışlı dolar) kullanıldığı için bu iki metin
                  // hiç interpolasyon YAPMIYORDU — ekranda kelimenin tam
                  // anlamıyla "${m.toStringAsFixed(3)} ${urun.birimAdi}"
                  // yazıyordu, gerçek miktar/birim fiyat GÖRÜNMÜYORDU.
                  Text('${m.toStringAsFixed(3)} ${urun.birimAdi}',
                      style: TextStyle(fontSize: 12, color: TsRenk.metinIkincil(ctx))),
                  Text('@${ParaUtils.formatla(urun.indirimliFiyat)}/${urun.birimAdi}',
                      style: TextStyle(fontSize: 12, color: TsRenk.metinIkincil(ctx))),
                ]),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Tutar:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text(m > 0 ? ParaUtils.formatla(m * urun.indirimliFiyat) : '—',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                        color: m > 0 ? TsRenk.basarili : context.textSecondary)),
                ]),
              ]),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () { _dialogAcik = false; _islemAktif = false; Navigator.pop(ctx); },
              child: const Text('İptal'),
            ),
            FilledButton.icon(
              onPressed: () => ekle(ctx),
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: const Text('Ekle'),
              style: FilledButton.styleFrom(foregroundColor: Colors.white,
                  backgroundColor: TsRenk.uyari),
            ),
          ],
        ),
      ),
    ).whenComplete(() => dialogSonrasiBirak([ctrl]));

    if (_kameraAcik && mounted) _scanBaslat();
    if (!mounted || miktar == null || miktar <= 0) return;
    ref.read(sepetProvider.notifier).ekle(urun, miktar: miktar);
    // Teraziden gelen ağırlık eklendi → terazi boşalmadan aynı tartım
    // ikinci kez alınamaz (çift Enter / çift okutma koruması).
    if (kabulKg != null) TeraziServisi().kabulEdildi(kabulKg!);
    Future.microtask(() {
      if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
    });
    _kuyruktakiBarkodlariIsle();
  }

  // ── Arama ────────────────────────────────────────────────────────────────────
  /// Arama kutusunda Enter. PC'deki USB okuyucu ve el terminalinin tarama
  /// tuşu barkodu bu kutuya "yazıp" Enter'a basar — önceden burada hiçbir
  /// işleyici yoktu: okutulan ürün sepete EKLENMİYOR, sadece arama listesi
  /// açılıyordu. Barkoda benzeyen girdi normal barkod akışından (tartım,
  /// GS1, fiş geri çağırma, "ürün bulunamadı → kaydet" dahil) geçer; ürün
  /// adı yazılmışsa ve tek sonuç varsa o ürün eklenir.
  Future<void> _aramaGonderildi(String q) async {
    final temiz = q.trim();
    if (temiz.isEmpty) return;
    // "*3" + Enter: sepetin en üstündeki (son okutulan) ürünün miktarına
    // 3 EKLER (2 iken *5 → 7, *3 → 10). Ürün araması/barkod akışına girmez.
    if (temiz.startsWith('*')) {
      _sonUrunMiktariniAyarla(temiz.substring(1));
      return;
    }
    if (barkodaBenziyor(temiz) || _fisBarkoduMu(temiz)) {
      _araDebounce?.cancel();
      ++_aramaId; // uçuştaki arama sonucunu geçersiz kıl
      _araCtrl.clear();
      setState(() => _aramaSonuclari = []);
      _araFocus.requestFocus();
      await _barkodOkutIsle(temiz);
      return;
    }
    _araDebounce?.cancel();
    final aramaId = ++_aramaId;
    try {
      final sonuclar = await _urunDepo.ara(temiz, limit: 20);
      if (!mounted || aramaId != _aramaId) return;
      if (sonuclar.length == 1) {
        await _urunSepeteEkleAkilli(sonuclar.first);
        _araFocus.requestFocus();
      } else {
        setState(() => _aramaSonuclari = sonuclar);
        if (sonuclar.isEmpty) {
          BarkodServisi().hataSesiCal();
          BildirimServisi.uyari(context, '"$temiz" için ürün bulunamadı');
        }
      }
    } catch (_) {
      // arama hatası — kullanıcı listeden seçmeye devam edebilir
    }
  }

  void _sonUrunMiktariniAyarla(String metin) {
    _araDebounce?.cancel();
    ++_aramaId;
    _araCtrl.clear();
    setState(() => _aramaSonuclari = []);
    _araFocus.requestFocus();
    final sepet = ref.read(sepetProvider);
    final n = ParaUtils.sayiCoz(metin.trim());
    if (sepet.bos) {
      BildirimServisi.uyari(context, 'Sepet boş — önce ürün okutun');
    } else if (n == null || n <= 0 || n > 99999) {
      BildirimServisi.uyari(context, 'Geçersiz miktar: *$metin');
    } else {
      // Yeni ürün her zaman 0. sıraya eklenir (bkz. SepetNotifier.ekle).
      ref.read(sepetProvider.notifier).miktarGuncelle(0, sepet.kalemler[0].miktar + n);
      if (_sepetScroll.hasClients) _sepetScroll.jumpTo(0);
    }
  }

  void _aramaDegisti(String q) {
    _araDebounce?.cancel();
    final temiz = q.trim();
    if (temiz.isEmpty) {
      setState(() => _aramaSonuclari = []);
      return;
    }
    if (temiz.length < 2) return;
    final aramaId = ++_aramaId;
    _araDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final sonuclar = await _urunDepo.ara(temiz, limit: 20);
        if (!mounted || aramaId != _aramaId) return;
        setState(() => _aramaSonuclari = sonuclar);
      } catch (e) { /* ignore */ }
    });
  }

  Future<void> _urunSepeteEkleAkilli(UrunModel urun) async {
    try {
      if (_kgBirimMi(urun.birimAdi)) {
        _kgIleEkle(urun);
      } else {
        await ref.read(sepetProvider.notifier).ekleAsync(urun);
      }
      // Ekran await sırasında kapanmış olabilir (barkod okutma anında).
      if (!mounted) return;
      _araCtrl.clear();
      setState(() => _aramaSonuclari = []);
      Future.microtask(() {
        if (_sepetScroll.hasClients && _sepetScroll.position.pixels > 0) {
          _sepetScroll.jumpTo(0);
        }
      });
    } catch (e, st) {
      LogServisi().hata('Ürün ekleme hatası', hata: e, yigin: st);
      if (mounted) {
        BildirimServisi.hata(context, '${urun.urunAdi} sepete eklenemedi: $e');
      }
    }
  }

  // ── Kamera Toggle ────────────────────────────────────────────────────────────
  void _kameraToggle() {
    final yeni = !_kameraAcik;
    // Açılışta start() ÇAĞRILMAZ: panel içindeki MobileScanner yerleşince
    // controller'ı kendisi başlatır (autoStart). Önceden ikisi birden
    // çağırıyordu → ikinci start() "controllerInitializing" hatası atıyordu
    // (biri yakalanmadan). Kapanışta durdurmak güvenli (çalışmıyorsa no-op).
    if (!yeni) _scanDurdur();
    setState(() => _kameraAcik = yeni);
  }

}
