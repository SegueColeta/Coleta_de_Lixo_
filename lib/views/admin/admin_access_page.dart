import 'package:flutter/material.dart';
import '../../services/api_client.dart';

class AdminAccessPage extends StatefulWidget {
  const AdminAccessPage({super.key});

  @override
  State<AdminAccessPage> createState() => _AdminAccessPageState();
}

class _AdminAccessPageState extends State<AdminAccessPage> {
  List<Map<String, dynamic>> _users = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final users = await ApiClient.instance.users();
      if (mounted) setState(() { _users = users; _error = null; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _create() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AccessFormDialog(),
    );
    if (values == null) return;
    try {
      await ApiClient.instance.createUser(values);
      await _load();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _edit(Map<String, dynamic> user) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AccessFormDialog(user: user),
    );
    if (values == null) return;
    try {
      await ApiClient.instance.updateUser(user['id'] as int, values);
      await _load();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _delete(Map<String, dynamic> user) async {
    try {
      await ApiClient.instance.deleteUser(user['id'] as int);
      await _load();
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: Color(0xFF006B4F)));
    return Column(children: [
      if (_error != null)
        Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
      Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(width: double.infinity, child: ElevatedButton.icon(
          onPressed: _create,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('NOVO ACESSO'),
        )),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: _users.isEmpty
              ? ListView(children: const [SizedBox(height: 100), Center(child: Text('Nenhuma conta cadastrada'))])
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _users.length,
                  itemBuilder: (context, index) {
                    final user = _users[index];
                    final role = user['tipo'] as String? ?? 'usuario';
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          role == 'adm' ? Icons.admin_panel_settings : role == 'motorista' ? Icons.local_shipping : Icons.person,
                          color: const Color(0xFF006B4F),
                        ),
                        title: Text(user['nome'] ?? ''),
                        subtitle: Text('${role.toUpperCase()} • ${user['email']}\n${user['ativo'] == true ? 'Ativo' : 'Desativado'}'),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) {
                            if (action == 'edit') _edit(user);
                            if (action == 'delete') _delete(user);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Editar')),
                            PopupMenuItem(value: 'delete', child: Text('Excluir')),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

class _AccessFormDialog extends StatefulWidget {
  final Map<String, dynamic>? user;
  const _AccessFormDialog({this.user});

  @override
  State<_AccessFormDialog> createState() => _AccessFormDialogState();
}

class _AccessFormDialogState extends State<_AccessFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _vehicle;
  late final TextEditingController _password;
  late String _role;
  late bool _active;

  bool get _editing => widget.user != null;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _name = TextEditingController(text: user?['nome'] ?? '');
    _email = TextEditingController(text: user?['email'] ?? '');
    _phone = TextEditingController(text: user?['telefone'] ?? '');
    _vehicle = TextEditingController(text: user?['caminhao'] ?? '');
    _password = TextEditingController();
    _role = user?['tipo'] as String? ?? 'motorista';
    _active = user?['ativo'] as bool? ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _vehicle.dispose();
    _password.dispose();
    super.dispose();
  }

  void _save() {
    final values = <String, dynamic>{
      'nome': _name.text.trim(),
      'email': _email.text.trim(),
      'telefone': _phone.text.trim(),
      'caminhao': _vehicle.text.trim(),
      'tipo': _role,
    };
    if (_editing) {
      values['ativo'] = _active;
      if (_password.text.isNotEmpty) values['senha'] = _password.text;
    } else {
      values['senha'] = _password.text;
    }
    Navigator.of(context).pop(values);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_editing ? 'Editar acesso' : 'Criar acesso'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nome')),
            TextField(controller: _email, decoration: const InputDecoration(labelText: 'E-mail ou CPF')),
            TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Telefone')),
            TextField(controller: _vehicle, decoration: const InputDecoration(labelText: 'Veículo (motorista)')),
            TextField(controller: _password, obscureText: true, decoration: InputDecoration(labelText: _editing ? 'Nova senha (opcional)' : 'Senha (mínimo 8 caracteres)')),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Perfil'),
              items: const [
                DropdownMenuItem(value: 'usuario', child: Text('Cidadão')),
                DropdownMenuItem(value: 'motorista', child: Text('Motorista')),
                DropdownMenuItem(value: 'adm', child: Text('Administrador')),
              ],
              onChanged: (value) { if (value != null) setState(() => _role = value); },
            ),
            if (_editing)
              SwitchListTile(title: const Text('Acesso ativo'), value: _active, onChanged: (value) => setState(() => _active = value)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: _save, child: Text(_editing ? 'SALVAR' : 'CRIAR')),
        ],
      );
}
