// lib/ekranlar/ayarlar/terazi_ayar_ekrani.dart
//
// Ayarlar → Terazi. İki bölüm:
//  1. Etiketli terazi: barkod biçimi (önek, ürün kodu hanesi, ağırlık/fiyat)
//     + "etiket dene" (okutulan etiket nasıl çözülüyor, hangi ürün).
//  2. Canlı terazi: bağlantı (COM / USB / Ağ / Deneme), port, hız,
//     protokol, mod, sınırlar; canlı ağırlık + ham veri günlüğü; deneme
//     terazisinde ağırlık verilerek kasa akışı cihazsız denenir.
// Ayarlar CİHAZA ÖZEL (SharedPreferences) — veritabanı / bulut etkilenmez.
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../cekirdek/terazi/terazi_protokolleri.dart';
import '../../cekirdek/utils/para_utils.dart';
import '../../depolar/urun_deposu.dart';
import '../../servisler/barkod_servisi.dart';
import '../../servisler/bildirim_servisi.dart';
import '../../servisler/terazi/baglanti/deneme_terazisi.dart';
import '../../servisler/terazi/baglanti/usb_seri_baglanti.dart';
import '../../servisler/terazi/baglanti/windows_seri_port.dart';
import '../../servisler/terazi/terazi_ayarlari.dart';
import '../../servisler/terazi/terazi_servisi.dart';
import '../../tasarim_sistemi/tasarim_sistemi.dart';

class TeraziAyarEkrani extends StatefulWidget {
  const TeraziAyarEkrani({super.key});

  @override
  State<TeraziAyarEkrani> createState() => _TeraziAyarEkraniState();
}

class _TeraziAyarEkraniState extends State<TeraziAyarEkrani> {
  final _servis = TeraziServisi();
  late TeraziAyarlari _a;
  bool _kaydediliyor = false;

  final _onekCtrl = TextEditingController();
  final _agAdresCtrl = TextEditingController();
  final _agPortCtrl = TextEditingController();
  final _minCtrl = TextEditingController();
  final _kapasiteCtrl = TextEditingController();
  final _sorguCtrl = TextEditingController();
  final _zamanCtrl = TextEditingController();
  final _denemeKgCtrl = TextEditingController(text: '1,250');
  final _etiketDeneCtrl = TextEditingController();
  String? _etiketSonuc;

  List<({String kimlik, String ad})> _portlar = [];
  bool _portAraniyor = false;

  static final bool _windows = Platform.isWindows;
  static final bool _android = Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _formuDoldur(_servis.ayar);
    _portlariYenile();
  }

  @override
  void dispose() {
    for (final c in [
      _onekCtrl,
      _agAdresCtrl,
      _agPortCtrl,
      _minCtrl,
      _kapasiteCtrl,
      _sorguCtrl,
      _zamanCtrl,
      _denemeKgCtrl,
      _etiketDeneCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _sayi(double v) => v.toString().replaceAll('.', ',');

  void _formuDoldur(TeraziAyarlari a) {
    _a = a;
    _onekCtrl.text = a.etiket.onekMetni;
    _agAdresCtrl.text = a.agAdres;
    _agPortCtrl.text = '${a.agPort}';
    _minCtrl.text = _sayi(a.minKg);
    _kapasiteCtrl.text = _sayi(a.kapasiteKg);
    _sorguCtrl.text = '${a.sorguAraligiMs}';
    _zamanCtrl.text = '${a.zamanAsimiMs}';
  }

  /// Bu platformda seçilebilen bağlantı türleri (kayıtlı olan her zaman dahil).
  List<TeraziBaglantiTuru> get _turler => TeraziBaglantiTuru.values
      .where(
        (t) =>
            t == _a.baglanti ||
            switch (t) {
              TeraziBaglantiTuru.seriPort => _windows,
              TeraziBaglantiTuru.usb => _android,
              _ => true,
            },
      )
      .toList();

  Future<void> _portlariYenile() async {
    if (!_windows && !_android) return;
    setState(() => _portAraniyor = true);
    final l = <({String kimlik, String ad})>[];
    if (_windows) {
      for (final p in await windowsComPortlari()) {
        l.add((kimlik: p, ad: p));
      }
    } else {
      for (final c in await usbSeriCihazlari()) {
        l.add((kimlik: c.kimlik, ad: c.ad));
      }
    }
    if (!mounted) return;
    setState(() {
      _portlar = l;
      _portAraniyor = false;
    });
  }

  /// Formdaki metin alanlarını ayara işler; hata → metin.
  (TeraziAyarlari?, String?) _formdanAyar() {
    final onekler = EtiketBarkodBicimi.oneklerCoz(_onekCtrl.text);
    if (onekler == null) {
      return (
        null,
        'Önekler 20–29 arasında olmalı (ör. "20-29" ya da "27, 28")',
      );
    }
    final agPort = int.tryParse(_agPortCtrl.text.trim());
    final minKg = ParaUtils.sayiCoz(_minCtrl.text);
    final kapasite = ParaUtils.sayiCoz(_kapasiteCtrl.text);
    final sorgu = int.tryParse(_sorguCtrl.text.trim());
    final zaman = int.tryParse(_zamanCtrl.text.trim());
    if (agPort == null ||
        minKg == null ||
        kapasite == null ||
        sorgu == null ||
        zaman == null) {
      return (null, 'Sayısal alanları kontrol edin');
    }
    // Port listesinde görünen ilk port seçilmiş sayılır (kullanıcı açıp
    // seçmediyse de ekranda gördüğü kaydedilsin).
    final seri =
        _a.baglanti == TeraziBaglantiTuru.seriPort ||
        _a.baglanti == TeraziBaglantiTuru.usb;
    final port = (seri && _a.port.isEmpty && _portlar.isNotEmpty)
        ? _portlar.first.kimlik
        : _a.port;
    final a = _a.copyWith(
      port: port,
      etiket: EtiketBarkodBicimi(
        onekler: onekler,
        kodHane: _a.etiket.kodHane,
        deger: _a.etiket.deger,
      ),
      agAdres: _agAdresCtrl.text.trim(),
      agPort: agPort,
      minKg: minKg,
      kapasiteKg: kapasite,
      sorguAraligiMs: sorgu,
      zamanAsimiMs: zaman,
    );
    final hata = a.denetle();
    return hata == null ? (a, null) : (null, hata);
  }

  Future<void> _kaydet() async {
    if (_kaydediliyor) return;
    final (a, hata) = _formdanAyar();
    if (a == null) {
      BildirimServisi.hata(context, hata!);
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      final h = await _servis.ayarlariKaydet(a);
      if (!mounted) return;
      if (h != null) {
        BildirimServisi.hata(context, h);
      } else {
        setState(() => _a = a);
        BildirimServisi.basari(
          context,
          a.canliAcik
              ? 'Terazi ayarları kaydedildi — bağlanılıyor'
              : 'Terazi ayarları kaydedildi',
        );
      }
    } catch (e) {
      if (mounted) BildirimServisi.hata(context, 'Kaydedilemedi: $e');
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  Future<void> _etiketDene() async {
    final b = BarkodServisi.normalizeEt(_etiketDeneCtrl.text);
    final onekler = EtiketBarkodBicimi.oneklerCoz(_onekCtrl.text);
    if (onekler == null) {
      setState(() => _etiketSonuc = 'Önekler geçersiz');
      return;
    }
    final bicim = EtiketBarkodBicimi(
      onekler: onekler,
      kodHane: _a.etiket.kodHane,
      deger: _a.etiket.deger,
    );
    final t = BarkodServisi.tartimBarkodCoz(b, bicim: bicim);
    if (t == null) {
      setState(
        () => _etiketSonuc = b.length != 13
            ? 'Barkod 13 hane olmalı (${b.length} hane okundu)'
            : !onekler.contains(int.tryParse(b.substring(0, 2)) ?? -1)
            ? 'Önek ${b.substring(0, 2)} terazi öneki değil — normal ürün barkodu sayılır'
            : 'Kontrol hanesi hatalı ya da değer 0 — etiket geçersiz',
      );
      return;
    }
    final urun = await UrunDeposu().teraziUrunuGetir(t.urunKodu);
    if (!mounted) return;
    final deger = t.fiyatli
        ? 'Tutar: ${ParaUtils.formatla(t.etiketTutari!)}'
        : 'Ağırlık: ${t.miktarKg.toStringAsFixed(3).replaceAll('.', ',')} kg';
    final urunMetni = urun == null
        ? 'Ürün: BULUNAMADI — ürün kartının barkod alanına ${t.urunKodu} yazın'
        : 'Ürün: ${urun.urunAdi} (${urun.birimAdi}, ${ParaUtils.formatla(urun.indirimliFiyat)})'
              '${t.fiyatli && urun.indirimliFiyat > 0 ? '\nHesaplanan ağırlık: ${((t.gramHesapla(urun.indirimliFiyat) ?? 0) / 1000).toStringAsFixed(3).replaceAll('.', ',')} kg' : ''}';
    setState(
      () =>
          _etiketSonuc = 'Terazi ürün kodu: ${t.urunKodu}\n$deger\n$urunMetni',
    );
  }

  // ── Görünüm ──

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terazi Ayarları')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _etiketBolumu(),
              const SizedBox(height: 16),
              _canliBolumu(),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('terazi_kaydet'),
                onPressed: _kaydediliyor ? null : _kaydet,
                icon: const Icon(Icons.save_rounded),
                label: Text(_a.canliAcik ? 'Kaydet ve Bağlan' : 'Kaydet'),
              ),
              const SizedBox(height: 16),
              if (_servis.ayar.canliAcik) _durumBolumu(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kart(String baslik, IconData ikon, List<Widget> cocuklar) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(ikon, color: TsRenk.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  baslik,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...cocuklar,
        ],
      ),
    ),
  );

  Widget _aciklama(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      s,
      style: TextStyle(fontSize: 12, color: TsRenk.metinIkincil(context)),
    ),
  );

  Widget _alan(
    TextEditingController c,
    String etiket, {
    String? ipucu,
    bool sayi = false,
    bool ondalik = false,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: c,
      keyboardType: sayi || ondalik
          ? TextInputType.numberWithOptions(decimal: ondalik)
          : TextInputType.text,
      inputFormatters: sayi
          ? [FilteringTextInputFormatter.digitsOnly]
          : ondalik
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
          : null,
      decoration: InputDecoration(
        labelText: etiket,
        helperText: ipucu,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  );

  Widget _secim<T>(
    String etiket,
    T deger,
    List<T> secenekler,
    String Function(T) ad,
    ValueChanged<T> degisti, {
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      key: key,
      initialValue: deger,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: etiket,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        for (final s in secenekler)
          DropdownMenuItem(
            value: s,
            child: Text(ad(s), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) degisti(v);
      },
    ),
  );

  Widget _etiketBolumu() {
    final e = _a.etiket;
    final ornekKod = '123'.padLeft(e.kodHane, '0');
    final ornekDeger = (e.deger == EtiketDegerTuru.agirlik ? '450' : '4500')
        .padLeft(e.degerHane, '0');
    final ornek = '21 $ornekKod $ornekDeger C';
    return _kart('Etiketli Terazi (barkod)', Icons.qr_code_2_rounded, [
      _aciklama(
        'Terazinin bastığı etiketteki barkodun biçimi. Varsayılan Türkiye\'de en yaygın '
        'olanıdır: önek 20–29, 5 haneli ürün kodu, 5 haneli ağırlık (gram). Ürün kartının '
        'barkod alanına terazideki ürün kodu yazılır (ör. 00123 ya da 123).',
      ),
      _alan(
        _onekCtrl,
        'Önekler',
        ipucu: 'Ör. "20-29" ya da "27, 28, 29"',
        key: const ValueKey('terazi_onek'),
      ),
      _secim<int>(
        'Ürün kodu hanesi',
        e.kodHane,
        EtiketBarkodBicimi.izinliKodHaneleri,
        (h) => '$h hane (değer ${10 - h} hane)',
        (h) => setState(
          () => _a = _a.copyWith(
            etiket: EtiketBarkodBicimi(
              onekler: e.onekler,
              kodHane: h,
              deger: e.deger,
            ),
          ),
        ),
      ),
      _secim<EtiketDegerTuru>(
        'Etiketteki değer',
        e.deger,
        EtiketDegerTuru.values,
        (d) => d == EtiketDegerTuru.agirlik
            ? 'Ağırlık (gram)'
            : 'Fiyat (kuruş) — ağırlık ürün fiyatından hesaplanır',
        (d) => setState(
          () => _a = _a.copyWith(
            etiket: EtiketBarkodBicimi(
              onekler: e.onekler,
              kodHane: e.kodHane,
              deger: d,
            ),
          ),
        ),
      ),
      _aciklama(
        'Örnek: $ornek → ürün kodu $ornekKod, '
        '${e.deger == EtiketDegerTuru.agirlik ? 'ağırlık 0,450 kg' : 'tutar 45,00 TL'}',
      ),
      Row(
        children: [
          Expanded(
            child: _alan(
              _etiketDeneCtrl,
              'Etiket dene (barkodu okutun / yazın)',
              sayi: true,
              key: const ValueKey('terazi_etiket_dene'),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OutlinedButton(
              onPressed: _etiketDene,
              child: const Text('Çöz'),
            ),
          ),
        ],
      ),
      if (_etiketSonuc != null)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TsRenk.arkaplan(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: TsRenk.ayirac(context)),
          ),
          child: Text(_etiketSonuc!, style: const TextStyle(fontSize: 13)),
        ),
    ]);
  }

  Widget _canliBolumu() {
    final tur = _a.baglanti;
    final seri =
        tur == TeraziBaglantiTuru.seriPort || tur == TeraziBaglantiTuru.usb;
    final portSecenek = [
      ..._portlar,
      if (_a.port.isNotEmpty && !_portlar.any((p) => p.kimlik == _a.port))
        (kimlik: _a.port, ad: '${_a.port} (şu an takılı değil)'),
    ];
    return _kart('Canlı Terazi (kablolu)', Icons.scale_rounded, [
      _aciklama(
        'Terazi kasaya kabloyla bağlıysa ağırlık kg\'lı ürün penceresine kendiliğinden '
        'gelir; kasiyer yalnız SABİT ağırlığı onaylar. Terazi cevap vermezse kasa elle girişle '
        'çalışmaya devam eder.',
      ),
      _secim<TeraziBaglantiTuru>(
        'Bağlantı',
        tur,
        _turler,
        (t) => t.ad,
        (t) => setState(() => _a = _a.copyWith(baglanti: t)),
        key: const ValueKey('terazi_baglanti'),
      ),
      if (seri) ...[
        Row(
          children: [
            Expanded(
              child: portSecenek.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _portAraniyor
                            ? 'Portlar aranıyor…'
                            : tur == TeraziBaglantiTuru.usb
                            ? 'Takılı USB seri cihaz yok'
                            : 'Bu bilgisayarda COM portu yok — USB çeviricinin sürücüsü kurulu mu?',
                        style: const TextStyle(color: TsRenk.uyari),
                      ),
                    )
                  : _secim<String>(
                      'Port',
                      portSecenek.any((p) => p.kimlik == _a.port)
                          ? _a.port
                          : portSecenek.first.kimlik,
                      [for (final p in portSecenek) p.kimlik],
                      (k) => portSecenek.firstWhere((p) => p.kimlik == k).ad,
                      (k) => setState(() => _a = _a.copyWith(port: k)),
                      key: ValueKey('terazi_port_${portSecenek.length}'),
                    ),
            ),
            IconButton(
              tooltip: 'Portları yenile',
              onPressed: _portAraniyor ? null : _portlariYenile,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _secim<int>(
                'Hız (baud)',
                _a.baud,
                TeraziAyarlari.izinliBaudlar,
                (b) => '$b',
                (b) => setState(() => _a = _a.copyWith(baud: b)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _secim<int>(
                'Veri biti',
                _a.veriBiti,
                const [7, 8],
                (b) => '$b',
                (b) => setState(() => _a = _a.copyWith(veriBiti: b)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _secim<SeriParite>(
                'Eşlik (parite)',
                _a.parite,
                SeriParite.values,
                (p) => p.ad,
                (p) => setState(() => _a = _a.copyWith(parite: p)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _secim<int>(
                'Dur biti',
                _a.durBiti,
                const [1, 2],
                (b) => '$b',
                (b) => setState(() => _a = _a.copyWith(durBiti: b)),
              ),
            ),
          ],
        ),
      ],
      if (tur == TeraziBaglantiTuru.ag)
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _alan(
                _agAdresCtrl,
                'Terazi IP adresi',
                ipucu: 'Ör. 192.168.1.50',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: _alan(_agPortCtrl, 'Port', sayi: true)),
          ],
        ),
      if (_a.canliAcik) ...[
        _secim<TeraziProtokolu>(
          'Protokol (terazi markası)',
          _a.protokol,
          TeraziProtokolu.values,
          (p) => p.ad,
          (p) => setState(() => _a = _a.copyWith(protokol: p)),
        ),
        _secim<TeraziCalismaModu>(
          'Çalışma şekli',
          _a.mod,
          TeraziCalismaModu.values,
          (m) => m.ad,
          (m) => setState(() => _a = _a.copyWith(mod: m)),
        ),
        if (_a.mod == TeraziCalismaModu.sorgu)
          _alan(
            _sorguCtrl,
            'Sorgu aralığı (ms)',
            sayi: true,
            ipucu: '100–5000, önerilen 300',
          ),
        Row(
          children: [
            Expanded(
              child: _alan(
                _minCtrl,
                'En az tartım (kg)',
                ondalik: true,
                ipucu: 'Altı "terazi boş" sayılır',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _alan(_kapasiteCtrl, 'Kapasite (kg)', ondalik: true),
            ),
          ],
        ),
        _alan(
          _zamanCtrl,
          'Cevap bekleme süresi (ms)',
          sayi: true,
          ipucu: 'Bu süre veri gelmezse kasa elle girişe düşer (500–10000)',
        ),
        _aciklama(
          'Markanızın protokolü listede yoksa "Genel"i seçin ve kaydedin: aşağıdaki ham veri '
          'günlüğünde terazinin ne gönderdiği görünür.',
        ),
      ],
    ]);
  }

  Widget _durumBolumu() {
    return _kart('Canlı Durum', Icons.monitor_heart_outlined, [
      ValueListenableBuilder<TeraziAnlikDurum>(
        valueListenable: _servis.durum,
        builder: (context, d, _) {
          final t = d.tartim;
          final renk = !d.veriVar
              ? (d.baglanti == TeraziBaglantiDurumu.hata
                    ? TsRenk.hata
                    : TsRenk.notr)
              : t.kabulEdilebilir
              ? TsRenk.basarili
              : TsRenk.uyari;
          final baglantiMetni = switch (d.baglanti) {
            TeraziBaglantiDurumu.kapali => 'Kapalı',
            TeraziBaglantiDurumu.baglaniyor => 'Bağlanıyor…',
            TeraziBaglantiDurumu.bagli => 'Bağlı — veri geliyor',
            TeraziBaglantiDurumu.cevapYok => 'Bağlı değil / cevap yok',
            TeraziBaglantiDurumu.hata => 'Hata — 5 sn sonra yeniden denenecek',
          };
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.circle, size: 12, color: renk),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      baglantiMetni,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _servis.yenidenBaglan,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Yeniden bağlan'),
                  ),
                ],
              ),
              if (d.mesaj != null)
                Text(
                  d.mesaj!,
                  style: TextStyle(
                    fontSize: 12,
                    color: TsRenk.metinIkincil(context),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                d.veriVar && t.kg != null
                    ? '${t.kg!.toStringAsFixed(3).replaceAll('.', ',')} kg'
                    : '—',
                key: const ValueKey('terazi_canli_kg'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: renk,
                ),
              ),
              Text(
                !d.veriVar
                    ? ''
                    : (t.kabulEdilebilir
                          ? 'SABİT — kasaya alınabilir'
                          : (t.neden ?? '')),
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, color: renk),
              ),
            ],
          );
        },
      ),
      if (_servis.ayar.baglanti == TeraziBaglantiTuru.deneme) ...[
        const Divider(height: 24),
        _aciklama(
          'Deneme terazisi: kefeye ağırlık koyun; ~0,7 sn "oynuyor" sonra SABİT olur. '
          'Kasada kg\'lı bir ürün okutup akışı deneyin.',
        ),
        Row(
          children: [
            Expanded(
              child: _alan(
                _denemeKgCtrl,
                'Kefedeki ağırlık (kg)',
                ondalik: true,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton(
                onPressed: () {
                  final kg = ParaUtils.sayiCoz(_denemeKgCtrl.text);
                  if (kg != null) DenemeTerazisi.agirlikKoy(kg);
                },
                child: const Text('Koy'),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton(
                onPressed: () => DenemeTerazisi.agirlikKoy(0),
                child: const Text('Boşalt'),
              ),
            ),
          ],
        ),
      ],
      const Divider(height: 24),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Ham veri (terazinin gönderdiği)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: () => _servis.hamGunluk.value = const [],
            child: const Text('Temizle'),
          ),
        ],
      ),
      Container(
        height: 180,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: TsRenk.arkaplan(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: TsRenk.ayirac(context)),
        ),
        child: ValueListenableBuilder<List<String>>(
          valueListenable: _servis.hamGunluk,
          builder: (context, l, _) => l.isEmpty
              ? Center(
                  child: Text(
                    'Henüz veri yok',
                    style: TextStyle(color: TsRenk.metinIkincil(context)),
                  ),
                )
              : ListView.builder(
                  reverse: true,
                  itemCount: l.length,
                  itemBuilder: (_, i) => Text(
                    l[l.length - 1 - i],
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
        ),
      ),
    ]);
  }
}
