// lib/servisler/terazi/baglanti/tcp_baglanti.dart
//
// Ağ (Ethernet / Wi-Fi) terazisi ya da seri→Ethernet çevirici: TCP soket.
import 'dart:async';
import 'dart:io';

import 'terazi_baglantisi.dart';

class TcpBaglanti implements TeraziBaglantisi {
  final String adres;
  final int port;

  TcpBaglanti({required this.adres, required this.port});

  Socket? _soket;
  StreamSubscription<List<int>>? _abone;
  final _akis = StreamController<List<int>>.broadcast();

  @override
  String get ad => '${adres.trim()}:$port';

  @override
  Stream<List<int>> get veri => _akis.stream;

  @override
  Future<void> ac() async {
    try {
      _soket = await Socket.connect(
        adres.trim(),
        port,
        timeout: const Duration(seconds: 4),
      );
    } on SocketException catch (e) {
      throw TeraziBaglantiHatasi(
        '$ad bağlanamadı — terazi açık ve aynı ağda mı? (${e.osError?.message ?? e.message})',
      );
    }
    _soket!.setOption(SocketOption.tcpNoDelay, true);
    _abone = _soket!.listen(
      (d) {
        if (!_akis.isClosed) _akis.add(d);
      },
      onError: (Object e) {
        if (!_akis.isClosed) {
          _akis.addError(TeraziBaglantiHatasi('$ad bağlantısı koptu: $e'));
        }
      },
      onDone: () {
        if (!_akis.isClosed) {
          _akis.addError(TeraziBaglantiHatasi('$ad bağlantıyı kapattı'));
        }
      },
    );
  }

  @override
  Future<void> yaz(List<int> baytlar) async {
    final s = _soket;
    if (s == null || baytlar.isEmpty) return;
    s.add(baytlar);
    await s.flush();
  }

  @override
  Future<void> kapat() async {
    await _abone?.cancel();
    _abone = null;
    try {
      await _soket?.close();
    } catch (_) {
      /* zaten kapalı */
    }
    _soket?.destroy();
    _soket = null;
    if (!_akis.isClosed) await _akis.close();
  }
}
