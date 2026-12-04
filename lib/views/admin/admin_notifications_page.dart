import 'package:flutter/material.dart';
import '../../services/api_client.dart';

class AdminNotificationsPage extends StatefulWidget {
  const AdminNotificationsPage({super.key});
  @override
  State<AdminNotificationsPage> createState() => _AdminNotificationsPageState();
}

class _AdminNotificationsPageState extends State<AdminNotificationsPage> {
  List<Map<String, dynamic>> _requests = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final data = await ApiClient.instance.specialRequests();
      if (mounted) setState(() { _requests = data; _error = null; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _respond(Map<String, dynamic> request) async {
    final response = TextEditingController(text: request['response']);
    final schedule = TextEditingController(text: request['scheduled_for']);
    var state = request['status'] as String? ?? 'recebida';
    final values = await showDialog<Map<String, String>>(context: context, builder: (context) => StatefulBuilder(builder: (context, setDialog) => AlertDialog(
      title: const Text('Atualizar coleta especial'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Solicitante: ${request['citizen_name'] ?? ''}'),
        Text('Endereço: ${request['address'] ?? ''}'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: state, decoration: const InputDecoration(labelText: 'Situação'),
          items: const [DropdownMenuItem(value: 'recebida', child: Text('Recebida')), DropdownMenuItem(value: 'em_analise', child: Text('Em análise')), DropdownMenuItem(value: 'agendada', child: Text('Agendada')), DropdownMenuItem(value: 'concluida', child: Text('Concluída'))],
          onChanged: (value) { if (value != null) setDialog(() => state = value); }),
        TextField(controller: schedule, decoration: const InputDecoration(labelText: 'Agendamento (opcional)')),
        TextField(controller: response, maxLines: 3, decoration: const InputDecoration(labelText: 'Resposta para o cidadão')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
        ElevatedButton(onPressed: () => Navigator.pop(context, {'status': state, 'resposta': response.text.trim(), 'agendada_para': schedule.text.trim()}), child: const Text('SALVAR'))],
    )));
    response.dispose(); schedule.dispose();
    if (values == null) return;
    try { await ApiClient.instance.answerSpecialRequest(request['id'] as int, values); await _load(); }
    catch (error) { _showError(error); }
  }

  Future<void> _publishNotice() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final result = await showDialog<List<String>>(context: context, builder: (context) => AlertDialog(
      title: const Text('Publicar aviso'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: title, decoration: const InputDecoration(labelText: 'Título')), TextField(controller: body, maxLines: 3, decoration: const InputDecoration(labelText: 'Mensagem'))]),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')), ElevatedButton(onPressed: () => Navigator.pop(context, [title.text.trim(), body.text.trim()]), child: const Text('PUBLICAR'))],
    ));
    title.dispose(); body.dispose();
    if (result == null || result.any((value) => value.isEmpty)) return;
    try { await ApiClient.instance.publishNotification(result[0], result[1]); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aviso publicado.'))); }
    catch (error) { _showError(error); }
  }

  void _showError(Object error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: Color(0xFF006B4F)));
    return Column(children: [
      if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
      Padding(padding: const EdgeInsets.all(12), child: SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _publishNotice, icon: const Icon(Icons.campaign_outlined), label: const Text('PUBLICAR AVISO')))),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Align(alignment: Alignment.centerLeft, child: Text('Solicitações especiais', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
      Expanded(child: RefreshIndicator(onRefresh: _load, child: _requests.isEmpty
        ? ListView(children: const [SizedBox(height: 100), Center(child: Text('Nenhuma solicitação recebida'))])
        : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: _requests.length, itemBuilder: (context, index) {
          final item = _requests[index];
          return Card(child: ListTile(
            title: Text(item['description'] ?? 'Coleta especial'),
            subtitle: Text('${item['citizen_name'] ?? ''} • ${item['phone'] ?? ''}\n${item['address'] ?? ''}\n${item['status']}${(item['response'] ?? '').isEmpty ? '' : ' • ${item['response']}'}'),
            isThreeLine: true, trailing: const Icon(Icons.edit_outlined, color: Color(0xFF006B4F)), onTap: () => _respond(item),
          ));
        }))),
    ]);
  }
}
