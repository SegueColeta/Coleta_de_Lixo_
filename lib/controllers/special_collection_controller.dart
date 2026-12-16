import 'package:flutter/material.dart';
import 'dart:convert';
import '../services/api_client.dart';

class SpecialCollectionController {
  // Controllers dos campos de texto
  final TextEditingController descricaoController = TextEditingController();
  final TextEditingController enderecoController = TextEditingController();
  final TextEditingController nomeController = TextEditingController();
  final TextEditingController telefoneController = TextEditingController();

  // Armazena a imagem selecionada em formato Base64
  String? imagemBase64;

  // Lista do histórico na memória
  List<Map<String, String>> historico = [];

  // Carrega o histórico
  Future<void> carregarHistorico() async {
    final pedidos = await ApiClient.instance.specialRequests();
    historico = await Future.wait(pedidos.map((item) async {
      var image = '${item['image_data'] ?? ''}';
      if (image.startsWith('blob:')) {
        try {
          image = base64Encode(await ApiClient.instance.specialRequestImage(int.parse('${item['id']}')));
        } catch (_) {
          image = '';
        }
      }
      return <String, String>{
        'id': '${item['id']}',
        'descricao': '${item['description'] ?? ''}',
        'endereco': '${item['address'] ?? ''}',
        'nome': '${item['citizen_name'] ?? ''}',
        'telefone': '${item['phone'] ?? ''}',
        'data': '${item['created_at'] ?? ''}',
        'imagem': image,
        'status': '${item['status'] ?? ''}',
        'resposta': '${item['response'] ?? ''}',
      };
    }));
  }

  // Salva uma nova solicitação
  Future<bool> salvarSolicitacao() async {
    if (descricaoController.text.trim().isEmpty) {
      return false;
    }

    await ApiClient.instance.createSpecialRequest(
      descricao: descricaoController.text,
      endereco: enderecoController.text,
      imagem: imagemBase64 ?? '',
    );

    limparCampos();
    await carregarHistorico();
    return true;
  }

  // Atualiza um registro do histórico
  Future<void> atualizarSolicitacao(int index, Map<String, String> dadosAtualizados) async {
    final id = int.parse(historico[index]['id']!);
    await ApiClient.instance.updateSpecialRequest(
      id, dadosAtualizados['descricao'] ?? '', dadosAtualizados['endereco'] ?? '', '',
    );
    await carregarHistorico();
  }

  // Apaga um item do histórico
  Future<void> deletarSolicitacao(int index) async {
    await ApiClient.instance.deleteSpecialRequest(int.parse(historico[index]['id']!));
    await carregarHistorico();
  }

  // Limpa os campos
  void limparCampos() {
    descricaoController.clear();
    enderecoController.clear();
    nomeController.clear();
    telefoneController.clear();
    imagemBase64 = null;
  }

  // Libera a memória
  void dispose() {
    descricaoController.dispose();
    enderecoController.dispose();
    nomeController.dispose();
    telefoneController.dispose();
  }
}
