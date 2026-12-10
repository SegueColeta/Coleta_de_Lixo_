# Segue Coleta

Aplicativo Flutter para organizar coletas municipais. A API FastAPI está separada em `..\Api`.

## Iniciar

Na pasta deste projeto, execute `iniciar.bat` ou abra `..\Api\iniciar.bat`. A primeira execução cria o ambiente Python e instala as dependências. A API fica em `http://127.0.0.1:8000`; sua documentação fica em `http://127.0.0.1:8000/docs`.

O banco SQLite fica em `..\Api\segue_coleta.db`, junto da API, e persiste quando o servidor é encerrado. Para visualizar as tabelas, abra esse arquivo com um navegador SQLite. As senhas são guardadas como hashes, não em texto legível.

O administrador de desenvolvimento criado na primeira inicialização é `admin@seguecoleta.local`, senha `Admin123!`. A troca dessa senha para qualquer ambiente fora de desenvolvimento é necessária.

## Conectar o aplicativo

O emulador Android usa por padrão `http://10.0.2.2:8000`. Em um celular na mesma rede Wi-Fi do PC, descubra o IPv4 do PC com `ipconfig` e execute:

```powershell
flutter run --dart-define=API_BASE_URL=http://IP_DO_PC:8000
```

Por USB, com depuração USB ativada e o celular autorizado, use `adb reverse tcp:8000 tcp:8000` e execute:

```powershell
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

## Recursos

- Cadastro e login de cidadãos e gestão administrativa de acessos.
- Cadastro de motoristas e rotas, calendário e acompanhamento.
- Início e finalização de percursos com histórico de posições GPS.
- Solicitações de coletas especiais e notificações.

## Painel administrativo

A administração foi separada do app e fica no site React da pasta `Site`. Na primeira execução, abra essa pasta no VS Code e rode `npm install`; depois inicie com `npm run dev`. O terminal imprime o endereço para abrir no navegador. O site usa a mesma API e as mesmas contas do app.

O rastreamento GPS é enviado enquanto o painel do motorista está aberto e a coleta está ativa. Localização em segundo plano ainda não está ativada.
