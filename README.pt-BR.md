# Chatwoot na API oficial do WhatsApp sem App Review da Meta, com o número ainda no celular

Rode o **Chatwoot self-hosted** na **API oficial do WhatsApp** (a Cloud API da Meta) e
continue usando o mesmo número no **app WhatsApp Business** do celular, pela Coexistência
do WhatsApp. O [ZapClaw][home] é um gateway de WhatsApp na API oficial da Meta: ele conecta
o número e responde ao canal WhatsApp Cloud do próprio Chatwoot no formato da Meta, então
não há fork nem código para mudar.

**[Comece grátis][register]** · [Guia do Chatwoot][docs] · [Preços][pricing] · [English](README.md)

## O que o ZapClaw resolve

- **O número continua no celular.** Com a Coexistência, o app WhatsApp Business segue
  funcionando junto com o Chatwoot. A Meta só libera a Coexistência para Tech Providers e
  Solution Partners ([Meta][meta-coex]).
- **Números dos seus clientes, sem um app seu na Meta.** Um app usado por outras empresas
  precisa de acesso avançado pelo App Review da Meta ([Meta][meta-review]). Seus clientes
  conectam pelo Embedded Signup do ZapClaw.
- **Chatwoot e a sua automação no mesmo número.** Chatwoot e um webhook nativo são
  destinos separados, e os dois podem ficar ligados ao mesmo tempo.

## Quando ir direto na Meta

Se o número é seu e você não precisa dele no app WhatsApp Business, ligue o Chatwoot
direto na Cloud API. A Meta não pede App Review de uma empresa que usa a API para o
próprio negócio ([Meta][meta-review]), não há custo de plataforma, e o canal WhatsApp
Cloud do Chatwoot já faz isso.

## Configuração

Escrita para o Chatwoot 4.18 em diante. Versões anteriores: [docs/compatibility.md](docs/compatibility.md)
(em inglês).

1. **[Crie sua conta no ZapClaw][register]** (teste grátis de 2.000 mensagens enviadas e
   recebidas, uma única vez, sem cartão e sem prazo) e conecte seu número pelo Embedded
   Signup.
2. **Chaves de API:** crie uma chave para o Chatwoot e copie agora. Ela aparece uma vez só.
3. **Webhook, seção Chatwoot:** ponha a URL base do seu Chatwoot, por exemplo
   `https://chatwoot.seu-dominio.com`, e salve. O ZapClaw acrescenta
   `/webhooks/whatsapp/<phone_number_id>` sozinho e então mostra o segredo de assinatura
   e, para cada número conectado, o comando do passo 6 com os seus valores preenchidos.
4. **No servidor do Chatwoot,** adicione esta variável no serviço web **e** no worker do
   Sidekiq (`rails` e `sidekiq` no Compose do Chatwoot) e reinicie os dois:

   ```sh
   WHATSAPP_CLOUD_BASE_URL=https://api.zapclaw.app
   ```

   Ela vale para a instalação inteira: toda caixa de entrada WhatsApp Cloud daquele
   Chatwoot passa a enviar pelo ZapClaw. As respostas saem pelo Sidekiq, então um worker
   sem a variável continua chamando a Meta. Veja
   [`docker-compose.example.yml`](docker-compose.example.yml).
5. **No Chatwoot,** entrando como administrador, copie o seu *Access Token* em *Profile
   Settings*. O ID da conta é o número depois de `/app/accounts/` na barra de endereço.
6. **Crie a caixa de entrada pela API do Chatwoot,** uma vez por número:

   ```sh
   curl -X POST "https://chatwoot.seu-dominio.com/api/v1/accounts/<ACCOUNT_ID>/inboxes" \
     -H "api_access_token: <CHATWOOT_ACCESS_TOKEN>" \
     -H "Content-Type: application/json" \
     -d '{
       "name": "WhatsApp",
       "channel": {
         "type": "whatsapp",
         "phone_number": "+5511999999999",
         "provider": "whatsapp_cloud",
         "provider_config": {
           "api_key": "zc_live_xxx",
           "phone_number_id": "<PHONE_NUMBER_ID>",
           "business_account_id": "<WABA_ID>",
           "source": "manual_setup_v2",
           "app_secret": "<CHATWOOT_SIGNING_SECRET>"
         }
       }
     }'
   ```

   - `phone_number`: seu número do WhatsApp em E.164. O Chatwoot acha a caixa de entrada
     de cada mensagem recebida por este número e pelo `phone_number_id`.
   - `app_secret`: o segredo de assinatura do passo 3. É ele que liga a conferência de
     assinatura do Chatwoot; uma caixa de entrada sem ele aceita requisição sem assinatura.
   - `source: manual_setup_v2` impede o Chatwoot de tentar registrar o número em
     `graph.facebook.com`.

   Não use *Inboxes → Add Inbox → WhatsApp → WhatsApp Cloud*. Desde o Chatwoot 4.18 essa
   tela confere a chave em `graph.facebook.com`, que recusa uma chave do ZapClaw com
   *Invalid OAuth access token*.
7. **Adicione os atendentes** na aba *Collaborators* da caixa de entrada. Uma caixa criada
   pela API começa sem nenhum.
8. **Clique em *Enviar evento de teste*** na seção Chatwoot do ZapClaw e depois mande uma
   mensagem de WhatsApp para o número. Ela aparece no Chatwoot.

### Seguiu uma versão anterior deste guia?

Ela mandava pôr `WHATSAPP_APP_SECRET` no ambiente do Chatwoot e criar a caixa de entrada
pela tela. O Chatwoot ignora essa variável numa instalação padrão, e uma caixa de entrada
sem `app_secret` aceita webhook sem assinatura. Tire a variável e ponha o segredo em cada
caixa de entrada, por exemplo pelo console do Rails
(`docker compose exec rails bundle exec rails console`):

```ruby
channel = Inbox.find(<INBOX_ID>).channel
channel.update!(provider_config: channel.provider_config.merge('app_secret' => '<CHATWOOT_SIGNING_SECRET>'))
```

O ID da caixa de entrada é o número depois de `/settings/inboxes/` nas configurações dela.
O jeito pela API está [no guia][docs-app-secret] (em inglês).

## Teste a chave antes de mexer no Chatwoot

```sh
ZAPCLAW_API_KEY=zc_live_sua_chave ./scripts/preflight.sh <waba_id> <phone_number_id>
```

Ele faz as consultas que o Chatwoot faz ao criar a caixa de entrada e confere se a chave
é aceita, sem enviar mensagem para ninguém. O
[`scripts/send-test-message.sh`](scripts/send-test-message.sh) envia um texto de verdade do
jeito que o Chatwoot envia.

## Como funciona

O ZapClaw entrega ao Chatwoot o payload bruto do webhook da Meta, assinado com
`X-Hub-Signature-256` (veja [`examples/`](examples/inbound-payload.json)), e responde às
chamadas da Graph API que o Chatwoot faz:

| Método | Caminho | Para quê |
|---|---|---|
| `POST` | `/v25.0/{phone_number_id}/messages` | Enviar qualquer tipo de mensagem |
| `POST` | `/v25.0/{phone_number_id}/media` | Subir mídia de saída |
| `GET` | `/v25.0/{media_id}` | Resolver o id de uma mídia recebida para uma URL de download |
| `GET` | `/v25.0/{waba_id}/message_templates` | Sync de templates e conferência da chave |
| `GET` | `/v25.0/{waba_id}/phone_numbers` | Chamado quando a caixa de entrada é criada |

Qualquer versão no caminho funciona. A chave de API é aceita como `Authorization: Bearer`,
`?access_token=` ou `X-API-Key`.

## Limites

Vêm da Coexistência da Meta, e nenhum provedor consegue removê-los:

- 20 mensagens por segundo por número, em qualquer tier de mensagens.
- Sem grupos, chamadas de voz ou vídeo, mensagens temporárias ou de visualização única, e
  sem selo verde.
- Mensagens que a empresa envia pelo WhatsApp para Windows ou WearOS não são informadas à
  API.

Rodar na API oficial elimina o risco de banimento que vem de clientes de WhatsApp Web feitos
por engenharia reversa. Isso não torna a conta imune a banimento: a Meta ainda pode
restringir uma conta do WhatsApp Business por qualidade, política ou verificação.

## Guias

| Pergunta | Português | English |
|---|---|---|
| O que é preciso para conectar um número pela Coexistência? | [Requisitos][req-pt] | [Requirements][req-en] |
| A Meta disse que meu número não é elegível. E agora? | [Não elegível][elig-pt] | [Not eligible][elig-en] |
| A Meta pediu para apagar minha conta do WhatsApp Business. Devo apagar? | [Não apague][del-pt] | [Don't][del-en] |
| Posso conectar um número da Alemanha ou de outro país da UE? | [Alemanha e UE][eu-pt] | [Germany and the EU][eu-en] |
| A minha própria IA pode ler as mensagens do WhatsApp por um webhook? | [Webhook para a sua IA][ai-pt] | [Webhook to your AI][ai-en] |
| O Chatwoot self-hosted pode usar a API oficial do WhatsApp sem App Review da Meta? | [Chatwoot na API oficial][cw-pt] | [Chatwoot on the official API][cw-en] |
| Por que o Chatwoot responde 401 Unauthorized aos webhooks do WhatsApp? | [Causas e solução][cw401-pt] | [Causes and fix][cw401-en] |

E também: o [guia completo do Chatwoot][docs] (em inglês), os [preços][pricing] e o
[zapclaw.app][home].

## Algo não funciona?

O [`docs/troubleshooting.md`](docs/troubleshooting.md) (em inglês) cobre as falhas comuns:
401 do Chatwoot, 404, *Invalid OAuth access token*, respostas que não saem do Chatwoot.
Antes de abrir um issue, leia o [`SECURITY.md`](SECURITY.md): issues são públicos, então
nunca cole chave, segredo ou número de telefone real.

## Licença

MIT. Veja [LICENSE](LICENSE).

Este repositório é mantido pelo ZapClaw e não tem vínculo com o Chatwoot nem com a Meta,
nem é endossado por eles. WhatsApp é marca registrada da Meta Platforms, Inc.

[home]: https://zapclaw.app/pt/?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[register]: https://app.zapclaw.app/register?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[docs]: https://zapclaw.app/docs.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw#chatwoot
[docs-app-secret]: https://zapclaw.app/docs.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw#chatwoot-app-secret
[pricing]: https://zapclaw.app/pt/pricing.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[req-en]: https://zapclaw.app/coexistence-requirements.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[req-pt]: https://zapclaw.app/pt/coexistence-requirements.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[elig-en]: https://zapclaw.app/coexistence-not-eligible.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[elig-pt]: https://zapclaw.app/pt/coexistence-not-eligible.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[del-en]: https://zapclaw.app/coexistence-delete-account.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[del-pt]: https://zapclaw.app/pt/coexistence-delete-account.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[eu-en]: https://zapclaw.app/coexistence-germany-eu.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[eu-pt]: https://zapclaw.app/pt/coexistence-germany-eu.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[ai-en]: https://zapclaw.app/whatsapp-webhook-local-ai.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[ai-pt]: https://zapclaw.app/pt/whatsapp-webhook-local-ai.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw-en]: https://zapclaw.app/chatwoot-whatsapp-official-api.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw-pt]: https://zapclaw.app/pt/chatwoot-whatsapp-official-api.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw401-en]: https://zapclaw.app/chatwoot-whatsapp-webhook-401.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw401-pt]: https://zapclaw.app/pt/chatwoot-whatsapp-webhook-401.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[meta-coex]: https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users
[meta-review]: https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/app-review
