import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/accounting_provider.dart';
import '../providers/router_provider.dart';
import '../services/ap_monitor.dart';
import '../utils/app_theme.dart';

class ApMonitorScreen extends StatefulWidget {
  const ApMonitorScreen({super.key});

  @override
  State<ApMonitorScreen> createState() => _ApMonitorScreenState();
}

class _ApMonitorScreenState extends State<ApMonitorScreen> {
  final ApMonitor _monitor = ApMonitor();
  final List<_ApDevice> _devices = <_ApDevice>[];
  final Map<String, List<ApInterface>> _interfaces = <String, List<ApInterface>>{};
  final Map<String, ApReading> _readings = <String, ApReading>{};
  final Map<String, String> _errors = <String, String>{};
  final Map<String, DateTime> _lastRead = <String, DateTime>{};
  final Map<String, List<ApReading>> _samples = <String, List<ApReading>>{};
  bool _busy = false;
  String? _storageKey;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final config = context.read<RouterProvider>().config;
    if (config == null) return;
    _storageKey = 'ap_monitor_v1:${AccountingProvider.routerKey(config)}';
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_storageKey!);
    if (raw != null) {
      try {
        final List<dynamic> saved = jsonDecode(raw) as List<dynamic>;
        _devices.addAll(saved.whereType<Map>().map((Map value) =>
            _ApDevice.fromJson(value.cast<String, dynamic>())));
      } catch (_) {
        if (mounted) _message('No se pudo leer la lista de equipos.');
      }
    }
    if (mounted) {
      setState(() {});
      await _refresh();
    }
  }

  Future<void> _save() async {
    if (_storageKey == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey!,
        jsonEncode(_devices.map((_ApDevice d) => d.toJson()).toList()));
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _refresh() async {
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    final devices = List<_ApDevice>.from(_devices);
    // Las consultas independientes no deben bloquearse unas a otras.
    for (int start = 0; start < devices.length; start += 4) {
      await Future.wait(devices.skip(start).take(4).map(_refreshDevice));
    }
    await _save();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refreshDevice(_ApDevice device) async {
    try {
      final List<ApInterface> found = _interfaces[device.ip] ??
          await _monitor.interfaces(device.ip, device.community);
      final ApInterface chosen = found.firstWhere(
          (ApInterface item) => item.index == device.interfaceIndex,
          orElse: () => found.firstWhere(
              (ApInterface item) => item.name == 'eth0',
              orElse: () => found.firstWhere(
                  (ApInterface item) => !item.name.toLowerCase().contains('loopback'),
                  orElse: () => found.first)));
      if (!mounted || !_devices.contains(device)) return;
      setState(() {
        _interfaces[device.ip] = found;
        device.interfaceIndex = chosen.index;
      });
      final ApReading sample =
          await _monitor.reading(device.ip, device.community, chosen);
      if (!mounted || !_devices.contains(device)) return;
      setState(() {
        final samples = _samples.putIfAbsent(device.ip, () => <ApReading>[]);
        samples.add(sample);
        if (samples.length > 3) samples.removeAt(0);
        final count = samples.length;
        _readings[device.ip] = ApReading(sample.interfaceName,
            samples.fold<double>(0, (sum, item) => sum + item.downMbps) / count,
            samples.fold<double>(0, (sum, item) => sum + item.upMbps) / count,
            sample.capacityMbps);
        _lastRead[device.ip] = DateTime.now();
        _errors.remove(device.ip);
      });
    } catch (_) {
      if (!mounted || !_devices.contains(device)) return;
      setState(() {
        _errors[device.ip] = 'Sin respuesta SNMP; comprueba la conexión y la comunidad.';
      });
    }
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final ip = TextEditingController();
    final community = TextEditingController(text: 'public');
    final formKey = GlobalKey<FormState>();
    final bool? add = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const Text('Añadir equipo Wi-Fi'),
        content: SingleChildScrollView(
          child: SizedBox(width: 320, child: Form(key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              const Text('Los datos se guardan en este teléfono. El equipo debe permitir consultas SNMP desde él.',
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              TextFormField(controller: name, textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Nombre del equipo',
                      hintText: 'CPE Canal'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Escribe un nombre' : null),
              const SizedBox(height: 12),
              TextFormField(controller: ip, keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Dirección IP',
                      hintText: '192.168.50.210'),
                  validator: (value) {
                    final address = value?.trim() ?? '';
                    if (InternetAddress.tryParse(address)?.type != InternetAddressType.IPv4) {
                      return 'Introduce una IPv4 válida';
                    }
                    if (_devices.any((device) => device.ip == address)) {
                      return 'Este equipo ya está añadido';
                    }
                    return null;
                  }),
              const SizedBox(height: 12),
              TextFormField(controller: community, obscureText: true,
                  decoration: const InputDecoration(labelText: 'Comunidad SNMP de lectura',
                      helperText: 'Igual a Get Community del TP-Link'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Escribe la comunidad de lectura' : null),
            ]))),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
          TextButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(dialog, true);
          }, child: const Text('Guardar equipo')),
        ],
      ),
    );
    if (add == true && mounted) {
      final String address = ip.text.trim();
      setState(() => _devices.add(_ApDevice(name.text.trim(), address,
          community.text.trim())));
      await _save();
      await _refresh();
    }
    name.dispose();
    ip.dispose();
    community.dispose();
  }

  Future<void> _remove(_ApDevice device) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const Text('Quitar equipo de la lista'),
        content: Text('¿Quitar ${device.name}? No se modifica el TP-Link.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _devices.remove(device);
      _readings.remove(device.ip);
      _interfaces.remove(device.ip);
      _errors.remove(device.ip);
      _samples.remove(device.ip);
      _lastRead.remove(device.ip);
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Equipos Wi-Fi'), actions: <Widget>[
          IconButton(tooltip: 'Actualizar', onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh)),
        ]),
        bottomNavigationBar: SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton.icon(onPressed: _busy ? null : _add,
            icon: const Icon(Icons.add), label: const Text('Añadir equipo')),
        )),
        body: ListView(padding: const EdgeInsets.all(16), children: <Widget>[
          const Text('Tráfico leído por SNMP. La barra compara ese tráfico con la velocidad '
              'informada por el equipo o con el máximo físico conocido del puerto. '
              'No mide interferencia Wi-Fi.'),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          if (_devices.isEmpty) const Text('Añade la IP de tu primer equipo Wi-Fi.'),
          ..._devices.map(_card),
        ]),
      );

  Widget _card(_ApDevice device) {
    final ApReading? reading = _readings[device.ip];
    final DateTime? lastRead = _lastRead[device.ip];
    final String? error = _errors[device.ip];
    final List<ApInterface> interfaces = _interfaces[device.ip] ?? <ApInterface>[];
    final bool reportedCapacity = reading != null && reading.capacityMbps > 0;
    final double? referenceCapacity = reading == null || reportedCapacity
        ? null : ethernetReferenceMbps(device.name, reading.interfaceName);
    final double capacity = reportedCapacity
        ? reading.capacityMbps : referenceCapacity ?? 0;
    final bool hasCapacity = reading != null && capacity > 0;
    final double fraction = !hasCapacity ? 0 :
        (reading.downMbps > reading.upMbps
            ? reading.downMbps : reading.upMbps) / capacity;
    final Color color = !hasCapacity ? AppTheme.textSecondary
        : fraction >= .85 ? AppTheme.error
        : fraction >= .60 ? AppTheme.warning : AppTheme.success;
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Expanded(child: Text('${device.name} · ${device.ip}',
              style: const TextStyle(fontWeight: FontWeight.bold))),
          IconButton(tooltip: 'Quitar equipo', onPressed: () => _remove(device),
              icon: const Icon(Icons.delete_outline)),
        ]),
        if (reading != null) ...<Widget>[
          if (hasCapacity) ...<Widget>[
            Text('${reportedCapacity ? 'Uso del enlace' : 'Tráfico / máximo del puerto'}: '
                '${(fraction * 100).toStringAsFixed(1)} %',
                style: TextStyle(color: color)),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: fraction.clamp(0, 1).toDouble(),
              color: color,
              backgroundColor: AppTheme.divider,
              minHeight: 10,
            ),
            const SizedBox(height: 7),
          ] else
            const Text('SNMP no informa la velocidad de esta interfaz',
                style: TextStyle(color: AppTheme.textSecondary)),
          Text('Entrada ${reading.downMbps.toStringAsFixed(2)} Mb/s · '
              'Salida ${reading.upMbps.toStringAsFixed(2)} Mb/s'
              '${hasCapacity ? ' · ${reportedCapacity ? 'Capacidad SNMP' : 'Máximo físico'} ${capacity.toStringAsFixed(0)} Mb/s' : ''}'),
        ] else Text(_errors[device.ip] ?? 'Esperando lectura del equipo',
            style: const TextStyle(color: AppTheme.textSecondary)),
        if (lastRead != null) Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(error == null
              ? 'Lectura ${_age(lastRead)} · promedio de hasta 3 muestras'
              : 'Última lectura válida ${_age(lastRead)} · $error',
              style: TextStyle(color: error == null
                  ? AppTheme.textSecondary : AppTheme.warning, fontSize: 12)),
        ),
        if (interfaces.isNotEmpty)
          DropdownButton<int>(
            value: device.interfaceIndex,
            isExpanded: true,
            items: interfaces.map((ApInterface item) => DropdownMenuItem<int>(
                value: item.index, child: Text(item.name))).toList(),
            onChanged: (int? index) async {
              if (index == null) return;
              setState(() {
                device.interfaceIndex = index;
                _readings.remove(device.ip);
                _samples.remove(device.ip);
                _lastRead.remove(device.ip);
              });
              await _save();
              await _refresh();
            },
          ),
      ]),
    ));
  }

  String _age(DateTime date) {
    final elapsed = DateTime.now().difference(date);
    if (elapsed.inMinutes == 0) return 'hace ${elapsed.inSeconds} s';
    if (elapsed.inHours == 0) return 'hace ${elapsed.inMinutes} min';
    return 'hace ${elapsed.inHours} h';
  }
}

class _ApDevice {
  final String name;
  final String ip;
  final String community;
  int? interfaceIndex;

  _ApDevice(this.name, this.ip, this.community, [this.interfaceIndex]);

  factory _ApDevice.fromJson(Map<String, dynamic> json) => _ApDevice(
      json['name'] as String, json['ip'] as String,
      json['community'] as String, json['interfaceIndex'] as int?);

  Map<String, dynamic> toJson() => <String, dynamic>{
      'name': name, 'ip': ip, 'community': community,
      'interfaceIndex': interfaceIndex};
}
