// lib/ekranlar/satis/widgets/hizli_satis_arama_paneli.dart
// SRP: Sadece arama paneli sorumluluğu
import 'package:flutter/material.dart';
import '../../../tasarim_sistemi/tasarim_sistemi.dart';

class HizliSatisAramaPaneli extends StatelessWidget {
  final TextEditingController araCtrl;
  final FocusNode araFocus;
  final ValueChanged<String> onDegisti;
  final VoidCallback onPluAc;

  /// Kamera ile barkod okumayı açar/kapatır. null → düğme gösterilmez
  /// (Windows: kamera yok, USB okuyucu kullanılır). Hızlı tuş düğmesi
  /// 2026-11-24'te başlık çubuğuna taşındı, kamera buraya geldi.
  final VoidCallback? onKameraAc;

  /// Kamera açıkken düğme "Arama Modu"na döner.
  final bool kameraAcik;

  /// Enter (klavye ya da klavye gibi davranan barkod okuyucu) basıldığında.
  final ValueChanged<String>? onGonder;

  const HizliSatisAramaPaneli({
    super.key,
    required this.araCtrl,
    required this.araFocus,
    required this.onDegisti,
    required this.onPluAc,
    this.onKameraAc,
    this.kameraAcik = false,
    this.onGonder,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: araCtrl,
            focusNode:  araFocus,
            onChanged:  onDegisti,
            onSubmitted: onGonder,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText:   'Ürün adı veya barkod ara…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: araCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        araCtrl.clear();
                        onDegisti('');
                      })
                  : null,
              border:     const OutlineInputBorder(),
              isDense:    true,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'PLU - Hızlı Ürün',
          child: GestureDetector(
            onTap: onPluAc,
            child: Container(
              width: 46, height: 46,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [TsRenk.basarili, TsRenk.basarili],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(
                  color: Color(0x662E7D32),
                  blurRadius: 8, offset: Offset(0, 3))],
              ),
              child: const Icon(Icons.grid_view_rounded,
                  color: Colors.white, size: 22),
            ),
          ),
        ),

        // ── KAMERA İLE BARKOD OKU ─────────────────────────────────────
        if (onKameraAc != null) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: kameraAcik ? 'Arama Modu' : 'Barkod Tara',
            child: GestureDetector(
              onTap: onKameraAc,
              child: Container(
                width: 46, height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: kameraAcik
                        ? const [TsRenk.basarili, TsRenk.basarili]
                        : const [TsRenk.primaryKoyu, TsRenk.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: TsGolge.renkli(TsRenk.primary),
                ),
                child: Icon(
                    kameraAcik
                        ? Icons.search_rounded
                        : Icons.qr_code_scanner_rounded,
                    color: Colors.white, size: 24),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}
