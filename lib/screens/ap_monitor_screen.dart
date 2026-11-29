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
    for (final _ApDevice device in _devices) {
      try {
        final List<ApInterface> found =
            await _monitor.interfaces(device.ip, device.community);
        final ApInterface chosen = found.firstWhere(
            (ApInterface item) => item.index == device.interfaceIndex,
            orElse: () => found.firstWhere(
                (ApInterface item) =>
                    !item.name.toLowerCase().contains('loopback'),
                orElse: () => found.first));
        if (!mounted) return;
        setState(() {
          _interfaces[device.ip] = found;
          device.interfaceIndex = chosen.index;
        });
        final ApReading reading =
            await _monitor.reading(device.ip, device.community, chosen);
        if (!mounted) return;
        setState(() {
          _readings[device.ip] = reading;
          _errors.remove(device.ip);
        });
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _readings.remove(device.ip);
          _errors[device.ip] = 'Sin lectura SNMP: $error';
        });
      }
    }
    await _save();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final ip = TextEditingController();
    final community = TextEditingController(text: 'public');
    final bool? add = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const Text('Añadir equipo Wi-Fi'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nombre')),
            TextField(controller: ip, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'IP del equipo')),
            TextField(controller: community, obscureText: true,
                decoration: const InputDecoration(labelText: 'Comunidad SNMP de lectura')),
          ]),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Añadir')),
        ],
      ),
    );
    if (add == true && mounted) {
      final String address = ip.text.trim();
      if (name.text.trim().isEmpty ||
          InternetAddress.tryParse(address)?.type != InternetAddressType.IPv4 ||
          community.text.trim().isEmpty ||
          _devices.any((_ApDevice d) => d.ip == address)) {
        _message('Introduce nombre, IP y comunidad válidos; la IP no debe repetirse.');
      } else {
        setState(() => _devices.add(_ApDevice(name.text.trim(), address,
            community.text.trim())));
        await _save();
        await _refresh();
      }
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
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Equipos Wi-Fi'), actions: <Widget>[
          IconButton(tooltip: 'Actualizar', onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _busy ? null : _add,
          icon: const Icon(Icons.add), label: const Text('Añadir IP')),
        body: ListView(padding: const EdgeInsets.all(16), children: <Widget>[
          const Text('Lectura directa por SNMP. Activa SNMP de solo lectura en cada TP-Link. '
              'La barra indica el uso del enlace informado por el equipo; no mide interferencia Wi-Fi.'),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          if (_devices.isEmpty) const Text('Añade la IP de tu primer equipo Wi-Fi.'),
          ..._devices.map(_card),
          const SizedBox(height: 70),
        ]),
      );

  Widget _card(_ApDevice device) {
    final ApReading? reading = _readings[device.ip];
    final List<ApInterface> interfaces = _interfaces[device.ip] ?? <ApInterface>[];
    final bool hasCapacity = reading != null && reading.capacityMbps > 0;
    final double fraction = reading?.fraction ?? 0;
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
            Text('Uso del enlace: ${(fraction * 100).toStringAsFixed(1)} %',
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
            const Text('Capacidad no informada: porcentaje no disponible',
                style: TextStyle(color: AppTheme.textSecondary)),
          Text('Entrada ${reading.downMbps.toStringAsFixed(2)} Mb/s · '
              'Salida ${reading.upMbps.toStringAsFixed(2)} Mb/s'
              '${hasCapacity ? ' · Capacidad ${reading.capacityMbps.toStringAsFixed(0)} Mb/s' : ''}'),
        ] else Text(_errors[device.ip] ?? 'Esperando lectura del equipo',
            style: const TextStyle(color: AppTheme.textSecondary)),
        if (interfaces.isNotEmpty)
          DropdownButton<int>(
            value: device.interfaceIndex,
            isExpanded: true,
            items: interfaces.map((ApInterface item) => DropdownMenuItem<int>(
                value: item.index, child: Text(item.name))).toList(),
            onChanged: (int? index) async {
              if (index == null) return;
              setState(() => device.interfaceIndex = index);
              await _save();
              await _refresh();
            },
          ),
      ]),
    ));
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
