import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/app_state.dart';
import 'admin_notifications_page.dart';
import 'admin_access_page.dart';
import '../../services/api_client.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({Key? key}) : super(key: key);

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _opcaoSelecionada = 0;
  bool _carregandoDados = true;
  String? _erroDados;

  // Controllers para Cadastro de Rota
  final TextEditingController _nomeRotaController = TextEditingController();
  final TextEditingController _bairroController = TextEditingController();
  final TextEditingController _ruasController = TextEditingController();
  DateTime? _dataHoraSelecionada;
  Motorista? _motoristaSelecionadoParaRota;

  // Controllers para Cadastro de Motorista
  final TextEditingController _nomeMotoristaController = TextEditingController();
  final TextEditingController _cpfController = TextEditingController();
  final TextEditingController _caminhaoController = TextEditingController();
  final TextEditingController _senhaController = TextEditingController();

  List<Map<String, dynamic>> _locaisAtivos = [];
  final Map<int, List<LatLng>> _percursosAtivos = {};
  final MapController _mapAcompanhamentoController = MapController();
  Timer? _timerLocalizacao;

  @override
  void initState() {
    super.initState();
    _carregarDadosApi();
  }

  Future<void> _carregarDadosApi() async {
    try {
      final results = await Future.wait([ApiClient.instance.users(), ApiClient.instance.routes()]);
      final usuarios = results[0];
      final rotasApi = results[1];
      final motoristas = usuarios.where((item) => item['tipo'] == 'motorista' && item['ativo'] == true).toList();
      listaMotoristasGlobais = motoristas.map((item) => Motorista(
        id: '${item['id']}', email: '${item['email']}', nome: '${item['nome']}',
        cpf: '${item['email']}', caminhao: '${item['caminhao'] ?? ''}', senha: '',
      )).toList();
      listaRotasGlobais = rotasApi.map((item) {
        final driver = motoristas.where((m) => m['id'] == item['motorista_id']).toList();
        return Rota(
          id: '${item['id']}', nome: '${item['nome']}', ruas: (item['ruas'] as List).join(', '),
          horario: '${item['horario']}', motoristaNome: driver.isEmpty ? '' : '${driver.first['nome']}',
          motoristaCpf: driver.isEmpty ? '' : '${driver.first['email']}',
          bairro: '${item['bairro'] ?? ''}', diasSemana: List<int>.from(item['dias_semana'] ?? const []),
        );
      }).toList();
      if (mounted) setState(() { _carregandoDados = false; _erroDados = null; });
    } catch (error) {
      if (mounted) setState(() { _carregandoDados = false; _erroDados = error.toString(); });
    }
  }

  Future<void> _atualizarLocalizacoes() async {
    try {
      final locations = await ApiClient.instance.activeTruckLocations();
      final histories = await Future.wait(locations.map((item) => ApiClient.instance.locationHistory(item['run_id'] as int)));
      if (!mounted) return;
      final shouldCenter = _locaisAtivos.isEmpty && locations.isNotEmpty;
      setState(() {
        _locaisAtivos = locations;
        _percursosAtivos
          ..clear()
          ..addEntries(List.generate(locations.length, (index) {
            final points = histories[index].map((point) => LatLng((point['latitude'] as num).toDouble(), (point['longitude'] as num).toDouble())).toList();
            return MapEntry(locations[index]['run_id'] as int, points);
          }));
      });
      if (shouldCenter) {
        final first = locations.first;
        _mapAcompanhamentoController.move(LatLng((first['latitude'] as num).toDouble(), (first['longitude'] as num).toDouble()), 15);
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  void dispose() {
    _timerLocalizacao?.cancel();
    _nomeRotaController.dispose();
    _bairroController.dispose();
    _ruasController.dispose();
    _nomeMotoristaController.dispose();
    _cpfController.dispose();
    _caminhaoController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  // Selecionar Data e Hora para Rota
  Future<DateTime?> _selecionarDataHora(BuildContext context, [DateTime? inicial]) async {
    final DateTime? data = await showDatePicker(
      context: context,
      initialDate: inicial ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2030),
    );

    if (data != null) {
      final TimeOfDay? hora = await showTimePicker(
        context: context,
        initialTime: inicial != null ? TimeOfDay.fromDateTime(inicial) : TimeOfDay.now(),
      );

      if (hora != null) {
        return DateTime(
          data.year,
          data.month,
          data.day,
          hora.hour,
          hora.minute,
        );
      }
    }
    return inicial;
  }

  // Cadastra a rota no banco compartilhado pela API.
  Future<void> _cadastrarRota() async {
    if (_nomeRotaController.text.trim().isEmpty || _bairroController.text.trim().isEmpty || _ruasController.text.trim().isEmpty || _motoristaSelecionadoParaRota == null || _dataHoraSelecionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe nome, ruas, motorista e dia da coleta.')));
      return;
    }
    if (_motoristaSelecionadoParaRota!.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Este motorista ainda n\u00e3o possui acesso pela API.')));
      return;
    }
    try {
      final selected = _dataHoraSelecionada;
      final time = selected == null ? '' : '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
      await ApiClient.instance.createRoute({
        'nome': _nomeRotaController.text.trim(),
        'bairro': _bairroController.text.trim(),
        'ruas': _ruasController.text.split(',').map((value) => value.trim()).where((value) => value.isNotEmpty).toList(),
        'dias_semana': selected == null ? <int>[] : <int>[selected.weekday],
        'horario': time,
        'motorista_id': int.parse(_motoristaSelecionadoParaRota!.id),
        'ativo': true,
      });
      _nomeRotaController.clear();
      _bairroController.clear();
      _ruasController.clear();
      _dataHoraSelecionada = null;
      _motoristaSelecionadoParaRota = null;
      await _carregarDadosApi();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rota salva para todos os usu?rios.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  // MODAL PARA EDITAR ROTA (Mudar motorista, ruas, horários)
  void _abrirModalEditarRota(Rota rotaOriginal, int index) {
    final editNomeCtrl = TextEditingController(text: rotaOriginal.nome);
    final editRuasCtrl = TextEditingController(text: rotaOriginal.ruas);
    final editBairroCtrl = TextEditingController(text: rotaOriginal.bairro);
    DateTime? editDataHora = rotaOriginal.dataExata;
    
    // Procura motorista atual da rota na lista global
    Motorista? editMotorista = listaMotoristasGlobais.firstWhere(
      (m) => m.cpf == rotaOriginal.motoristaCpf,
      orElse: () => listaMotoristasGlobais.isNotEmpty ? listaMotoristasGlobais.first : Motorista(nome: '', cpf: '', caminhao: '', senha: ''),
    );
    if (editMotorista.cpf.isEmpty) editMotorista = null;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Editar Rota', style: TextStyle(color: Color(0xFF1E9C49), fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: editNomeCtrl,
                      decoration: const InputDecoration(labelText: 'Nome da Rota', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: editRuasCtrl,
                      decoration: const InputDecoration(labelText: 'Ruas Atendidas', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: editBairroCtrl, decoration: const InputDecoration(labelText: 'Bairro', border: OutlineInputBorder())),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<Motorista>(
                      value: editMotorista,
                      decoration: const InputDecoration(
                        labelText: 'Reatribuir Motorista',
                        border: OutlineInputBorder(),
                      ),
                      items: listaMotoristasGlobais.map((m) {
                        return DropdownMenuItem<Motorista>(
                          value: m,
                          child: Text('${m.nome} (${m.caminhao})'),
                        );
                      }).toList(),
                      onChanged: (novo) {
                        setModalState(() => editMotorista = novo);
                      },
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () async {
                        final novaData = await _selecionarDataHora(context, editDataHora);
                        if (novaData != null) {
                          setModalState(() => editDataHora = novaData);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month, color: Color(0xFF1E9C49)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                editDataHora == null
                                    ? 'Selecionar Data/Hora'
                                    : '${editDataHora!.day}/${editDataHora!.month} às ${editDataHora!.hour}:${editDataHora!.minute.toString().padLeft(2, '0')}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('CANCELAR', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF006B4F)),
                  onPressed: () async {
                    if (editNomeCtrl.text.trim().isEmpty || editBairroCtrl.text.trim().isEmpty || editRuasCtrl.text.trim().isEmpty) return;
                    try {
                      final time = editDataHora == null ? rotaOriginal.horario : '${editDataHora!.hour.toString().padLeft(2, '0')}:${editDataHora!.minute.toString().padLeft(2, '0')}';
                      await ApiClient.instance.updateRoute(int.parse(rotaOriginal.id), {
                        'nome': editNomeCtrl.text.trim(), 'bairro': editBairroCtrl.text.trim(),
                        'ruas': editRuasCtrl.text.split(',').map((value) => value.trim()).where((value) => value.isNotEmpty).toList(),
                        'dias_semana': editDataHora == null ? rotaOriginal.diasSemana : <int>[editDataHora!.weekday],
                        'horario': time, 'motorista_id': editMotorista == null ? null : int.parse(editMotorista!.id), 'ativo': true,
                      });
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      await _carregarDadosApi();
                    } catch (error) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
                    }
                  },
                  child: const Text('SALVAR', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Cria a conta de motorista no servi?o compartilhado.
  Future<void> _cadastrarMotorista() async {
    if (_nomeMotoristaController.text.trim().isEmpty || _cpfController.text.trim().isEmpty || _caminhaoController.text.trim().isEmpty || _senhaController.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preencha os dados. A senha deve ter pelo menos 8 caracteres.')));
      return;
    }
    try {
      await ApiClient.instance.createUser({
        'nome': _nomeMotoristaController.text.trim(),
        'email': _cpfController.text.replaceAll(RegExp(r'\D'), ''),
        'senha': _senhaController.text,
        'telefone': '', 'endereco': '', 'tipo': 'motorista',
        'caminhao': _caminhaoController.text.trim(),
      });
      _nomeMotoristaController.clear(); _cpfController.clear(); _caminhaoController.clear(); _senhaController.clear();
      await _carregarDadosApi();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Motorista cadastrado.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  // MODAL PARA EDITAR MOTORISTA
  void _abrirModalEditarMotorista(Motorista motorista, int index) {
    final name = TextEditingController(text: motorista.nome);
    final cpf = TextEditingController(text: motorista.cpf);
    final truck = TextEditingController(text: motorista.caminhao);
    final password = TextEditingController();
    showDialog(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Editar motorista'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome')),
        TextField(controller: cpf, decoration: const InputDecoration(labelText: 'CPF')),
        TextField(controller: truck, decoration: const InputDecoration(labelText: 'Caminh?o')),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Nova senha (opcional)')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('CANCELAR')),
        ElevatedButton(onPressed: () async {
          try {
            final values = <String, dynamic>{'nome': name.text.trim(), 'email': cpf.text.replaceAll(RegExp(r'\D'), ''), 'caminhao': truck.text.trim()};
            if (password.text.isNotEmpty) values['senha'] = password.text;
            await ApiClient.instance.updateUser(int.parse(motorista.id), values);
            if (!dialogContext.mounted) return;
            Navigator.pop(dialogContext);
            await _carregarDadosApi();
          } catch (error) {
            if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(error.toString())));
          }
        }, child: const Text('SALVAR'))],
    )).then((_) { name.dispose(); cpf.dispose(); truck.dispose(); password.dispose(); });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF8FB),
      appBar: AppBar(
        iconTheme: const IconThemeData( color: Colors.white),
        backgroundColor: const Color(0xFF006B4F),


        title: const Text('Painel Administrativo',
        style: TextStyle(color:Colors.white)
      ),
        elevation: 0,
      ),
      body: _carregandoDados
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF006B4F)))
          : Column(
        children: [
          if (_erroDados != null)
            MaterialBanner(
              content: Text(_erroDados!),
              actions: [TextButton(onPressed: _carregarDadosApi, child: const Text('TENTAR NOVAMENTE'))],
            ),
          Container(
            color: const Color(0xFF006B4F),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildBotaoAba(0, 'Rotas', Icons.alt_route),
                  _buildBotaoAba(1, 'Motoristas', Icons.person_add),
                  _buildBotaoAba(2, 'Acompanhamento', Icons.map),
                  _buildBotaoAba(3, 'Notificações', Icons.notifications),
                  _buildBotaoAba(4, 'Acessos', Icons.manage_accounts),
                ],
              ),
            ),
          ),
          Expanded(
            child: _opcaoSelecionada == 0
                ? _buildTelaRotas()
                : _opcaoSelecionada == 1
                    ? _buildTelaMotoristas()
                    : _opcaoSelecionada == 2
                        ? _buildTelaAcompanhamento()
                        : _opcaoSelecionada == 3
                            ? const AdminNotificationsPage()
                            : const AdminAccessPage(),
          ),
        ],
      ),
    );
  }

  Widget _buildBotaoAba(int index, String titulo, IconData icone) {
    bool selecionado = _opcaoSelecionada == index;
    return GestureDetector(
      onTap: () {
        setState(() => _opcaoSelecionada = index);
        _timerLocalizacao?.cancel();
        if (index == 2) {
          _atualizarLocalizacoes();
          _timerLocalizacao = Timer.periodic(const Duration(seconds: 10), (_) => _atualizarLocalizacoes());
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selecionado ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(icone, color: selecionado ? const Color(0xFF006B4F) : Colors.white, size: 18),
            const SizedBox(width: 6),
            Text(
              titulo,
              style: TextStyle(
                color: selecionado ? const Color(0xFF006B4F) : Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ABA 1: CADASTRO E EDIÇÃO DE ROTAS
  Widget _buildTelaRotas() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cadastrar Nova Rota',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF006B4F)),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nomeRotaController,
            decoration: InputDecoration(
              hintText: 'Nome da Rota (Ex: Rota Helder Cordeiro)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _bairroController, decoration: InputDecoration(hintText: 'Bairro atendido', border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14))),
          const SizedBox(height: 12),
          TextField(
            controller: _ruasController,
            decoration: InputDecoration(
              hintText: 'Ruas Atendidas (Ex: Av. Santo Antônio, Centro...)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
          const SizedBox(height: 12),

          // SELETOR DO MOTORISTA DA ROTA
          DropdownButtonFormField<Motorista>(
            value: _motoristaSelecionadoParaRota,
            decoration: InputDecoration(
              hintText: 'Selecione o Motorista Responsável',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              prefixIcon: const Icon(Icons.person, color: Color(0xFF006B4F)),
            ),
            items: listaMotoristasGlobais.map((motorista) {
              return DropdownMenuItem<Motorista>(
                value: motorista,
                child: Text('${motorista.nome} (${motorista.caminhao})'),
              );
            }).toList(),
            onChanged: (motorista) {
              setState(() {
                _motoristaSelecionadoParaRota = motorista;
              });
            },
          ),
          const SizedBox(height: 12),

          // SELETOR DE DATA E HORA
          InkWell(
            onTap: () async {
              final data = await _selecionarDataHora(context);
              if (data != null) {
                setState(() => _dataHoraSelecionada = data);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month, color: Color(0xFF006B4F)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _dataHoraSelecionada == null
                          ? 'Clique para selecionar Data e Hora'
                          : 'Data/Hora: ${_dataHoraSelecionada!.day}/${_dataHoraSelecionada!.month} às ${_dataHoraSelecionada!.hour}:${_dataHoraSelecionada!.minute.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        color: _dataHoraSelecionada == null ? Colors.grey.shade700 : Colors.black,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, color: Colors.grey),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF006B4F),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: _cadastrarRota,
              child: const Text('CADASTRAR ROTA', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const Text('Rotas Ativas Cadastradas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          listaRotasGlobais.isEmpty
              ? const Text('Nenhuma rota cadastrada no momento.', style: TextStyle(color: Colors.grey))
              : ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: listaRotasGlobais.length,
                  itemBuilder: (context, index) {
                    final rota = listaRotasGlobais[index];
                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        leading: const Icon(Icons.alt_route, color: Color(0xFF006B4F), size: 30),
                        title: Text(rota.nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${rota.bairro} • ${rota.ruas}\n'
                          'Motorista: ${rota.motoristaNome}\n'
                          'Horário: ${rota.horario}',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              tooltip: 'Editar Rota',
                              onPressed: () => _abrirModalEditarRota(rota, index),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              tooltip: 'Excluir Rota',
                              onPressed: () async {
                                try {
                                  await ApiClient.instance.deleteRoute(int.parse(rota.id));
                                  await _carregarDadosApi();
                                } catch (error) {
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }

  // ABA 2: CADASTRO E EDIÇÃO DE MOTORISTAS
  Widget _buildTelaMotoristas() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cadastrar Motorista',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF006B4F)),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nomeMotoristaController,
            decoration: InputDecoration(
              hintText: 'Nome do Motorista',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cpfController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: 'CPF do Motorista (Somente Números)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _caminhaoController,
            decoration: InputDecoration(
              hintText: 'Número / Nome do Caminhão',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _senhaController,
            obscureText: true,
            decoration: InputDecoration(
              hintText: 'Senha de Acesso do Motorista',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF006B4F),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: _cadastrarMotorista,
              child: const Text('CADASTRAR MOTORISTA', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const Text('Motoristas Cadastrados', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          listaMotoristasGlobais.isEmpty
              ? const Text('Nenhum motorista cadastrado.', style: TextStyle(color: Colors.grey))
              : ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: listaMotoristasGlobais.length,
                  itemBuilder: (context, index) {
                    final motorista = listaMotoristasGlobais[index];
                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        leading: const Icon(Icons.person, color: Color(0xFF1E9C49), size: 30),
                        title: Text(motorista.nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('CPF: ${motorista.cpf}\nCaminhão: ${motorista.caminhao}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              tooltip: 'Editar Motorista',
                              onPressed: () => _abrirModalEditarMotorista(motorista, index),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              tooltip: 'Excluir Motorista',
                              onPressed: () async {
                                try {
                                  await ApiClient.instance.deleteUser(int.parse(motorista.id));
                                  await _carregarDadosApi();
                                } catch (error) {
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }

  // Acompanhamento em tempo real das coletas ativas.
  Widget _buildTelaAcompanhamento() {
    final center = _locaisAtivos.isEmpty
        ? const LatLng(-8.8828, -36.4967)
        : LatLng((_locaisAtivos.first['latitude'] as num).toDouble(), (_locaisAtivos.first['longitude'] as num).toDouble());
    final markers = _locaisAtivos.map((item) => Marker(
      width: 150, height: 72,
      point: LatLng((item['latitude'] as num).toDouble(), (item['longitude'] as num).toDouble()),
      child: Tooltip(
        message: '${item['route_name']} • ${item['driver_name']}',
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.local_shipping, color: Color(0xFF006B4F), size: 36),
          Container(
            constraints: const BoxConstraints(maxWidth: 145),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5)),
            child: Text('${item['driver_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    )).toList();
    final lines = _percursosAtivos.values
        .where((points) => points.length > 1)
        .map((points) => Polyline(points: points, strokeWidth: 4, color: const Color(0xFF1E9C49)))
        .toList();
    return Stack(children: [
      FlutterMap(mapController: _mapAcompanhamentoController, options: MapOptions(initialCenter: center, initialZoom: 14), children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.coleta_de_lixo'),
        if (lines.isNotEmpty) PolylineLayer(polylines: lines),
        MarkerLayer(markers: markers),
      ]),
      Positioned(top: 12, left: 12, right: 12, child: Card(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(child: Text(_locaisAtivos.isEmpty ? 'Nenhum motorista est\u00e1 compartilhando localiza\u00e7\u00e3o neste momento.' : '${_locaisAtivos.length} coleta(s) em andamento', style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(onPressed: _atualizarLocalizacoes, icon: const Icon(Icons.refresh, color: Color(0xFF006B4F)), tooltip: 'Atualizar mapa'),
        ]),
      ))),
    ]);
  }

}
