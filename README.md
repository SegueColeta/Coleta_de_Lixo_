# Segue Coleta

Aplicativo Flutter e API FastAPI para organizar as coletas municipais.

## Iniciar a API no Windows

Para iniciar com um clique duplo, execute `iniciar.bat` na pasta do projeto. Na primeira vez, ele cria `.venv`, instala as dependências e inicia a API. O administrador inicial de desenvolvimento é `admin@seguecoleta.local`, senha `Admin123!`.

Na pasta do projeto, abra o PowerShell e execute:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r api\requirements.txt
$env:SEGUE_INITIAL_ADMIN_EMAIL = "admin@seguecoleta.local"
$env:SEGUE_INITIAL_ADMIN_PASSWORD = "troque-por-uma-senha-forte"
$env:SEGUE_TOKEN_SECRET = "troque-por-um-segredo-longo-e-aleatorio"
uvicorn api.main:app --host 0.0.0.0 --port 8000
```

Abra `http://127.0.0.1:8000/docs` para consultar a documentação da API. A primeira execução cria o banco SQLite em `api/segue_coleta.db` e o administrador inicial informado nas variáveis de ambiente. As tabelas incluem usuários, rotas, percursos, posições GPS, pedidos especiais e notificações. O arquivo do banco é ignorado pelo Git.

O login de desenvolvimento criado por `iniciar.bat` deve ser trocado antes de qualquer uso fora da máquina local. Se o banco já existir sem esse administrador, o script não cria outro automaticamente.

## Conectar o aplicativo

O padrão `http://10.0.2.2:8000` atende ao emulador Android. Em um celular físico, use o IP local do computador que executa a API, por exemplo:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
```

O computador e o celular precisam estar na mesma rede, e o firewall deve permitir conexões na porta 8000. Em publicação, configure HTTPS e um segredo `SEGUE_TOKEN_SECRET` próprio. HTTP e tráfego sem TLS estão habilitados apenas para desenvolvimento local.

## Recursos disponíveis na API

- Cadastro de cidadão, login com token, sessão persistente, edição de perfil e gestão administrativa de acessos.
- Cadastro, atualização, desativação e exclusão de motoristas e rotas.
- Consulta de calendário por dia da semana.
- Início e finalização de percursos com recebimento do histórico de posições GPS.
- Solicitação e acompanhamento de coletas especiais, com resposta e agendamento pelo administrador.
- Publicação de avisos gerais ou direcionados a um cidadão.

O rastreamento usa a tela de mapa já existente com OpenStreetMap. O projeto não ativa serviços pagos do Google Maps. A posição é enviada enquanto o painel do motorista está aberto e o percurso está em andamento; localização em segundo plano ainda não está ativada.
