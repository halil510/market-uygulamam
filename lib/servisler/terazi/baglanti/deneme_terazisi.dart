// lib/servisler/terazi/baglanti/deneme_terazisi.dart
//
// Cihazsız DENEME terazisi: gerçek terazi gibi seçili protokolde çerçeve
// üretir. Ayarlar → Terazi ekranında ağırlık verilir; kasadaki canlı
// tartım akışı terazi alınmadan baştan sona denenebilir. Testler de bunu
// kullanır.
//
// Ağırlık değişince [oynamaSuresi] boyunca "oynuyor" (US / Toledo durum
// çerçevesi, genel profilde titreyen değer), sonra SABİT gönderir.
import 'dart:async';
import 'dart:convert' show latin1;
import 'dart:math';

import '../../../cekirdek/terazi/terazi_protokolleri.dart';
import '../terazi_ayarlari.dart';
import 'terazi_baglantisi.dart';

class DenemeTerazisi implements TeraziBaglantisi {
  final TeraziProtokolu protokol;
  final TeraziCalismaModu mod;

  /// Sürekli modda çerçeve aralığı.
  final Duration aralik;

  DenemeTerazisi({
    required this.protokol,
    required this.mod,
    this.aralik = const Duration(milliseconds: 150),
  });

  // Tüm deneme terazileri aynı "kefe"yi paylaşır (ayar ekranı yazar,
  // servis okur).
  static double _kg = 0;
  static DateTime _degisim = DateTime.fromMillisecondsSinceEpoch(0);
  static Duration oynamaSuresi = const Duration(milliseconds: 700);

  /// Kefeye ağırlık koy (0 = boşalt).
  static void agirlikKoy(double kg) {
    _kg = kg;
    _degisim = DateTime.now();
  }

  static double get agirlik => _kg;

  static bool get oynuyor => DateTime.now().difference(_degisim) < oynamaSuresi;

  final _akis = StreamController<List<int>>.broadcast();
  final _rnd = Random();
  Timer? _zamanlayici;

  @override
  String get ad => 'Deneme terazisi';

  @override
  Stream<List<int>> get veri => _akis.stream;

  @override
  Future<void> ac() async {
    if (mod == TeraziCalismaModu.surekli) {
      _zamanlayici = Timer.periodic(aralik, (_) => _yolla(_cerceve()));
    }
  }

  @override
  Future<void> yaz(List<int> baytlar) async {
    if (mod != TeraziCalismaModu.sorgu) return;
    for (final b in baytlar) {
      if (protokol == TeraziProtokolu.cas) {
        if (b == 0x05) _yolla(const [0x06]); // ENQ → ACK
        if (b == 0x11) _yolla(_cerceve()); // DC1 → veri
      } else if (b == 0x57) {
        _yolla(_cerceve()); // "W"
      }
    }
  }

  void _yolla(List<int> d) {
    if (_akis.isClosed) return;
    // Gerçek cihaz gibi parça parça gelsin (tampon birleştirmesi de sınanır).
    final yarim = d.length ~/ 2;
    if (yarim > 0) {
      _akis.add(d.sublist(0, yarim));
      _akis.add(d.sublist(yarim));
    } else {
      _akis.add(d);
    }
  }

  List<int> _cerceve() {
    final oynuyor = DenemeTerazisi.oynuyor;
    var kg = _kg;
    if (oynuyor && kg > 0) kg += (_rnd.nextDouble() - 0.5) * 0.04;
    final mutlak = kg.abs().toStringAsFixed(3);
    switch (protokol) {
      case TeraziProtokolu.cas:
        return latin1.encode(
          '${oynuyor ? 'US' : 'ST'},GS,${kg < 0 ? '-' : '+'}${mutlak.padLeft(7)}kg\r\n',
        );
      case TeraziProtokolu.toledo8217:
        if (oynuyor) {
          return const [0x02, 0x3F, 0x21, 0x0D]; // STX ? (hareket) CR
        }
        return [0x02, ...latin1.encode(mutlak.padLeft(6, '0')), 0x0D];
      case TeraziProtokolu.genel:
        return latin1.encode(
          '${kg < 0 ? '-' : ' '}${mutlak.padLeft(7)} kg\r\n',
        );
    }
  }

  @override
  Future<void> kapat() async {
    _zamanlayici?.cancel();
    _zamanlayici = null;
    if (!_akis.isClosed) await _akis.close();
  }
}
