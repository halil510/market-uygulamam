// lib/servisler/terazi/baglanti/terazi_baglantisi.dart
//
// Canlı terazi bağlantısı — ortak arayüz. Her tür (COM, USB, TCP, deneme)
// ham baytları [veri] akışına yollar; protokol çözümü TeraziServisi'nde.
import 'dart:async';
import 'dart:io' show Platform;

import '../terazi_ayarlari.dart';
import 'deneme_terazisi.dart';
import 'tcp_baglanti.dart';
import 'usb_seri_baglanti.dart';
import 'windows_seri_port.dart';

abstract class TeraziBaglantisi {
  /// Gelen ham baytlar. Bağlantı koparsa akış HATA ile kapanır.
  Stream<List<int>> get veri;

  /// Kullanıcıya gösterilecek kısa ad (COM3, 192.168.1.50:4001…).
  String get ad;

  Future<void> ac();
  Future<void> yaz(List<int> baytlar);
  Future<void> kapat();
}

class TeraziBaglantiHatasi implements Exception {
  final String mesaj;
  TeraziBaglantiHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

/// Ayara göre bağlantı nesnesi. Bu platformda desteklenmeyen tür → hata.
TeraziBaglantisi teraziBaglantisiOlustur(TeraziAyarlari a) {
  switch (a.baglanti) {
    case TeraziBaglantiTuru.seriPort:
      if (!Platform.isWindows) {
        throw TeraziBaglantiHatasi(
          'Seri port (COM) yalnız Windows kasada kullanılır',
        );
      }
      return WindowsSeriPort(
        port: a.port,
        baud: a.baud,
        veriBiti: a.veriBiti,
        parite: a.parite.harf,
        durBiti: a.durBiti,
      );
    case TeraziBaglantiTuru.usb:
      if (!Platform.isAndroid) {
        throw TeraziBaglantiHatasi(
          'USB (OTG) bağlantısı yalnız Android cihazda kullanılır',
        );
      }
      return UsbSeriBaglanti(
        cihazId: a.port,
        baud: a.baud,
        veriBiti: a.veriBiti,
        parite: a.parite,
        durBiti: a.durBiti,
      );
    case TeraziBaglantiTuru.ag:
      return TcpBaglanti(adres: a.agAdres, port: a.agPort);
    case TeraziBaglantiTuru.deneme:
      return DenemeTerazisi(protokol: a.protokol, mod: a.mod);
    case TeraziBaglantiTuru.kapali:
      throw TeraziBaglantiHatasi('Canlı terazi kapalı');
  }
}
