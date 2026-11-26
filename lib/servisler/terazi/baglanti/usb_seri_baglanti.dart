// lib/servisler/terazi/baglanti/usb_seri_baglanti.dart
//
// Android USB (OTG) seri bağlantı — projede yazıcı için zaten kullanılan
// usb_serial paketi (CDC, CH34x, CP210x, FTDI, PL2303 çeviriciler).
//
// Cihaz kimliği "vid:pid" (onaltılık) saklanır: Android'in deviceId'si
// kablo her takıldığında değişir, vid:pid değişmez.
import 'dart:async';
import 'dart:typed_data';

import 'package:usb_serial/usb_serial.dart';

import '../terazi_ayarlari.dart';
import 'terazi_baglantisi.dart';

class UsbCihazBilgisi {
  final String kimlik; // "1a86:7523"
  final String ad;
  const UsbCihazBilgisi(this.kimlik, this.ad);
}

String usbKimlik(int? vid, int? pid) =>
    '${(vid ?? 0).toRadixString(16).padLeft(4, '0')}:${(pid ?? 0).toRadixString(16).padLeft(4, '0')}';

/// Takılı USB seri cihazlar. Hata → boş.
Future<List<UsbCihazBilgisi>> usbSeriCihazlari() async {
  try {
    final l = await UsbSerial.listDevices();
    return [
      for (final c in l)
        () {
          final kimlik = usbKimlik(c.vid, c.pid);
          final ad = [c.manufacturerName, c.productName]
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .join(' ');
          return UsbCihazBilgisi(
            kimlik,
            ad.isEmpty ? 'USB cihaz ($kimlik)' : '$ad ($kimlik)',
          );
        }(),
    ];
  } catch (_) {
    return const [];
  }
}

class UsbSeriBaglanti implements TeraziBaglantisi {
  final String cihazId;
  final int baud, veriBiti, durBiti;
  final SeriParite parite;

  UsbSeriBaglanti({
    required this.cihazId,
    required this.baud,
    required this.veriBiti,
    required this.parite,
    required this.durBiti,
  });

  UsbPort? _port;
  StreamSubscription<Uint8List>? _abone;
  final _akis = StreamController<List<int>>.broadcast();

  @override
  String get ad => 'USB $cihazId';

  @override
  Stream<List<int>> get veri => _akis.stream;

  @override
  Future<void> ac() async {
    final cihazlar = await UsbSerial.listDevices();
    final cihaz = cihazlar
        .where((c) => usbKimlik(c.vid, c.pid) == cihazId)
        .firstOrNull;
    if (cihaz == null) {
      throw TeraziBaglantiHatasi(
        'USB terazi bulunamadı — kablo / OTG takılı mı?',
      );
    }
    final port = await cihaz.create();
    if (port == null || !await port.open()) {
      throw TeraziBaglantiHatasi('USB terazi açılamadı — izin verildi mi?');
    }
    await port.setDTR(true);
    await port.setRTS(true);
    await port.setPortParameters(
      baud,
      veriBiti == 7 ? UsbPort.DATABITS_7 : UsbPort.DATABITS_8,
      durBiti == 2 ? UsbPort.STOPBITS_2 : UsbPort.STOPBITS_1,
      switch (parite) {
        SeriParite.yok => UsbPort.PARITY_NONE,
        SeriParite.cift => UsbPort.PARITY_EVEN,
        SeriParite.tek => UsbPort.PARITY_ODD,
      },
    );
    _port = port;
    _abone = port.inputStream?.listen(
      (d) {
        if (!_akis.isClosed) _akis.add(List<int>.from(d));
      },
      onError: (Object e) {
        if (!_akis.isClosed) {
          _akis.addError(TeraziBaglantiHatasi('USB bağlantısı koptu: $e'));
        }
      },
      onDone: () {
        if (!_akis.isClosed) {
          _akis.addError(TeraziBaglantiHatasi('USB terazi çıkarıldı'));
        }
      },
    );
  }

  @override
  Future<void> yaz(List<int> baytlar) async {
    final p = _port;
    if (p == null || baytlar.isEmpty) return;
    await p.write(Uint8List.fromList(baytlar));
  }

  @override
  Future<void> kapat() async {
    await _abone?.cancel();
    _abone = null;
    try {
      await _port?.close();
    } catch (_) {
      /* zaten kapalı */
    }
    _port = null;
    if (!_akis.isClosed) await _akis.close();
  }
}
