import 'dart:io';

import 'package:dart_snmp/dart_snmp.dart';

class ApInterface {
  final int index;
  final String name;
  const ApInterface(this.index, this.name);
}

class ApReading {
  final String interfaceName;
  final double downMbps;
  final double upMbps;
  final double capacityMbps;

  const ApReading(this.interfaceName, this.downMbps, this.upMbps,
      this.capacityMbps);

  double get fraction => capacityMbps <= 0
      ? 0
      : (downMbps > upMbps ? downMbps : upMbps) / capacityMbps;
}

/// Máximo físico del puerto Ethernet documentado por TP-Link para estos CPE.
/// No representa la velocidad negociada ni la capacidad del radio Wi-Fi.
double? ethernetReferenceMbps(String deviceName, String interfaceName) {
  final normalized = deviceName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (interfaceName.toLowerCase().startsWith('eth') &&
      (normalized.contains('cpe210') || normalized.contains('cpe220'))) {
    return 100;
  }
  return null;
}

class ApMonitor {
  static const String _ifDescr = '1.3.6.1.2.1.2.2.1.2';
  static const String _ifSpeed = '1.3.6.1.2.1.2.2.1.5';
  static const String _ifHighSpeed = '1.3.6.1.2.1.31.1.1.1.15';
  static const String _ifIn = '1.3.6.1.2.1.2.2.1.10';
  static const String _ifOut = '1.3.6.1.2.1.2.2.1.16';

  Future<T> _withSession<T>(String ip, String community,
      Future<T> Function(Snmp session) action) async {
    final InternetAddress? address = InternetAddress.tryParse(ip);
    if (address == null || address.type != InternetAddressType.IPv4) {
      throw const FormatException('Introduce una dirección IPv4 válida.');
    }
    final Snmp session = await Snmp.createSession(address,
        community: community, timeout: const Duration(seconds: 5), retries: 1);
    try {
      return await action(session);
    } finally {
      session.close();
    }
  }

  Future<List<ApInterface>> interfaces(String ip, String community) =>
      _withSession(ip, community, (Snmp session) async {
        final List<ApInterface> found = <ApInterface>[];
        Oid next = Oid.fromString(_ifDescr);
        for (int attempt = 0; attempt < 64; attempt++) {
          final Message message = await session.getNext(next);
          if (message.pdu.varbinds.isEmpty) break;
          final Varbind item = message.pdu.varbinds.first;
          final String oid = item.oid.identifier ?? '';
          if (!oid.startsWith('$_ifDescr.')) break;
          final int? index = int.tryParse(oid.substring(_ifDescr.length + 1));
          if (index != null) found.add(ApInterface(index, item.value.toString()));
          next = item.oid;
        }
        if (found.isEmpty) throw StateError('El equipo no informa interfaces por SNMP.');
        return found;
      });

  Future<int> _number(Snmp session, String oid) async {
    final Message response = await session.get(Oid.fromString(oid));
    final dynamic value = response.pdu.varbinds.first.value;
    final int? number = value is num ? value.toInt() : int.tryParse('$value');
    if (number == null) throw StateError('El equipo no informa el contador $oid.');
    return number;
  }

  Future<ApReading> reading(
      String ip, String community, ApInterface interface) =>
      _withSession(ip, community, (Snmp session) async {
        int speed = 0;
        try {
          speed = await _number(session, '$_ifSpeed.${interface.index}');
        } catch (_) {
          // Algunos equipos solo implementan ifHighSpeed.
        }
        if (speed <= 0) {
          try {
            speed = await _number(
                    session, '$_ifHighSpeed.${interface.index}') *
                1000000;
          } catch (_) {
            // La falta de capacidad no impide leer el tráfico real.
          }
        }
        final int inStart = await _number(session, '$_ifIn.${interface.index}');
        final int outStart = await _number(session, '$_ifOut.${interface.index}');
        final DateTime started = DateTime.now();
        await Future<void>.delayed(const Duration(seconds: 2));
        final int inEnd = await _number(session, '$_ifIn.${interface.index}');
        final int outEnd = await _number(session, '$_ifOut.${interface.index}');
        final double seconds = DateTime.now().difference(started).inMilliseconds / 1000;
        double mbps(int before, int after) {
          final int delta = after >= before ? after - before :
              (0x100000000 - before) + after;
          return delta * 8 / seconds / 1000000;
        }
        return ApReading(interface.name, mbps(inStart, inEnd),
            mbps(outStart, outEnd), speed > 0 ? speed / 1000000 : 0);
      });
}
