// lib/ekranlar/urun/widgets/urun_form_alanlari.dart
//
// Bağımsız widget'lar — setState gerektiren alanlar callback ile yönetilir.
// Ürün ekleme formunun yeniden kullanılabilir parçaları.

import 'package:flutter/material.dart';
import 'package:market_plus/cekirdek/utils/metin_arama.dart';
import 'package:flutter/services.dart';
import 'package:market_plus/tasarim_sistemi/tasarim_sistemi.dart';
// ── Bölüm başlığı ──────────────────────────────────────────────────────────
class FormBolum extends StatelessWidget {
  final String baslik;
  final IconData ikon;
  const FormBolum({super.key, required this.baslik, required this.ikon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(children: [
        Icon(ikon, size: 16, color: TsRenk.primaryKoyu),
        const SizedBox(width: 6),
        Text(baslik, style: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w700,
          color: TsRenk.primaryKoyu, letterSpacing: 0.5)),
        const Expanded(child: Divider(indent: 8)),
      ]),
    );
  }
}

// ── Metin alanı ─────────────────────────────────────────────────────────────
class FormMetinAlani extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool zorunlu;
  final Widget? suffix;

  const FormMetinAlani({
    super.key,
    required this.controller,
    required this.label,
    this.zorunlu = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: suffix,
        ),
        validator: zorunlu
            ? (v) => (v == null || v.trim().isEmpty) ? 'Zorunlu alan' : null
            : null,
      ),
    );
  }
}

// ── Sayı alanı ──────────────────────────────────────────────────────────────
class FormSayiAlani extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool zorunlu;
  final Widget? suffix;

  const FormSayiAlani({
    super.key,
    required this.controller,
    required this.label,
    this.zorunlu = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: suffix,
        ),
        validator: zorunlu
            ? (v) => (v == null || v.trim().isEmpty) ? 'Zorunlu alan' : null
            : null,
      ),
    );
  }
}

// ── Birim seçim ─────────────────────────────────────────────────────────────
class FormBirimSecim extends StatelessWidget {
  final List<String> birimler;
  final String secilenBirim;
  final void Function(String) onDegisti;

  const FormBirimSecim({
    super.key,
    required this.birimler,
    required this.secilenBirim,
    required this.onDegisti,
  });

  @override
  Widget build(BuildContext context) {
    final gecerliDeger = birimler.contains(secilenBirim)
        ? secilenBirim
        : (birimler.isNotEmpty ? birimler.first : null);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        initialValue: gecerliDeger,
        decoration: const InputDecoration(
          labelText: 'Birim',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: birimler
            .map((b) => DropdownMenuItem(value: b, child: Text(b)))
            .toList(),
        onChanged: (v) { if (v != null) onDegisti(v); },
      ),
    );
  }
}

// ── Alış KDV seçim ──────────────────────────────────────────────────────────
class FormAlisKdvSecim extends StatelessWidget {
  final String secilenKdv;
  final void Function(String) onDegisti;

  const FormAlisKdvSecim({
    super.key,
    required this.secilenKdv,
    required this.onDegisti,
  });

  static const _oranlar = ['0', '1', '8', '10', '18', '20'];

  @override
  Widget build(BuildContext context) {
    final gecerli = _oranlar.contains(secilenKdv) ? secilenKdv : '18';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        initialValue: gecerli,
        // Dar sütunda "%18" + ok simgesi sığmayıp taşıyordu.
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'KDV%',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: _oranlar
            .map((v) => DropdownMenuItem(
                value: v, child: Text('%$v', overflow: TextOverflow.ellipsis)))
            .toList(),
        onChanged: (v) { if (v != null) onDegisti(v); },
      ),
    );
  }
}

// ── Otomatik tamamlamalı alan ────────────────────────────────────────────────
class FormOtomatikAlan extends StatelessWidget {
  final TextEditingController controller;
  final List<String> secenekler;
  final String label;
  final String? ipucu;
  final void Function(String) onDegisti;

  const FormOtomatikAlan({
    super.key,
    required this.controller,
    required this.secenekler,
    required this.label,
    required this.onDegisti,
    this.ipucu,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Autocomplete<String>(
        initialValue: TextEditingValue(text: controller.text),
        optionsBuilder: (tv) {
          if (tv.text.isEmpty) return secenekler;
          return secenekler.where(
              (a) => aramaNormalize(a).contains(aramaNormalize(tv.text)));
        },
        fieldViewBuilder: (ctx, ctrl, fn, onSub) {
          // Senkronize et
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ctrl.text != controller.text) ctrl.text = controller.text;
          });
          return TextFormField(
            controller: ctrl,
            focusNode: fn,
            onChanged: (v) {
              controller.text = v;
              onDegisti(v);
            },
            decoration: InputDecoration(
              labelText: label,
              hintText: ipucu ?? 'Yaz veya listeden seç',
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onFieldSubmitted: (_) => onSub(),
          );
        },
        onSelected: (v) {
          controller.text = v;
          onDegisti(v);
        },
        optionsViewBuilder: (ctx, onSel, opts) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView(
                shrinkWrap: true, padding: EdgeInsets.zero,
                children: opts
                    .map((a) => ListTile(
                          dense: true,
                          title: Text(a),
                          onTap: () => onSel(a),
                        ))
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Grup seçim (ana/alt) ─────────────────────────────────────────────────────
//
// 🔴 DÜZELTME (2026-11-26): Yeni grup yazarken her harfte imleç kayboluyor,
// odak başka alana (Satış Fiyatı) atlıyordu. Sebep: çağıran taraf widget'a
// DEĞERİ içeren bir anahtar veriyordu (ValueKey('ana-$_anaGrup')); her harfte
// değer değişince alan baştan kuruluyor, odak düğümü yok oluyordu. Artık alan
// kendi denetleyicisini ve odağını tutar; dışarıdan (AI / kopyala / ürün
// yükleme) gelen değer didUpdateWidget ile kutuya yazılır.
class FormGrupSecim extends StatefulWidget {
  final List<String> gruplar;
  final String? secilenGrup;
  final String label;
  final void Function(String?) onDegisti;

  const FormGrupSecim({
    super.key,
    required this.gruplar,
    required this.secilenGrup,
    required this.label,
    required this.onDegisti,
  });

  @override
  State<FormGrupSecim> createState() => _FormGrupSecimState();
}

class _FormGrupSecimState extends State<FormGrupSecim> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.secilenGrup ?? '');
  final FocusNode _odak = FocusNode();

  @override
  void didUpdateWidget(covariant FormGrupSecim eski) {
    super.didUpdateWidget(eski);
    // Yazılan metin zaten bildirildi (kırpılmış hali) → kutuya dokunma.
    // Yalnız dışarıdan gerçekten farklı bir değer geldiyse yaz.
    final yeni = widget.secilenGrup ?? '';
    if (yeni != _ctrl.text.trim()) {
      _ctrl.value = TextEditingValue(
        text: yeni,
        selection: TextSelection.collapsed(offset: yeni.length),
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _odak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gruplar = widget.gruplar;
    final label = widget.label;
    final onDegisti = widget.onDegisti;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RawAutocomplete<String>(
        textEditingController: _ctrl,
        focusNode: _odak,
        optionsBuilder: (tv) {
          if (tv.text.isEmpty) return gruplar;
          return gruplar.where(
              (g) => aramaNormalize(g).contains(aramaNormalize(tv.text)));
        },
        fieldViewBuilder: (ctx, ctrl, fn, onSub) {
          return TextFormField(
            controller: ctrl,
            focusNode: fn,
            textInputAction: TextInputAction.next,
            onChanged: (v) {
              final val = v.trim().isEmpty ? null : v.trim();
              onDegisti(val);
            },
            decoration: InputDecoration(
              labelText: label,
              hintText: 'Yaz veya listeden seç',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_drop_down, size: 22),
                // Listeyi açmak için kutu boşaltılır; boşaltılan değer forma da
                // bildirilir (yoksa sonraki yenilemede eski grup geri gelirdi).
                onPressed: () {
                  ctrl.clear();
                  onDegisti(null);
                  fn.requestFocus();
                },
                padding: EdgeInsets.zero,
              ),
            ),
            // Enter: listedeki ilk öneriyi SEÇMEZ — yeni grup "Süt" yazılırken
            // "Süt Ürünleri"ne dönüşmesin. Yazılan, mevcut bir grupla aynıysa
            // (büyük/küçük harf farkıyla) kayıtlı yazımı kullanılır.
            onFieldSubmitted: (v) {
              final yazilan = v.trim();
              final ayni = gruplar.where(
                  (g) => aramaNormalize(g) == aramaNormalize(yazilan));
              if (ayni.isNotEmpty && ayni.first != yazilan) {
                ctrl.text = ayni.first;
                onDegisti(ayni.first);
              }
            },
          );
        },
        onSelected: (v) => onDegisti(v),
        optionsViewBuilder: (ctx, onSel, opts) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView(
                shrinkWrap: true, padding: EdgeInsets.zero,
                children: opts
                    .map((g) => ListTile(
                          dense: true,
                          title: Text(g),
                          onTap: () => onSel(g),
                        ))
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
