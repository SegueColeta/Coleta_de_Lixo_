// Modelo do Cidadão
class UsuarioCidadao {
  final String nome;
  final String email;
  final String cpf;
  final String endereco;
  final String telefone;
  final String cep;
  final String numero;

  UsuarioCidadao({
    required this.nome,
    required this.email,
    this.cpf = '',
    this.cep = '',
    this.numero = '',
    required this.endereco,
    required this.telefone,
  });
}

// Modelo do Motorista
class Motorista {
  final String id;
  final String nome;
  final String cpf;
  final String caminhao;
  final String senha;
  final String email;

  Motorista({
    required this.nome,
    required this.cpf,
    required this.caminhao,
    required this.senha,
    this.id = '',
    this.email = '',
    this.telefone = '',
    this.endereco = '',
    this.cep = '',
    this.numero = '',
  });
  final String telefone;
  final String endereco;
  final String cep;
  final String numero;
}

// Modelo de Rota unificado
class Rota {
  final String id;
  final String nome;
  final String ruas;
  final String horario;
  final DateTime? dataExata;
  final String motoristaNome;
  final String motoristaCpf;
  final String bairro;
  final List<int> diasSemana;

  Rota({
    required this.id,
    required this.nome,
    required this.ruas,
    required this.horario,
    this.dataExata,
    required this.motoristaNome,
    required this.motoristaCpf,
    this.bairro = '',
    this.diasSemana = const [],
  });
}

// Estado Global da Aplicação
UsuarioCidadao? usuarioLogadoGlobal;

// Guarda o motorista atualmente conectado no app
Motorista? motoristaLogadoGlobal;

// Lista de Rotas Globais acessível por todo o app
List<Rota> listaRotasGlobais = [
  Rota(
    id: 'rota_exemplo_1',
    nome: 'magano',
    ruas: 'Rua francisco branco',
    horario: '9/9 às 23:01',
    motoristaNome: 'Carlos Silva',
    motoristaCpf: '12345678900',
  )
];

// Lista de Motoristas Globais cadastrados
List<Motorista> listaMotoristasGlobais = [
  Motorista(
    nome: 'Carlos Silva',
    cpf: '12345678900',
    caminhao: 'Caminhão 01 - Voltz',
    senha: '123',
  ),
  Motorista(
    nome: 'João Santos',
    cpf: '98765432100',
    caminhao: 'Caminhão 02 - MB',
    senha: '123',
  ),
];

// Mapeamento auxiliar de dias
final Map<String, int> diasSemanaMap = {
  'dom': DateTime.sunday,
  'domingo': DateTime.sunday,
  'seg': DateTime.monday,
  'segunda': DateTime.monday,
  'ter': DateTime.tuesday,
  'terca': DateTime.tuesday,
  'terça': DateTime.tuesday,
  'qua': DateTime.wednesday,
  'quarta': DateTime.wednesday,
  'qui': DateTime.thursday,
  'quinta': DateTime.thursday,
  'sex': DateTime.friday,
  'sexta': DateTime.friday,
  'sab': DateTime.saturday,
  'sábado': DateTime.saturday,
  'sabado': DateTime.saturday,
};
