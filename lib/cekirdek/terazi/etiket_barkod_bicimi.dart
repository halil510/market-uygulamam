// lib/cekirdek/terazi/etiket_barkod_bicimi.dart
//
// Etiketli terazinin bastığı EAN-13 barkodun biçimi — saf Dart.
//
//   ÖÖ  KKKKK  DDDDD  C        (13 hane)
//   │   │      │      └ kontrol hanesi
//   │   │      └ değer: ağırlık (gram) ya da fiyat (kuruş)
//   │   └ terazi ürün kodu (4, 5 ya da 6 hane)
//   └ önek (GS1: 20–29 mağaza içi)
//
// Varsayılan (önek 20–29, 5 haneli kod, ağırlık) uygulamanın her zamanki
// davranışıdır; terazi farklı basıyorsa Ayarlar → Terazi'den değiştirilir.

enum EtiketDegerTuru { agirlik, fiyat }

class EtiketBarkodBicimi {
  final Set<int> onekler;
  final int kodHane;
  final EtiketDegerTuru deger;

  const EtiketBarkodBicimi({
    required this.onekler,
    required this.kodHane,
    required this.deger,
  });

  static const varsayilan = EtiketBarkodBicimi(
    onekler: {20, 21, 22, 23, 24, 25, 26, 27, 28, 29},
    kodHane: 5,
    deger: EtiketDegerTuru.agirlik,
  );

  /// Uygulamanın kullandığı biçim. TeraziServisi açılışta ayardan doldurur;
  /// yüklenmemişse varsayılan (eski davranış).
  static EtiketBarkodBicimi aktif = varsayilan;

  static const izinliKodHaneleri = [4, 5, 6];

  /// Değer hanesi: 13 − 2 önek − kod − 1 kontrol.
  int get degerHane => 10 - kodHane;

  bool get gecerli =>
      onekler.isNotEmpty &&
      onekler.every((o) => o >= 20 && o <= 29) &&
      izinliKodHaneleri.contains(kodHane);

  /// "20-29", "27,28,29", "21 - 23, 28" → {..}. 20–29 dışı / hatalı → null.
  static Set<int>? oneklerCoz(String metin) {
    final sonuc = <int>{};
    final duz = metin.replaceAll(RegExp(r'\s*[-–]\s*'), '-');
    for (final parca in duz.split(RegExp(r'[,;\s]+'))) {
      final p = parca.trim();
      if (p.isEmpty) continue;
      final aralik = RegExp(r'^(\d{2})-(\d{2})$').firstMatch(p);
      if (aralik != null) {
        final a = int.parse(aralik.group(1)!), b = int.parse(aralik.group(2)!);
        if (a > b) return null;
        for (var i = a; i <= b; i++) {
          sonuc.add(i);
        }
      } else if (RegExp(r'^\d{2}$').hasMatch(p)) {
        sonuc.add(int.parse(p));
      } else {
        return null;
      }
    }
    if (sonuc.isEmpty || sonuc.any((o) => o < 20 || o > 29)) return null;
    return sonuc;
  }

  /// {20..29} → "20-29"; {21,27,28,29} → "21, 27-29".
  String get onekMetni {
    final l = onekler.toList()..sort();
    final parcalar = <String>[];
    var i = 0;
    while (i < l.length) {
      var j = i;
      while (j + 1 < l.length && l[j + 1] == l[j] + 1) {
        j++;
      }
      parcalar.add(j == i ? '${l[i]}' : '${l[i]}-${l[j]}');
      i = j + 1;
    }
    return parcalar.join(', ');
  }

  Map<String, dynamic> toJson() => {
    'onekler': onekler.toList()..sort(),
    'kodHane': kodHane,
    'deger': deger.name,
  };

  /// Bozuk / eksik kayıtta varsayılan döner (eski davranış).
  static EtiketBarkodBicimi fromJson(Object? j) {
    if (j is! Map) return varsayilan;
    try {
      final b = EtiketBarkodBicimi(
        onekler: ((j['onekler'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toSet(),
        kodHane: (j['kodHane'] as num?)?.toInt() ?? 5,
        deger:
            EtiketDegerTuru.values
                .where((e) => e.name == j['deger'])
                .firstOrNull ??
            EtiketDegerTuru.agirlik,
      );
      return b.gecerli ? b : varsayilan;
    } catch (_) {
      return varsayilan;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is EtiketBarkodBicimi &&
      other.kodHane == kodHane &&
      other.deger == deger &&
      other.onekler.length == onekler.length &&
      other.onekler.containsAll(onekler);

  @override
  int get hashCode =>
      Object.hash(kodHane, deger, Object.hashAllUnordered(onekler));
}
