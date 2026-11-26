// Ürün kaydet ekranı — Ana/Alt Grup alanı.
//
// Regresyon (2026-11-26): yeni grup yazarken her harfte imleç kayboluyor,
// odak Satış Fiyatı'na atlıyordu (anahtarda değer vardı → alan her harfte
// baştan kuruluyordu).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_plus/ekranlar/urun/widgets/urun_form_alanlari.dart';

/// Ürün formunu taklit eder: her değişiklikte setState ile yeniden çizer.
class _Form extends StatefulWidget {
  final String? ilk;
  const _Form({this.ilk});
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  String? grup;
  final satis = TextEditingController();
  @override
  void initState() {
    super.initState();
    grup = widget.ilk;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: Column(children: [
            TextField(
                key: const ValueKey('satis'), controller: satis),
            FormGrupSecim(
              key: const ValueKey('ana_grup_alani'),
              gruplar: const ['Süt Ürünleri', 'Şarküteri'],
              secilenGrup: grup,
              label: 'Ana Grup',
              onDegisti: (v) => setState(() => grup = v),
            ),
            TextButton(
              key: const ValueKey('dis'),
              onPressed: () => setState(() => grup = 'Şarküteri'),
              child: const Text('dış'),
            ),
          ]),
        ),
      );
}

Finder get _alan => find.descendant(
    of: find.byType(FormGrupSecim), matching: find.byType(EditableText));

void main() {
  testWidgets('harf harf yazarken odak grup alanında kalır, metin tam',
      (t) async {
    await t.pumpWidget(const _Form());
    await t.tap(_alan);
    await t.pump();
    final durum = t.state<_FormState>(find.byType(_Form));
    var metin = '';
    for (final h in 'Temizlik'.split('')) {
      metin += h;
      await t.enterText(_alan, metin);
      await t.pump();
      expect(t.widget<EditableText>(_alan).focusNode.hasFocus, isTrue,
          reason: '"$metin" yazılırken odak kaçtı');
    }
    expect(durum.grup, 'Temizlik');
    expect(t.widget<EditableText>(_alan).controller.text, 'Temizlik');
    final satis = find.descendant(
        of: find.byKey(const ValueKey('satis')),
        matching: find.byType(EditableText));
    expect(t.widget<EditableText>(satis).focusNode.hasFocus, isFalse);
  });

  testWidgets('Enter mevcut gruba benzeyen YENİ adı değiştirmez', (t) async {
    await t.pumpWidget(const _Form());
    await t.tap(_alan);
    await t.enterText(_alan, 'Süt');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(t.state<_FormState>(find.byType(_Form)).grup, 'Süt');
  });

  testWidgets('aynı ad farklı harfle yazılırsa kayıtlı yazım kullanılır',
      (t) async {
    await t.pumpWidget(const _Form());
    await t.tap(_alan);
    await t.enterText(_alan, 'süt ürünleri');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(t.state<_FormState>(find.byType(_Form)).grup, 'Süt Ürünleri');
  });

  testWidgets('listeden seçim ve dışarıdan (AI/ürün yükleme) gelen değer',
      (t) async {
    await t.pumpWidget(const _Form(ilk: 'Süt Ürünleri'));
    expect(t.widget<EditableText>(_alan).controller.text, 'Süt Ürünleri');

    await t.tap(find.byKey(const ValueKey('dis')));
    await t.pump();
    expect(t.widget<EditableText>(_alan).controller.text, 'Şarküteri');

    // Ok düğmesi: kutu boşalır, liste açılır, seçilen yazılır.
    await t.tap(find.byIcon(Icons.arrow_drop_down));
    await t.pump();
    expect(t.state<_FormState>(find.byType(_Form)).grup, isNull);
    await t.tap(find.text('Süt Ürünleri').last);
    await t.pump();
    expect(t.state<_FormState>(find.byType(_Form)).grup, 'Süt Ürünleri');
    expect(t.widget<EditableText>(_alan).controller.text, 'Süt Ürünleri');
  });
}
