// MarketBackButtonDispatcher: sistem geri tuşu sayfanın PopScope'unu ve
// push edilmiş sayfaları doğru işler.
//
// Regresyon (telefon, 2026-12-01): Ayarlar içinde bir kategorideyken geri tuşu
// kategori listesine değil doğrudan ana menüye atıyordu (dispatcher PopScope'a
// bakmadan router.go('/') yapıyordu); push edilen alt sayfadan geri ise
// önceki sayfaya yerine ana menüye gidebiliyordu.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:market_plus/uygulama/uygulama.dart';

void main() {
  late int icGeriSayisi;

  GoRouter yapi() => GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('ANA'))),
          // Ayarlar gibi: PopScope kendi iç adımını işler.
          GoRoute(
            path: '/ayar',
            builder: (c, _) => PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) icGeriSayisi++;
              },
              child: Scaffold(
                body: TextButton(
                  onPressed: () => c.push('/alt'),
                  child: const Text('AYAR'),
                ),
              ),
            ),
          ),
          GoRoute(path: '/alt', builder: (_, _) => const Scaffold(body: Text('ALT'))),
          // PopScope'suz sıradan sayfa.
          GoRoute(path: '/duz', builder: (_, _) => const Scaffold(body: Text('DUZ'))),
        ],
      );

  setUp(() => icGeriSayisi = 0);

  Future<GoRouter> ac(WidgetTester t, String konum) async {
    final r = yapi();
    await t.pumpWidget(MaterialApp.router(routerConfig: r));
    r.go(konum);
    await t.pumpAndSettle();
    return r;
  }

  testWidgets('PopScope\'lu sayfada geri tuşu ana menüye ATMAZ, sayfaya sorar', (t) async {
    final r = await ac(t, '/ayar');
    final d = MarketBackButtonDispatcher(r);
    await d.didPopRoute();
    await t.pumpAndSettle();
    expect(icGeriSayisi, 1, reason: 'sayfanın kendi geri mantığı çalışmalı');
    expect(find.text('AYAR'), findsOneWidget);
    expect(find.text('ANA'), findsNothing);
  });

  testWidgets('push edilen alt sayfadan geri, önceki sayfaya döner', (t) async {
    final r = await ac(t, '/ayar');
    await t.tap(find.text('AYAR'));
    await t.pumpAndSettle();
    expect(find.text('ALT'), findsOneWidget);
    final d = MarketBackButtonDispatcher(r);
    await d.didPopRoute();
    await t.pumpAndSettle();
    expect(find.text('AYAR'), findsOneWidget);
    expect(find.text('ANA'), findsNothing);
  });

  testWidgets('PopScope\'suz sıradan sayfada geri tuşu ana menüye gider', (t) async {
    final r = await ac(t, '/duz');
    final d = MarketBackButtonDispatcher(r);
    await d.didPopRoute();
    await t.pumpAndSettle();
    expect(find.text('ANA'), findsOneWidget);
  });
}
