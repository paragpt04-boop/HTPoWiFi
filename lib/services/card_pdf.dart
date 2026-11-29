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

/// Mantiene el formato de tarjetas recortables: 50 por página A4.
Future<Uint8List> buildCardPdf(List<PrintableCard> cards) async {
  final document = pw.Document(compress: true);
  for (int start = 0; start < cards.length; start += 50) {
    final end = (start + 50).clamp(0, cards.length);
    final pageCards = cards.sublist(start, end);
    document.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(8),
      build: (_) => pw.Column(children: List<pw.Widget>.generate(17, (row) {
        return pw.SizedBox(
          height: (PdfPageFormat.a4.height - 16) / 17,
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
    margin: const pw.EdgeInsets.all(1),
    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    decoration: pw.BoxDecoration(border: pw.Border.all(
      color: PdfColors.grey500, width: .5)),
    child: pw.Column(children: <pw.Widget>[
      pw.Row(children: <pw.Widget>[
        pw.Text('#$number', style: const pw.TextStyle(fontSize: 6)),
        pw.Expanded(child: pw.Text(card.title,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
      ]),
      if (placeName.isNotEmpty) pw.Text(placeName,
          style: const pw.TextStyle(fontSize: 5)),
      pw.Text(card.name, textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
      pw.Text('Clave: ${card.password}',
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
      pw.Text(card.duration, style: const pw.TextStyle(fontSize: 6)),
    ]),
  );
}
