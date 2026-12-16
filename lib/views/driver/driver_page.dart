import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../models/app_state.dart';
import '../../services/api_client.dart';
import '../support/support_page.dart';

class DriverPage extends StatefulWidget {
  const DriverPage({super.key});
  @override
  State<DriverPage> createState() => _DriverPageState();
}

class _DriverPageState extends State<DriverPage> {
  List<Map<String, dynamic>> _routes = [];
  Map<String, dynamic>? _activeRun;
  LatLng? _position;
  final MapController _mapController = MapController();
  final List<LatLng> _track = [];
  List<LatLng> _roadTrack = [];
  StreamSubscription<Position>? _positionSubscription;
  Timer? _matchTimer;
  int? _matchingRunId;
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([ApiClient.instance.routes(), ApiClient.instance.driverRuns()]);
      final routes = results[0];
      final runs = results[1];
      final active = runs.where((run) => run['status'] == 'em_andamento').toList();
      if (mounted) setState(() { _routes = routes; _activeRun = active.isEmpty ? null : active.first; _loading = false; _error = null; });
      if (_activeRun != null) {
        final runId = _activeRun!['id'] as int;
        _startRoadMatchPolling(runId);
        await _beginGps(runId);
      }
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _start(Map<String, dynamic> route) async {
    try {
      final run = await ApiClient.instance.startRoute(route['id'] as int);
      if (mounted) setState(() => _activeRun = run);
      await _load();
    } catch (error) { _showError(error); }
  }

  void _startRoadMatchPolling(int runId) {
    _matchTimer?.cancel();
    _matchingRunId = runId;
    _refreshRoadTrack(runId);
    _matchTimer = Timer.periodic(const Duration(seconds: 20), (_) => _refreshRoadTrack(runId));
  }

  Future<void> _refreshRoadTrack(int runId) async {
    try {
      final result = await ApiClient.instance.matchedLocationHistory(runId);
      if (!mounted || _matchingRunId != runId) return;
      final points = ((result['geometry'] as List?) ?? const [])
          .whereType<List>()
          .where((point) => point.length >= 2 && point[0] is num && point[1] is num)
          .map((point) => LatLng((point[0] as num).toDouble(), (point[1] as num).toDouble()))
          .toList();
      if (points.isNotEmpty) setState(() => _roadTrack = points);
    } catch (error) {
      debugPrint('Falha ao ajustar trajeto GPS nas ruas: $error');
    }
  }

  Future<void> _beginGps(int runId) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _showError('Ative o GPS para compartilhar a localização do caminhão.');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      _showError('Permita o acesso à localização para rastrear a coleta.');
      return;
    }
    try {
      final current = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      await _publishPosition(runId, current);
    } catch (error) {
      debugPrint('Falha ao obter posição inicial: $error');
    }
    await _positionSubscription?.cancel();
    const settings = LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5);
    _positionSubscription = Geolocator.getPositionStream(locationSettings: settings).listen((position) async {
      await _publishPosition(runId, position);
    });
  }

  Future<void> _publishPosition(int runId, Position position) async {
    final point = LatLng(position.latitude, position.longitude);
    if (mounted) {
      setState(() {
        _position = point;
        _track.add(point);
        if (_track.length > 500) _track.removeAt(0);
      });
    }
    try { await ApiClient.instance.recordLocation(runId, position.latitude, position.longitude); }
    catch (error) { debugPrint('Falha ao salvar localização: $error'); }
  }

  Future<void> _finish() async {
    final run = _activeRun;
    if (run == null) return;
    try {
      await ApiClient.instance.finishRoute(run['route_id'] as int);
      await _positionSubscription?.cancel();
      _matchTimer?.cancel();
      _matchingRunId = null;
      if (mounted) setState(() { _activeRun = null; _track.clear(); _roadTrack.clear(); });
      await _load();
    } catch (error) { _showError(error); }
  }

  void _showError(Object error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }

  Future<void> _openProfile() async {
    final account = await ApiClient.instance.currentUser(refresh: true);
    if (!mounted || account == null) return;
    final name = TextEditingController(text: account['nome'] ?? '');
    final email = TextEditingController(text: account['email'] ?? '');
    final cpf = TextEditingController(text: account['cpf'] ?? '');
    final phone = TextEditingController(text: account['telefone'] ?? '');
    final address = TextEditingController(text: account['endereco'] ?? '');
    final vehicle = TextEditingController(text: account['caminhao'] ?? '');
    final password = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Meu perfil'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Minhas rotas', style: TextStyle(fontWeight: FontWeight.bold)),
          if (_routes.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Nenhuma rota atribu?da.')),
          ..._routes.map((route) => Card(margin: const EdgeInsets.symmetric(vertical: 4), child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            leading: const Icon(Icons.alt_route, color: Color(0xFF006B4F)),
            title: Text(route['nome']?.toString() ?? 'Rota'),
            subtitle: Text(((route['ruas'] as List?) ?? const []).join(', ')),
          ))),
          const Divider(height: 20),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome')),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail')),
          TextField(controller: cpf, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'CPF')),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone')),
          TextField(controller: address, decoration: const InputDecoration(labelText: 'Endere\u00e7o')),
          TextField(controller: vehicle, decoration: const InputDecoration(labelText: 'Ve\u00edculo')),
          TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Nova senha (opcional)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'support'), child: const Text('SUPORTE')),
          TextButton(onPressed: () => Navigator.pop(context, 'logout'), child: const Text('SAIR DA CONTA')),
          TextButton(onPressed: () => Navigator.pop(context, 'close'), child: const Text('FECHAR')),
          ElevatedButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('SALVAR')),
        ],
      ),
    );
    if (result == 'support' && mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportPage()));
    } else if (result == 'save') {
      try {
        final values = <String, dynamic>{'nome': name.text.trim(), 'email': email.text.trim(), 'cpf': cpf.text.replaceAll(RegExp(r'\D'), ''), 'telefone': phone.text.trim(), 'endereco': address.text.trim(), 'caminhao': vehicle.text.trim()};
        if (password.text.trim().isNotEmpty) values['senha'] = password.text.trim();
        await ApiClient.instance.updateProfile(values);
        motoristaLogadoGlobal = Motorista(nome: name.text.trim(), email: email.text.trim(), cpf: cpf.text.replaceAll(RegExp(r'\D'), ''), telefone: phone.text.trim(), endereco: address.text.trim(), caminhao: vehicle.text.trim(), senha: '');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Perfil atualizado.')));
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } else if (result == 'logout') {
      await _positionSubscription?.cancel();
      _matchTimer?.cancel();
      _matchingRunId = null;
      await ApiClient.instance.logout();
      motoristaLogadoGlobal = null;
      if (mounted) Navigator.pop(context);
    }
    name.dispose(); email.dispose(); cpf.dispose(); phone.dispose(); address.dispose(); vehicle.dispose(); password.dispose();
  }

  @override
  void dispose() { _positionSubscription?.cancel(); _matchTimer?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final driver = motoristaLogadoGlobal;
    return Scaffold(
      appBar: AppBar(title: const Text('Painel do motorista'), backgroundColor: const Color(0xFF006B4F), foregroundColor: Colors.white,
        actions: [IconButton(icon: const Icon(Icons.account_circle_outlined), tooltip: 'Meu perfil', onPressed: _openProfile)]),
      body: _loading ? const Center(child: CircularProgressIndicator(color: Color(0xFF006B4F))) : Column(children: [
        Card(margin: const EdgeInsets.all(12), child: ListTile(leading: const Icon(Icons.local_shipping, color: Color(0xFF006B4F), size: 36), title: Text(driver?.nome ?? 'Motorista'), subtitle: Text('Veículo: ${driver?.caminhao ?? "Não informado"}'))),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
        Builder(builder: (context) {
          final selectedRoute = _routes.cast<Map<String, dynamic>?>().firstWhere((route) => route?['id'] == _activeRun?['route_id'], orElse: () => null) ?? (_routes.isEmpty ? null : _routes.first);
          final planned = ((selectedRoute?['geometria'] as List?) ?? const []).map((point) => LatLng(((point as List)[0] as num).toDouble(), (point[1] as num).toDouble())).toList();
          final center = _position ?? (planned.isNotEmpty ? planned.first : null);
          final driveTrack = _roadTrack.length > 1 ? _roadTrack : _track;
          if (center == null) return const SizedBox.shrink();
          return SizedBox(height: 230, child: FlutterMap(mapController: _mapController, options: MapOptions(initialCenter: center, initialZoom: 15, initialCameraFit: planned.length > 1 ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(planned), padding: const EdgeInsets.all(28)) : null), children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.coleta_de_lixo'),
            if (planned.length > 1) PolylineLayer(polylines: [Polyline(points: planned, strokeWidth: 5, color: const Color(0xFF1E9C49))]),
            if (driveTrack.length > 1) PolylineLayer(polylines: [Polyline(points: driveTrack, strokeWidth: 4, color: const Color(0xFF2874D0))]),
            if (_position != null) MarkerLayer(markers: [Marker(point: _position!, width: 44, height: 44, child: const Icon(Icons.local_shipping, color: Color(0xFF006B4F), size: 36))]),
          ]));
        }),
        const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Align(alignment: Alignment.centerLeft, child: Text('Minhas rotas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
        Expanded(child: _routes.isEmpty ? const Center(child: Text('Nenhuma rota atribuída.')) : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: _routes.length, itemBuilder: (context, index) {
          final route = _routes[index];
          final active = _activeRun?['route_id'] == route['id'];
          return Card(child: ListTile(
            leading: Icon(active ? Icons.navigation : Icons.alt_route, color: const Color(0xFF006B4F)),
            title: Text(route['nome'] ?? ''),
            subtitle: Text('${(route['ruas'] as List? ?? []).join(', ')}\n${route['horario'] ?? ''}'),
            isThreeLine: true,
            trailing: active ? IconButton(icon: const Icon(Icons.stop_circle_outlined, color: Colors.red), tooltip: 'Finalizar coleta', onPressed: _finish) : IconButton(icon: const Icon(Icons.play_circle_outline, color: Color(0xFF006B4F)), tooltip: 'Iniciar coleta', onPressed: _activeRun == null ? () => _start(route) : null),
          ));
        })),
      ]),
    );
  }
}
