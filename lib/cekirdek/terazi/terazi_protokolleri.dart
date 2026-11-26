// lib/cekirdek/terazi/terazi_protokolleri.dart
//
// Canlı terazi protokol çözücüleri — saf Dart, cihaz olmadan test edilir.
//
// Teraziler iki biçimde konuşur:
//  • SÜREKLİ: terazi saniyede birkaç çerçeve yollar.
//  • SORGU: uygulama komut yollar (Toledo "W", CAS ENQ), terazi cevaplar.
//
// Çerçeveler CR / LF / ETX ile biter, STX ile başlayabilir. Bayt akışı
// parça parça gelebilir (USB/COM "1.2" + "50kg\r") → tampon birleştirir.
//
// Profiller:
//  • genel      : çerçevedeki sayı + birim (kg / g). "ST"/"US" varsa sabitlik
//                 ondan, yoksa TartimDegerlendirici art arda okumaya bakar.
//                 Bilinmeyen terazilerin çoğu bununla okunur.
//  • cas        : CAS (PD-II, ER, AP…) "ST,GS,+  1.250kg" / "US,…" / "OL,…".
//                 Sorgu modunda ENQ(05) → terazi ACK(06) → DC1(11) → çerçeve.
//  • toledo8217 : Mettler Toledo 8217 ve uyumluları. "W" → STX 01.250 CR
//                 (yalnız sabitken ağırlık döner); oynuyorsa STX ? durum CR
//                 (bit0 hareket, bit1 aşırı yük, bit2 sıfırın altı).
import 'dart:convert' show latin1;

import 'terazi_okuma.dart';

enum TeraziProtokolu { genel, cas, toledo8217 }

extension TeraziProtokoluAd on TeraziProtokolu {
  String get ad => switch (this) {
    TeraziProtokolu.genel => 'Genel (sayı + kg)',
    TeraziProtokolu.cas => 'CAS uyumlu',
    TeraziProtokolu.toledo8217 => 'Mettler Toledo 8217 uyumlu',
  };

  /// Sorgu modunda periyodik yollanan komut.
  List<int> get sorguKomutu => switch (this) {
    TeraziProtokolu.genel => const [
      0x57,
      0x0D,
    ], // "W\r" — çoğu terazi kabul eder
    TeraziProtokolu.cas => const [0x05], // ENQ
    TeraziProtokolu.toledo8217 => const [0x57], // "W"
  };
}

class CozumSonucu {
  final List<TartimOkuma> okumalar;

  /// Terazinin beklediği cevap baytları (CAS: ACK gelince DC1).
  final List<int> gonderilecek;

  const CozumSonucu(this.okumalar, this.gonderilecek);
}

const int _stx = 0x02,
    _etx = 0x03,
    _ack = 0x06,
    _dc1 = 0x11,
    _cr = 0x0D,
    _lf = 0x0A;

/// Gelen baytları çerçevelere ayırır, seçili protokolle çözer.
class TeraziCozucu {
  final TeraziProtokolu protokol;
  final List<int> _tampon = [];

  /// Sonu gelmeyen çöp birikmesin: bu uzunluğu aşan tampon atılır.
  static const int azamiCerceve = 128;

  TeraziCozucu(this.protokol);

  void sifirla() => _tampon.clear();

  CozumSonucu besle(List<int> baytlar) {
    final okumalar = <TartimOkuma>[];
    final gonder = <int>[];
    for (final b in baytlar) {
      if (protokol == TeraziProtokolu.cas && b == _ack) {
        gonder.add(_dc1); // CAS el sıkışması: ACK → DC1 (veriyi iste)
        continue;
      }
      if (b == _stx) {
        _tampon.clear(); // yeni çerçeve başlıyor
        continue;
      }
      if (b == _cr || b == _lf || b == _etx) {
        if (_tampon.isNotEmpty) {
          final o = cerceveCoz(protokol, List<int>.from(_tampon));
          if (o != null) okumalar.add(o);
          _tampon.clear();
        }
        continue;
      }
      _tampon.add(b);
      if (_tampon.length > azamiCerceve) _tampon.clear();
    }
    return CozumSonucu(okumalar, gonder);
  }

  /// Tek çerçeveyi (STX/CR olmadan) çözer. Çözülemezse null.
  static TartimOkuma? cerceveCoz(TeraziProtokolu p, List<int> cerceve) {
    if (cerceve.isEmpty) return null;
    if (p == TeraziProtokolu.toledo8217) {
      final t = _toledoDurum(cerceve);
      if (t != null) return t;
      // 8217 ağırlığı YALNIZ sabitken döndürür.
      final o = metinCoz(_okunur(cerceve));
      if (o == null || o.kg == null || o.sabit != null) return o;
      return TartimOkuma(kg: o.kg, sabit: true, eksi: o.eksi, ham: o.ham);
    }
    return metinCoz(_okunur(cerceve));
  }

  /// Toledo durum çerçevesi: "?" + durum baytı.
  static TartimOkuma? _toledoDurum(List<int> c) {
    if (c.first != 0x3F /* ? */ ) return null;
    final durum = c.length > 1 ? c[1] : 0;
    final ham = _okunur(c);
    return TartimOkuma(
      kg: null,
      sabit: (durum & 0x01) == 0 ? null : false,
      asiriYuk: (durum & 0x02) != 0,
      eksi: (durum & 0x04) != 0,
      ham: ham,
    );
  }

  static String _okunur(List<int> c) => latin1
      .decode(c.map((b) => b < 0x20 || b > 0x7E ? 0x20 : b).toList())
      .trim();

  static final RegExp _asiriYukRe = RegExp(
    r'(^|[^A-Z])(OL|OVER|OVERLOAD|HH|---+)([^A-Z]|$)',
  );
  static final RegExp _sayiRe = RegExp(
    r'([-+])?\s*(\d+(?:[.,]\d+)?)\s*(kg|KG|Kg|g|G|gr|GR|lb|LB)?',
  );

  /// Okunur çerçeve metnini çözer (genel + CAS). Sayı yoksa null.
  static TartimOkuma? metinCoz(String s) {
    final ust = s.toUpperCase();
    if (_asiriYukRe.hasMatch(ust)) {
      return TartimOkuma(kg: null, sabit: false, asiriYuk: true, ham: s);
    }
    final eslesmeler = _sayiRe.allMatches(s).toList();
    if (eslesmeler.isEmpty) return null;
    // Birimli ilk sayı tercih edilir ("N 1.250kg T 0.100kg" → 1.250);
    // birim yoksa ilk sayı.
    final m = eslesmeler.firstWhere(
      (e) => e.group(3) != null,
      orElse: () => eslesmeler.first,
    );
    final birim = (m.group(3) ?? 'kg').toLowerCase();
    if (birim == 'lb') return null; // pound desteklenmez → yanlış kg olmasın
    var deger = double.tryParse(m.group(2)!.replaceAll(',', '.'));
    if (deger == null) return null;
    if (birim == 'g' || birim == 'gr') deger = deger / 1000.0;
    final eksi = m.group(1) == '-';
    bool? sabit;
    if (RegExp(r'(^|[^A-Z])ST([^A-Z]|$)').hasMatch(ust)) sabit = true;
    if (RegExp(r'(^|[^A-Z])(US|MO)([^A-Z]|$)').hasMatch(ust)) sabit = false;
    return TartimOkuma(
      kg: eksi ? -deger : deger,
      sabit: sabit,
      eksi: eksi && deger > 0,
      ham: s,
    );
  }
}
