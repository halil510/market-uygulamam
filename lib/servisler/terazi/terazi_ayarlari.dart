// lib/servisler/terazi/terazi_ayarlari.dart
//
// Terazi ayarları — CİHAZA ÖZEL (terazi o kasaya takılıdır), SharedPreferences
// içinde tek JSON. Veritabanı tablosu YOK → senkron / Supabase etkilenmez.
//
// İki bölüm:
//  • etiket : etiketli terazinin barkod biçimi (EtiketBarkodBicimi)
//  • canlı  : kabloyla bağlı terazi (bağlantı, port, protokol, sınırlar)
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../cekirdek/terazi/etiket_barkod_bicimi.dart';
import '../../cekirdek/terazi/terazi_protokolleri.dart';

enum TeraziBaglantiTuru { kapali, seriPort, usb, ag, deneme }

extension TeraziBaglantiTuruAd on TeraziBaglantiTuru {
  String get ad => switch (this) {
    TeraziBaglantiTuru.kapali => 'Kapalı (canlı terazi yok)',
    TeraziBaglantiTuru.seriPort => 'Seri port (COM) — Windows',
    TeraziBaglantiTuru.usb => 'USB (OTG) — Android',
    TeraziBaglantiTuru.ag => 'Ağ (Ethernet / Wi-Fi, TCP)',
    TeraziBaglantiTuru.deneme => 'Deneme terazisi (cihazsız)',
  };
}

enum TeraziCalismaModu { surekli, sorgu }

extension TeraziCalismaModuAd on TeraziCalismaModu {
  String get ad => switch (this) {
    TeraziCalismaModu.surekli => 'Sürekli gönderim (terazi kendisi yollar)',
    TeraziCalismaModu.sorgu => 'Sorgu–cevap (uygulama ister)',
  };
}

enum SeriParite { yok, cift, tek }

extension SeriPariteAd on SeriParite {
  String get ad => switch (this) {
    SeriParite.yok => 'Yok (N)',
    SeriParite.cift => 'Çift (E)',
    SeriParite.tek => 'Tek (O)',
  };

  /// Windows BuildCommDCB harfi.
  String get harf => switch (this) {
    SeriParite.yok => 'N',
    SeriParite.cift => 'E',
    SeriParite.tek => 'O',
  };
}

class TeraziAyarlari {
  // ── Etiketli terazi ──
  final EtiketBarkodBicimi etiket;

  // ── Canlı terazi ──
  final TeraziBaglantiTuru baglanti;
  final String port; // COM3 (Windows) / USB cihaz kimliği (Android)
  final int baud;
  final int veriBiti;
  final SeriParite parite;
  final int durBiti;
  final String agAdres;
  final int agPort;
  final TeraziProtokolu protokol;
  final TeraziCalismaModu mod;
  final int sorguAraligiMs;
  final double minKg;
  final double kapasiteKg;

  /// Bu süre veri gelmezse "cevap yok" → kasa elle girişe düşer.
  final int zamanAsimiMs;

  const TeraziAyarlari({
    this.etiket = EtiketBarkodBicimi.varsayilan,
    this.baglanti = TeraziBaglantiTuru.kapali,
    this.port = '',
    this.baud = 9600,
    this.veriBiti = 8,
    this.parite = SeriParite.yok,
    this.durBiti = 1,
    this.agAdres = '',
    this.agPort = 4001,
    this.protokol = TeraziProtokolu.genel,
    this.mod = TeraziCalismaModu.surekli,
    this.sorguAraligiMs = 300,
    this.minKg = 0.020,
    this.kapasiteKg = 30.0,
    this.zamanAsimiMs = 2000,
  });

  static const izinliBaudlar = [
    1200,
    2400,
    4800,
    9600,
    19200,
    38400,
    57600,
    115200,
  ];

  bool get canliAcik => baglanti != TeraziBaglantiTuru.kapali;

  /// Kayıt öncesi denetim; hata metni ya da null.
  String? denetle() {
    if (!etiket.gecerli) return 'Etiket barkod biçimi geçersiz';
    switch (baglanti) {
      case TeraziBaglantiTuru.seriPort:
      case TeraziBaglantiTuru.usb:
        if (port.trim().isEmpty) return 'Port seçin';
      case TeraziBaglantiTuru.ag:
        if (agAdres.trim().isEmpty) return 'Terazinin IP adresini yazın';
        if (agPort <= 0 || agPort > 65535) return 'Ağ portu 1–65535 olmalı';
      case TeraziBaglantiTuru.kapali:
      case TeraziBaglantiTuru.deneme:
        break;
    }
    if (!izinliBaudlar.contains(baud)) return 'Geçersiz hız (baud)';
    if (veriBiti != 7 && veriBiti != 8) return 'Veri biti 7 ya da 8 olmalı';
    if (durBiti != 1 && durBiti != 2) return 'Dur biti 1 ya da 2 olmalı';
    if (minKg < 0.001 || minKg > 5) return 'En az tartım 0,001–5 kg olmalı';
    if (kapasiteKg <= minKg || kapasiteKg > 1000) {
      return 'Kapasite en az tartımdan büyük, en çok 1000 kg olmalı';
    }
    if (sorguAraligiMs < 100 || sorguAraligiMs > 5000) {
      return 'Sorgu aralığı 100–5000 ms olmalı';
    }
    if (zamanAsimiMs < 500 || zamanAsimiMs > 10000) {
      return 'Zaman aşımı 500–10000 ms olmalı';
    }
    return null;
  }

  TeraziAyarlari copyWith({
    EtiketBarkodBicimi? etiket,
    TeraziBaglantiTuru? baglanti,
    String? port,
    int? baud,
    int? veriBiti,
    SeriParite? parite,
    int? durBiti,
    String? agAdres,
    int? agPort,
    TeraziProtokolu? protokol,
    TeraziCalismaModu? mod,
    int? sorguAraligiMs,
    double? minKg,
    double? kapasiteKg,
    int? zamanAsimiMs,
  }) => TeraziAyarlari(
    etiket: etiket ?? this.etiket,
    baglanti: baglanti ?? this.baglanti,
    port: port ?? this.port,
    baud: baud ?? this.baud,
    veriBiti: veriBiti ?? this.veriBiti,
    parite: parite ?? this.parite,
    durBiti: durBiti ?? this.durBiti,
    agAdres: agAdres ?? this.agAdres,
    agPort: agPort ?? this.agPort,
    protokol: protokol ?? this.protokol,
    mod: mod ?? this.mod,
    sorguAraligiMs: sorguAraligiMs ?? this.sorguAraligiMs,
    minKg: minKg ?? this.minKg,
    kapasiteKg: kapasiteKg ?? this.kapasiteKg,
    zamanAsimiMs: zamanAsimiMs ?? this.zamanAsimiMs,
  );

  Map<String, dynamic> toJson() => {
    'etiket': etiket.toJson(),
    'baglanti': baglanti.name,
    'port': port,
    'baud': baud,
    'veriBiti': veriBiti,
    'parite': parite.name,
    'durBiti': durBiti,
    'agAdres': agAdres,
    'agPort': agPort,
    'protokol': protokol.name,
    'mod': mod.name,
    'sorguAraligiMs': sorguAraligiMs,
    'minKg': minKg,
    'kapasiteKg': kapasiteKg,
    'zamanAsimiMs': zamanAsimiMs,
  };

  static T _enum<T extends Enum>(List<T> d, Object? ad, T vars) =>
      d.where((e) => e.name == ad).firstOrNull ?? vars;

  /// Bozuk / eksik alan varsayılana düşer; sonuç denetimden geçmezse
  /// canlı terazi KAPALI açılır (yanlış ayarla kasa bağlanmaya uğraşmasın).
  static TeraziAyarlari fromJson(Object? j) {
    if (j is! Map) return const TeraziAyarlari();
    const v = TeraziAyarlari();
    int i(String k, int d) => (j[k] is num) ? (j[k] as num).toInt() : d;
    double f(String k, double d) =>
        (j[k] is num) ? (j[k] as num).toDouble() : d;
    String s(String k, String d) => (j[k] is String) ? j[k] as String : d;
    final a = TeraziAyarlari(
      etiket: EtiketBarkodBicimi.fromJson(j['etiket']),
      baglanti: _enum(TeraziBaglantiTuru.values, j['baglanti'], v.baglanti),
      port: s('port', v.port),
      baud: i('baud', v.baud),
      veriBiti: i('veriBiti', v.veriBiti),
      parite: _enum(SeriParite.values, j['parite'], v.parite),
      durBiti: i('durBiti', v.durBiti),
      agAdres: s('agAdres', v.agAdres),
      agPort: i('agPort', v.agPort),
      protokol: _enum(TeraziProtokolu.values, j['protokol'], v.protokol),
      mod: _enum(TeraziCalismaModu.values, j['mod'], v.mod),
      sorguAraligiMs: i('sorguAraligiMs', v.sorguAraligiMs),
      minKg: f('minKg', v.minKg),
      kapasiteKg: f('kapasiteKg', v.kapasiteKg),
      zamanAsimiMs: i('zamanAsimiMs', v.zamanAsimiMs),
    );
    return a.denetle() == null
        ? a
        : a.copyWith(baglanti: TeraziBaglantiTuru.kapali);
  }
}

/// SharedPreferences okuma/yazma.
class TeraziAyarDeposu {
  static const anahtar = 'terazi_ayarlari_v1';

  static Future<TeraziAyarlari> yukle() async {
    final p = await SharedPreferences.getInstance();
    final ham = p.getString(anahtar);
    if (ham == null || ham.isEmpty) return const TeraziAyarlari();
    try {
      return TeraziAyarlari.fromJson(jsonDecode(ham));
    } catch (_) {
      return const TeraziAyarlari();
    }
  }

  static Future<void> kaydet(TeraziAyarlari a) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(anahtar, jsonEncode(a.toJson()));
  }
}
