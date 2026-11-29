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

  test('CPE210 y CPE220 tienen referencia Ethernet de 100 Mb/s', () {
    expect(ethernetReferenceMbps('CPE 210 Canal', 'eth0'), 100);
    expect(ethernetReferenceMbps('CPE 220 Posoblanco', 'eth0'), 100);
    expect(ethernetReferenceMbps('Omada EAP 610', 'eth0'), isNull);
    expect(ethernetReferenceMbps('CPE 210 Canal', 'wifi0'), isNull);
  });
}
