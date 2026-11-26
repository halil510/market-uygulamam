// lib/servisler/terazi/baglanti/windows_seri_port.dart
//
// Windows seri port (COM) — kernel32 üzerinden kendi FFI tanımlarımızla
// (windows_etiket_yazici.dart ile aynı yaklaşım). Yeni bir yerel eklenti
// GEREKMEZ → Android / Windows derlemesi etkilenmez.
//
// RS-232 kablosu ya da USB→RS-232 çevirici (sanal COM) ile çalışır.
// Okuma "hemen dön" zaman aşımlarıyla yapılır (ReadIntervalTimeout =
// MAXDWORD): ReadFile beklemez, o an gelmiş baytları döndürür; 40 ms'de
// bir yoklanır. Kablo çekilirse ReadFile hata verir → akış hatayla kapanır,
// TeraziServisi yeniden bağlanmayı dener.
import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Process;

import 'package:ffi/ffi.dart';

import 'terazi_baglantisi.dart';

final _k32 = DynamicLibrary.open('kernel32.dll');

final _createFile = _k32
    .lookupFunction<
      IntPtr Function(
        Pointer<Utf16>,
        Uint32,
        Uint32,
        Pointer<Void>,
        Uint32,
        Uint32,
        IntPtr,
      ),
      int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
    >('CreateFileW');
final _getCommState = _k32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint8>),
      int Function(int, Pointer<Uint8>)
    >('GetCommState');
final _buildCommDcb = _k32
    .lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Uint8>),
      int Function(Pointer<Utf16>, Pointer<Uint8>)
    >('BuildCommDCBW');
final _setCommState = _k32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint8>),
      int Function(int, Pointer<Uint8>)
    >('SetCommState');
final _setCommTimeouts = _k32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)
    >('SetCommTimeouts');
final _readFile = _k32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('ReadFile');
final _writeFile = _k32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('WriteFile');
final _purgeComm = _k32
    .lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
      'PurgeComm',
    );
final _closeHandle = _k32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final _getLastError = _k32.lookupFunction<Uint32 Function(), int Function()>(
  'GetLastError',
);

const _genericRead = 0x80000000, _genericWrite = 0x40000000, _openExisting = 3;
const _invalidHandle = -1;
const _dcbBoyut = 28; // sizeof(DCB)
const _purgeRx = 0x0008, _purgeTx = 0x0004;

class WindowsSeriPort implements TeraziBaglantisi {
  final String port;
  final int baud, veriBiti, durBiti;
  final String parite; // N / E / O

  WindowsSeriPort({
    required this.port,
    required this.baud,
    required this.veriBiti,
    required this.parite,
    required this.durBiti,
  });

  int _h = _invalidHandle;
  Timer? _yoklama;
  Pointer<Uint8>? _tampon;
  Pointer<Uint32>? _okunan;
  final _akis = StreamController<List<int>>.broadcast();

  @override
  String get ad => port.toUpperCase();

  @override
  Stream<List<int>> get veri => _akis.stream;

  @override
  Future<void> ac() async {
    final yol = '\\\\.\\${port.trim().toUpperCase()}'.toNativeUtf16();
    try {
      _h = _createFile(
        yol,
        _genericRead | _genericWrite,
        0,
        nullptr,
        _openExisting,
        0,
        0,
      );
    } finally {
      calloc.free(yol);
    }
    if (_h == _invalidHandle || _h == 0) {
      final e = _getLastError();
      _h = _invalidHandle;
      throw TeraziBaglantiHatasi(switch (e) {
        2 || 3 => '$ad bulunamadı — kablo takılı mı, port adı doğru mu?',
        5 =>
          '$ad başka bir program tarafından kullanılıyor (terazinin kendi programı açık olabilir)',
        _ => '$ad açılamadı (Windows hata $e)',
      });
    }
    final dcb = calloc<Uint8>(_dcbBoyut);
    final tanim =
        ('baud=$baud parity=$parite data=$veriBiti stop=$durBiti '
                'to=off xon=off odsr=off octs=off dtr=on rts=on idsr=off')
            .toNativeUtf16();
    final zaman = calloc<Uint32>(5);
    try {
      dcb.cast<Uint32>().value = _dcbBoyut; // DCBlength
      if (_getCommState(_h, dcb) == 0 ||
          _buildCommDcb(tanim, dcb) == 0 ||
          _setCommState(_h, dcb) == 0) {
        throw TeraziBaglantiHatasi(
          '$ad ayarlanamadı (hız $baud, $veriBiti-$parite-$durBiti) — ayarları kontrol edin',
        );
      }
      // ReadIntervalTimeout = MAXDWORD, diğer okuma = 0 → ReadFile beklemez.
      zaman[0] = 0xFFFFFFFF;
      zaman[1] = 0;
      zaman[2] = 0;
      zaman[3] = 0;
      zaman[4] = 500; // yazma en fazla 500 ms
      if (_setCommTimeouts(_h, zaman) == 0) {
        throw TeraziBaglantiHatasi('$ad zaman aşımı ayarlanamadı');
      }
      _purgeComm(_h, _purgeRx | _purgeTx);
    } catch (_) {
      _closeHandle(_h);
      _h = _invalidHandle;
      rethrow;
    } finally {
      calloc.free(dcb);
      calloc.free(tanim);
      calloc.free(zaman);
    }
    _tampon = calloc<Uint8>(512);
    _okunan = calloc<Uint32>();
    _yoklama = Timer.periodic(const Duration(milliseconds: 40), (_) => _oku());
  }

  void _oku() {
    if (_h == _invalidHandle) return;
    final t = _tampon!, n = _okunan!;
    for (var tur = 0; tur < 8; tur++) {
      n.value = 0;
      if (_readFile(_h, t, 512, n, nullptr) == 0) {
        final e = _getLastError();
        _kapatIc();
        if (!_akis.isClosed) {
          _akis.addError(
            TeraziBaglantiHatasi('$ad bağlantısı koptu (Windows hata $e)'),
          );
        }
        return;
      }
      final adet = n.value;
      if (adet == 0) return;
      if (!_akis.isClosed) _akis.add(List<int>.from(t.asTypedList(adet)));
      if (adet < 512) return;
    }
  }

  @override
  Future<void> yaz(List<int> baytlar) async {
    if (_h == _invalidHandle || baytlar.isEmpty) return;
    final p = calloc<Uint8>(baytlar.length);
    final yazilan = calloc<Uint32>();
    try {
      p.asTypedList(baytlar.length).setAll(0, baytlar);
      if (_writeFile(_h, p, baytlar.length, yazilan, nullptr) == 0) {
        throw TeraziBaglantiHatasi('$ad: teraziye komut yazılamadı');
      }
    } finally {
      calloc.free(p);
      calloc.free(yazilan);
    }
  }

  void _kapatIc() {
    _yoklama?.cancel();
    _yoklama = null;
    if (_h != _invalidHandle) {
      _closeHandle(_h);
      _h = _invalidHandle;
    }
    if (_tampon != null) calloc.free(_tampon!);
    if (_okunan != null) calloc.free(_okunan!);
    _tampon = null;
    _okunan = null;
  }

  @override
  Future<void> kapat() async {
    _kapatIc();
    if (!_akis.isClosed) await _akis.close();
  }
}

/// `reg query HKLM\HARDWARE\DEVICEMAP\SERIALCOMM` çıktısından COM adları.
/// Saf, testli. Örnek satır: "    \Device\Silabser0    REG_SZ    COM3".
List<String> comPortlariniCoz(String cikti) {
  final sonuc = <String>{};
  for (final m in RegExp(
    r'REG_SZ\s+(COM\d+)',
    caseSensitive: false,
  ).allMatches(cikti)) {
    sonuc.add(m.group(1)!.toUpperCase());
  }
  final l = sonuc.toList()
    ..sort(
      (a, b) => int.parse(a.substring(3)).compareTo(int.parse(b.substring(3))),
    );
  return l;
}

/// Bu bilgisayardaki COM portları (takılı USB çeviriciler dahil). Hata → boş.
Future<List<String>> windowsComPortlari() async {
  try {
    final r = await Process.run('reg', [
      r'query',
      r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM',
    ]);
    if (r.exitCode != 0) return const [];
    return comPortlariniCoz(r.stdout.toString());
  } catch (_) {
    return const [];
  }
}
