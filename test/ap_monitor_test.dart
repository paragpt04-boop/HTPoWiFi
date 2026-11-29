import 'package:flutter_test/flutter_test.dart';
import 'package:htpowifi/services/ap_monitor.dart';

void main() {
  test('la barra usa la dirección más ocupada del enlace', () {
    const ApReading reading = ApReading('wlan0', 45, 80, 100);
    expect(reading.fraction, .8);
    const ApReading unknown = ApReading('wlan0', 45, 80, 0);
    expect(unknown.fraction, 0);
  });

  test('rechaza IP no válidas antes de abrir una conexión SNMP', () async {
    await expectLater(ApMonitor().interfaces('equipo', 'public'),
        throwsFormatException);
  });
}
