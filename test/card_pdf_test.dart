import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:htpowifi/services/card_pdf.dart';

void main() {
  test('genera un PDF completo para un lote de 500 tarjetas', () async {
    final cards = List<PrintableCard>.generate(500, (index) => PrintableCard(
        'wifiL${(100000 + index)}', '1234', '1h', 'default'));
    final bytes = await buildCardPdf(cards);
    expect(bytes.length, greaterThan(10000));
    expect(bytes.take(4).toList(), <int>[37, 80, 68, 70]); // %PDF
    expect(RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)).length,
        10); // 500 tarjetas, 50 por página
  });

  test('el título depende del perfil elegido', () {
    expect(const PrintableCard('wifiB100001', '1234', '1h', 'default').title,
        'WiFi Nauta');
    expect(const PrintableCard('premiumB100001', '1234', '1h', 'Premium').title,
        'WiFi Nauta Plus');
  });
}
