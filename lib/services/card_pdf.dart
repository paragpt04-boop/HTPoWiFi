import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/accounting_place.dart';

class PrintableCard {
  final String name;
  final String password;
  final String time;
  final String profile;

  const PrintableCard(this.name, this.password, this.time, this.profile);

  String get title {
    switch (profile.toLowerCase()) {
      case 'premium':
        return 'WiFi Nauta Plus';
      case 'default':
      case 'mensual':
      case 'residencial':
      case 'recidencial':
        return 'WiFi Nauta';
      default:
        return profile;
    }
  }

  String get duration {
    const labels = <String, String>{
      '30m': '30 minutos', '1h': '1 hora', '2h': '2 horas',
      '5h': '5 horas', '12h': '12 horas', '1d': '1 día',
      '3d': '3 días', '7d': '7 días', '30d': '30 días',
    };
    return '${labels[time] ?? time} de acceso';
  }
}

/// Una hoja A4 contiene 15 tarjetas con QR suficientemente grande para leer.
Future<Uint8List> buildCardPdf(List<PrintableCard> cards) async {
  final document = pw.Document(compress: true);
  for (int start = 0; start < cards.length; start += 15) {
    final end = (start + 15).clamp(0, cards.length);
    final pageCards = cards.sublist(start, end);
    document.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(16),
      build: (_) => pw.Column(children: List<pw.Widget>.generate(5, (row) {
        return pw.SizedBox(
          height: 160,
          child: pw.Row(children: List<pw.Widget>.generate(3, (column) {
            final index = row * 3 + column;
            return pw.Expanded(child: index < pageCards.length
                ? _card(pageCards[index], start + index + 1)
                : pw.SizedBox());
          })),
        );
      })),
    ));
  }
  return document.save();
}

pw.Widget _card(PrintableCard card, int number) {
  final place = placeForCard(card.name);
  final placeName = place == AccountingPlace.unclassified ? '' : place.label;
  return pw.Container(
    margin: const pw.EdgeInsets.all(2),
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
    decoration: pw.BoxDecoration(border: pw.Border.all(
      color: PdfColors.grey500, width: .5)),
    child: pw.Column(children: <pw.Widget>[
      pw.Row(children: <pw.Widget>[
        pw.Text('#$number', style: pw.TextStyle(fontSize: 7)),
        pw.Expanded(child: pw.Text(card.title,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
      ]),
      if (placeName.isNotEmpty) pw.Text(placeName,
          style: const pw.TextStyle(fontSize: 7)),
      pw.Spacer(),
      pw.Text(card.name, textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
      pw.Text('Clave: ${card.password}',
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: 'Usuario: ${card.name}\nClave: ${card.password}',
        width: 58, height: 58,
        drawText: false,
      ),
      pw.Spacer(),
      pw.Text(card.duration, style: const pw.TextStyle(fontSize: 7)),
    ]),
  );
}
