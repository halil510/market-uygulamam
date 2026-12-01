// lib/ekranlar/dashboard/dashboard_ana_butonlar_ext.dart
// dashboard_ekrani.dart'ın parçası — "Ana Menü" sayfasındaki 12 büyük
// buton ızgarası (god-class sertleştirmesi, 2026-09-22). Davranış
// birebir korundu.
part of 'dashboard_ekrani.dart';

extension _DashboardAnaButonlarExt on _DashboardEkraniState {
  // ── Ana Butonlar Sayfası (12 Büyük Buton) ─────────────────────────────────
  Widget _anaButonlarSayfasi() {
    final masaModu = ref.watch(masaModuProvider);
    final liste = _anaButonlar
        .where((b) => masaModu || !_masaModulOgesi(b.rota))
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        // Geniş pencerede (masaüstü) sabit 4 sütun kutuları 300x250'ye şişiriyordu;
        // orada kutu boyu sınırlanır (sığdığı kadar sütun). Telefon/tablet aynı.
        gridDelegate: MediaQuery.sizeOf(context).width > 900
            ? const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.2,
              )
            : SliverGridDelegateWithFixedCrossAxisCount(
                // Telefonda 3 sütun: kartlar küçülür, 12 buton tek ekrana yaklaşır.
                crossAxisCount: TsResponsive.izgaraKolonSayisi(context,
                    telefon: 3, tablet: 4, genis: 4),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.0,
              ),
        itemCount: liste.length,
        itemBuilder: (_, i) => _buyukMenuKarti(liste[i]),
      ),
    );
  }

  // ── Büyük Menü Kartı ──────────────────────────────────────────────────────
  Widget _buyukMenuKarti(_AnaButon item) {
    final masaSayisi = item.rota == '/masa'
        ? ref.watch(masaListesiProvider).maybeWhen(
            data: (m) => m.where((x) => x.durum != 'bos').length,
            orElse: () => 0)
        : 0;
    final mutfakSayisi = item.rota == '/mutfak'
        ? ref.watch(mutfakProvider).maybeWhen(
            data: (d) => d.siparisler
                .expand((s) => s.kalemler)
                .where(
                    (k) => k.durum == 'beklemede' || k.durum == 'hazirlaniyor')
                .length,
            orElse: () => 0)
        : 0;
    final rozetSayisi = item.rota == '/masa' ? masaSayisi : mutfakSayisi;

    return TapScale(
      onTap: () {
        try {
          context.push(item.rota);
        } catch (_) {
          context.go(item.rota);
        }
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              item.renk,
              item.renk.withAlpha(204),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: item.renk.withAlpha(76),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Arka plan deseni
            Positioned(
              bottom: 0,
              right: 0,
              child: Opacity(
                opacity: 0.08,
                child: Icon(item.ikon, size: 56, color: Colors.white),
              ),
            ),
            // İçerik
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(30),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(item.ikon, size: 24, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.ad,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Masa/Mutfak badge
            if (rozetSayisi > 0)
              Positioned(
                  top: 8, right: 8, child: _rozet(rozetSayisi, Colors.white)),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Ortak yardımcılar
// ──────────────────────────────────────────────────────────────────────────────

Widget _rozet(int sayi, Color renk) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      decoration: BoxDecoration(
        color: TsRenk.hata,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
      ),
      child: Text(sayi > 99 ? '99+' : '$sayi',
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
    );
