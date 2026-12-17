import 'package:flutter/material.dart';

import '../../models/app_state.dart';
import '../../services/api_client.dart';
import '../support/support_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.isDriver, this.onOpenRoutes});

  final bool isDriver;
  final VoidCallback? onOpenRoutes;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _cpf = TextEditingController();
  final _phone = TextEditingController();
  final _cep = TextEditingController();
  final _number = TextEditingController();
  final _address = TextEditingController();
  final _vehicle = TextEditingController();
  final _password = TextEditingController();
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _routes = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final account = await ApiClient.instance.currentUser(refresh: true);
      if (account == null) throw const ApiException('Sessão inválida. Entre novamente.');
      if (widget.isDriver) _routes = await ApiClient.instance.routes();
      _name.text = account['nome']?.toString() ?? '';
      _email.text = account['email']?.toString() ?? '';
      _cpf.text = account['cpf']?.toString() ?? '';
      _phone.text = account['telefone']?.toString() ?? '';
      _cep.text = account['cep']?.toString() ?? '';
      _number.text = account['numero']?.toString() ?? '';
      _address.text = account['endereco']?.toString() ?? '';
      _vehicle.text = account['caminhao']?.toString() ?? '';
      if (mounted) setState(() { _account = account; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _loading = false; });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final values = <String, dynamic>{
        'nome': _name.text.trim(),
        'email': _email.text.trim(),
        'cpf': _cpf.text.replaceAll(RegExp(r'\D'), ''),
        'telefone': _phone.text.trim(),
        'cep': _cep.text.replaceAll(RegExp(r'\D'), ''),
        'numero': _number.text.trim(),
        'endereco': _address.text.trim(),
      };
      if (widget.isDriver) values['caminhao'] = _vehicle.text.trim();
      if (_password.text.isNotEmpty) values['senha'] = _password.text;
      final updated = await ApiClient.instance.updateProfile(values);
      _password.clear();
      if (widget.isDriver) {
        motoristaLogadoGlobal = Motorista(
          nome: updated['nome'] ?? '', cpf: updated['cpf'] ?? '',
          caminhao: updated['caminhao'] ?? '', senha: '', email: updated['email'] ?? '',
          telefone: updated['telefone'] ?? '', endereco: updated['endereco'] ?? '',
          cep: updated['cep'] ?? '', numero: updated['numero'] ?? '',
        );
      } else {
        usuarioLogadoGlobal = UsuarioCidadao(
          nome: updated['nome'] ?? '', email: updated['email'] ?? '', cpf: updated['cpf'] ?? '',
          telefone: updated['telefone'] ?? '', endereco: updated['endereco'] ?? '',
          cep: updated['cep'] ?? '', numero: updated['numero'] ?? '',
        );
      }
      if (mounted) {
        setState(() => _account = updated);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Perfil atualizado.')));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    await ApiClient.instance.logout();
    motoristaLogadoGlobal = null;
    usuarioLogadoGlobal = null;
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _openSupport() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportPage()));
  }

  Widget _field(String label, TextEditingController controller, {TextInputType? keyboardType, bool obscure = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  void dispose() {
    _name.dispose(); _email.dispose(); _cpf.dispose(); _phone.dispose();
    _cep.dispose(); _number.dispose(); _address.dispose(); _vehicle.dispose(); _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isDriver ? 'Perfil do motorista' : 'Meu perfil';
    return Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: const Color(0xFF006B4F), foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _account == null
              ? const Center(child: Text('Não foi possível carregar o perfil.'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _field('Nome', _name),
                          _field('E-mail', _email, keyboardType: TextInputType.emailAddress),
                          _field('CPF', _cpf, keyboardType: TextInputType.number),
                          _field('Telefone', _phone, keyboardType: TextInputType.phone),
                          _field('CEP', _cep, keyboardType: TextInputType.number),
                          _field('Número da casa', _number, keyboardType: TextInputType.streetAddress),
                          _field('Endereço (rua e bairro)', _address),
                          if (widget.isDriver) _field('Veículo', _vehicle),
                          _field('Nova senha (opcional)', _password, obscure: true),
                          FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                            label: const Text('Salvar dados'),
                          ),
                        ]),
                      ),
                    ),
                    if (widget.isDriver) ...[
                      const Padding(padding: EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text('Minhas rotas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                      if (_routes.isEmpty) const Card(child: ListTile(title: Text('Nenhuma rota atribuída.'))),
                      ..._routes.map((route) => Card(child: ListTile(
                        leading: const Icon(Icons.alt_route, color: Color(0xFF006B4F)),
                        title: Text(route['nome']?.toString() ?? 'Rota'),
                        subtitle: Text(((route['ruas'] as List?) ?? const []).join(', ')),
                      ))),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onOpenRoutes,
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('Abrir painel das rotas'),
                      ),
                    ],
                    Card(child: ListTile(
                      leading: const Icon(Icons.support_agent, color: Color(0xFF006B4F)),
                      title: const Text('Atendimento e suporte'),
                      subtitle: const Text('Envie uma mensagem para a administração.'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openSupport,
                    )),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _logout,
                      icon: const Icon(Icons.logout),
                      label: const Text('Sair da conta'),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                    ),
                  ],
                ),
    );
  }
}
