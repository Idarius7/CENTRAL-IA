# Central IA

Uma equipe de seis funcionários virtuais. Cada área tem chat com Gemini, ação própria e integração autorizada, além de catálogo e base de conhecimento compartilhados.

| Funcionário | Fluxo conectado |
| --- | --- |
| Administrativo | Organiza anotações com Gemini e cria um documento no Drive |
| Atendimento | Recebe e responde via WhatsApp Cloud API e agenda no Google Agenda após verificar disponibilidade |
| Vendas | Recebe leads encaminhados do WhatsApp e cria rascunhos personalizados no Gmail |
| Comercial | Calcula propostas por quantidade e preço do catálogo e cria o documento para revisão |
| Marketing | Gera campanhas com Gemini e cria documentos no Google Drive |
| Produtos | Mantém catálogo e estoque na Central e exporta preços e estoque ao Google Sheets |

## Publicação

No Cloudflare Workers & Pages, importe o repositório e escolha o plano Free. Use a raiz do repositório, deixe o comando de build vazio e configure `npx wrangler deploy` como comando de publicação. A configuração em `wrangler.toml` serve a interface e encaminha as rotas de API ao Worker. A URL pública do Worker será usada no Google e na Meta.

## Banco e Gemini

1. No projeto gratuito do Supabase, execute `schema.sql` pelo SQL Editor. Use `public.central_members` para a equipe operadora da Central. O comando de inclusão é `insert into public.central_members (user_id) values ('UUID_DO_OPERADOR') on conflict do nothing;`.
2. No Worker, configure `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `CENTRAL_ALLOWED_EMAILS` e o secret `SUPABASE_SERVICE_ROLE_KEY` (chave secreta moderna sb_secret_ do Supabase, usada somente no servidor). O acesso ao painel é restrito aos usuários da equipe.
3. No Google AI Studio, use uma chave de um projeto com cota gratuita e configure o secret `GEMINI_API_KEY` e a variável `GEMINI_MODEL`. A Central mantém essa chave no servidor e a usa para a IA dos seis funcionários. O limite interno do piloto é de 30 chamadas diárias UTC somando os usuários, ações e canais. Use dados fictícios no ambiente gratuito.
4. Entre em Integrações e cadastre produtos e conteúdo fictício antes dos testes.

## Ativar uma conta de cliente

1. Para uma instalação existente, aplique `005_client_accounts.sql` antes de ativar a opção `CENTRAL_CUSTOMER_ACCOUNTS=true` no Worker. A equipe operadora continua sendo identificada por `CENTRAL_ALLOWED_EMAILS` e `public.central_members`.
2. Crie a conta em Supabase Authentication e insira seu UUID no SQL Editor com `insert into public.central_client_workspaces (user_id) values ('UUID_DO_CLIENTE') on conflict do nothing;`. Cada conta de cliente tem um espaço individual. Para suspender uma conta, defina `active = false` na linha correspondente.
3. Com o cadastro ativo, os seis funcionários usam a IA da Central. Cada conta de cliente pode consumir até 12 das 30 chamadas diárias do piloto. A cota inclui chat e geração de texto nas ações externas. O modo de texto revisado usa o texto já aprovado.
4. A conta Google é opcional e dá acesso aos documentos, planilhas, agenda e rascunhos da própria empresa. Enquanto o app OAuth do Google estiver em teste, inclua a conta Google autorizada em **Test users** no projeto OAuth. Os canais WhatsApp e Telegram do piloto atual são da equipe operadora.

## Google Workspace com botão de conexão

1. No Google Cloud, habilite Drive API, Gmail API, Sheets API e Calendar API. Crie um cliente OAuth do tipo **Aplicativo da Web**. No ambiente de teste, adicione o e-mail Google dedicado em Test users.
2. Em URIs de redirecionamento, adicione `https://SEU-WORKER/api/google/callback`. Em Data Access, configure `drive.file`, `calendar.events`, `calendar.freebusy` e `gmail.compose` com seus prefixos completos listados em `src/google-connection.mjs`.
3. No Worker, configure `GOOGLE_CLIENT_ID` e os secrets `GOOGLE_CLIENT_SECRET` e `INTEGRATION_ENCRYPTION_KEY` com um valor aleatório forte de pelo menos 32 caracteres. Em Integrações, clique em **Conectar Google Workspace** e autorize a conta de teste. A conexão da equipe é armazenada criptografada no Supabase. Como alternativa para testes técnicos, é possível fornecer `GOOGLE_REFRESH_TOKEN` como secret.
4. O calendário padrão é o principal da conta conectada. Use `GOOGLE_CALENDAR_ID` para uma agenda dedicada. A pasta de Marketing é opcional. Use `GOOGLE_MARKETING_FOLDER_ID` apenas se o aplicativo tiver acesso à pasta com o escopo configurado. Confira em cada área o resultado e abra o artefato no Google.
5. Se o Google exigir novo consentimento para uma configuração em modo de teste, reconecte pela tela de Integrações. Para uso público, valide os requisitos do Google para os escopos solicitados. O botão conecta uma conta Google de trabalho para toda a equipe autorizada.

## WhatsApp Cloud API oficial

1. Abra o aplicativo de teste no Meta for Developers. Em WhatsApp API Setup, use o número de teste, cadastre e confirme o telefone de teste destinatário.
2. Copie o ID do número de telefone (não é o número visível), a versão Graph mostrada no painel e os valores de acesso nos secrets/variáveis do Worker: `META_PHONE_NUMBER_ID`, `META_GRAPH_VERSION`, `META_ACCESS_TOKEN`, `META_APP_SECRET`, `META_VERIFY_TOKEN` e `META_TEST_RECIPIENTS` (números internacionais autorizados, apenas dígitos, separados por vírgula). Escolha um valor aleatório para `META_VERIFY_TOKEN` e use o mesmo na Meta. Tokens temporários da Meta precisam ser renovados quando expirarem.
3. Configure `https://SEU-WORKER/api/whatsapp/webhook` como callback, valide o token e assine o campo `messages` para a conta do WhatsApp. A Central verifica a assinatura da Meta antes de registrar mensagens.
4. Envie uma mensagem fictícia do telefone de teste ao número da Meta, abra Atendimento e clique em **Atualizar caixa**. Responda pelo painel e confirme a chegada no telefone. Encaminhe a conversa para Vendas e confirme que cliente e tarefa foram gravados.
5. Depois de validar ida e volta, acione `META_AUTO_REPLY=true` para testar respostas automáticas de texto via Gemini. Dúvidas e mídias podem ser tratadas manualmente. O MVP limita cada mensagem recebida a uma resposta externa registrada e não envia modelos ou campanhas pela Meta.

## Telegram para teste de atendimento

1. No Telegram, crie um bot próprio de teste com o [BotFather oficial](https://t.me/BotFather). Guarde o token como secret `TELEGRAM_BOT_TOKEN` no Worker.
2. Configure os secrets `TELEGRAM_WEBHOOK_SECRET` e `TELEGRAM_PAIR_CODE` com dois valores aleatórios diferentes. Cada valor deve conter de 24 a 64 caracteres e usar apenas letras, números, hífen e sublinhado.
3. Na Central, entre em **Integrações**, clique em **Preparar bot de teste** e abra o bot pelo link mostrado no painel. No Telegram, clique em **Iniciar** se aparecer. A primeira conversa privada que usar esse link fica vinculada ao piloto. Use o link somente na conta de teste.
4. Envie uma mensagem fictícia. Abra **Atendimento**, atualize a caixa do Telegram, gere um rascunho com Gemini se desejado e envie a resposta pelo painel. Confira se ela chegou no Telegram. O rascunho usa a mesma cota interna de IA dos outros fluxos.

## Prévia local

Abra `public/index.html` para inspecionar a interface. A prévia usa registros fictícios. As ações de Google e WhatsApp exigem login no Worker configurado. A aba Integrações indica quais credenciais foram cadastradas, e os recibos das ações confirmam cada teste.

O Gmail cria rascunhos. O Google Agenda cria eventos sem enviar convites. Propostas e campanhas são preparadas para revisão. Se uma operação externa ficar com estado de conferência, verifique o provedor antes de repeti-la para evitar duplicações.
