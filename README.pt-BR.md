# Chatwoot na API oficial do WhatsApp, sem App Review da Meta

Conecte o **Chatwoot self-hosted** à **API oficial do WhatsApp Cloud** através do
[ZapClaw](https://zapclaw.app), um gateway de WhatsApp que fala o dialeto da Meta. Duas
variáveis de ambiente e um restart. Sem alterar código, sem fork, sem criar um app na
Meta.

> O ZapClaw é um gateway de API do WhatsApp Business na API oficial da Meta Cloud. Este
> repositório é a configuração de referência do modo de compatibilidade com Chatwoot.

[English version](README.md)

## O problema que isto resolve

O Chatwoot já tem um canal nativo de **WhatsApp Cloud**. Apontar esse canal direto para
a Meta significa que você passa pessoalmente por criação de app na Meta, Verificação de
Negócio e onboarding de Tech Provider antes de conectar um único número. Para uma
agência que atende clientes, isso é o projeto inteiro, e acontece antes de existir
qualquer valor para o cliente.

O ZapClaw expõe uma superfície REST compatível com a Meta. O próprio
`WhatsappCloudService` do Chatwoot conversa com ela sem modificação, porque os corpos de
requisição, os formatos de resposta e o envelope de erro são os mesmos que a Graph API
devolve. Seus clientes conectam os números pelo Embedded Signup do ZapClaw, que roda no
fluxo oficial de Coexistência da Meta, então o número continua funcionando no aplicativo
WhatsApp Business no celular ao mesmo tempo.

## O que muda do seu lado

```diff
# chatwoot/.env
+ WHATSAPP_APP_SECRET=whsec_seu_segredo_de_assinatura
+ WHATSAPP_CLOUD_BASE_URL=https://api.zapclaw.app
```

É esse o diff inteiro. `WHATSAPP_APP_SECRET` é o que o Chatwoot usa para conferir a
assinatura `X-Hub-Signature-256` dos webhooks recebidos. `WHATSAPP_CLOUD_BASE_URL` faz
as chamadas de saída do Chatwoot irem para o ZapClaw em vez de `graph.facebook.com`.

Veja [`.env.example`](.env.example) e
[`docker-compose.example.yml`](docker-compose.example.yml).

## Configuração

1. **Crie uma conta no ZapClaw** em [zapclaw.app](https://zapclaw.app) e conecte seu
   número pelo Embedded Signup. Você não cria app na Meta.
2. **Crie uma chave de API** em *API Keys* e copie. Ela aparece uma vez só.
3. **Aponte o ZapClaw para o Chatwoot.** Em *Webhook*, preencha a seção **Chatwoot** com
   a URL base do seu Chatwoot, por exemplo `https://chatwoot.seu-dominio.com`. O ZapClaw
   acrescenta `/webhooks/whatsapp/<phone_number_id>` sozinho. Salve. O ZapClaw então
   mostra o segredo de assinatura e um bloco de duas linhas pronto para copiar nessa mesma
   página; os dois só aparecem depois de salvar.
4. **Cole esse bloco** no host do Chatwoot e reinicie. Reinicie também os workers
   do Sidekiq, não só os containers web.
5. **Crie a caixa de entrada** no Chatwoot: *Inboxes*, depois *WhatsApp*, depois
   *WhatsApp Cloud*.
   - **Phone Number ID** e **Business Account ID**: ambos na página de Webhook do ZapClaw.
   - **API key / Access token**: sua chave de API do ZapClaw.
   - **Webhook verify token**: qualquer coisa. O ZapClaw não lê esse campo, porque a Meta
     fica acima do ZapClaw, não acima do Chatwoot.
6. **Envie uma mensagem de teste** pela caixa de entrada. Ela aparece no Chatwoot e no
   painel do ZapClaw ao mesmo tempo.

## Teste antes de configurar qualquer coisa

Rode o preflight. Ele faz as checagens que falham na prática, na ordem em que falham,
**sem enviar mensagem para ninguém**:

```sh
ZAPCLAW_API_KEY=zc_live_sua_chave ./scripts/preflight.sh <waba_id> <phone_number_id>
```

Ele confere a consulta de `phone_numbers` que o Chatwoot faz ao criar a caixa de entrada,
o sync de templates, e se os estilos de autenticação são aceitos. Se sair tudo limpo, o
lado do ZapClaw responde essas chamadas, então um envio que falhar depois disso é
configuração do Chatwoot e não credencial. Isso não diz nada sobre a direção de entrada,
que depende do segredo de assinatura e da URL base.

Para enviar uma mensagem de verdade, o
[`scripts/send-test-message.sh`](scripts/send-test-message.sh) manda um texto pelo
endpoint compatível com a Meta, usando exatamente o estilo de header que o Chatwoot usa:

```sh
./scripts/send-test-message.sh <phone_number_id> <destinatario_e164> zc_live_sua_chave
```

Um 200 significa que sua chave e seu número funcionam no endpoint que o Chatwoot chama,
pelo mesmo caminho de código. Não prova o fluxo inteiro: a entrada depende do segredo de
assinatura e da URL base, os dois cobertos em [`docs/troubleshooting.md`](docs/troubleshooting.md).

## Endpoints expostos

Espelham a Graph API exatamente: mesmos corpos de requisição, mesmos formatos de
resposta, mesmo envelope de erro.

| Método | Caminho | Para quê |
|---|---|---|
| `POST` | `/v25.0/{phone_number_id}/messages` | Enviar qualquer tipo de mensagem |
| `POST` | `/v25.0/{phone_number_id}/media` | Subir mídia de saída (multipart) |
| `GET` | `/v25.0/{media_id}` | Resolver um id de mídia recebida para uma URL de download |
| `GET` | `/v25.0/{waba_id}/message_templates` | Listar templates |
| `GET` | `/v25.0/{waba_id}/phone_numbers` | Listar números. O Chatwoot chama isto ao criar a caixa de entrada |

A chave de API é aceita de três formas, porque o Chatwoot não é consistente sobre qual
envia: `Authorization: Bearer` nos envios, e `?access_token=` na query string na validação
do canal e no sync de templates. O `X-API-Key`, estilo nativo do ZapClaw, também funciona.
As três caem no mesmo handler.

## Chatwoot e sua automação, ao mesmo tempo

Você não precisa escolher. Chatwoot e um endpoint nativo são **destinos independentes**,
cada um com URL, segredo de assinatura e chave liga/desliga próprios, e os dois podem
ficar ativos no mesmo número. Um arranjo comum é Chatwoot para atendimento humano mais
um endpoint nativo movendo a automação. Cada mensagem recebida é entregue nos dois, no
formato que aquele destino espera. Ligar um nunca desliga o outro.

## Limites que você precisa saber antes de se comprometer

A maior parte vem do modo de Coexistência da Meta, não do ZapClaw, e nenhum provedor
consegue removê-los:

- **A vazão é fixa em 20 mensagens por segundo.** Subir de tier no WhatsApp aumenta a
  contagem diária de destinatários únicos, não a taxa por segundo. O plano Free do ZapClaw
  tem um limite adicional de 1 mensagem por segundo; os planos pagos rodam nos 20
  completos. Esse limite é nosso, não da Meta.
- **Mensagens que o negócio envia pelo WhatsApp para Windows ou WearOS não geram
  webhook.** Respostas enviadas pelo app WhatsApp Business no Android ou iOS são
  reportadas normalmente. É uma lacuna de dados inevitável.
- **Não há chamadas de voz ou vídeo, mensagens de grupo, mensagens temporárias ou de
  visualização única, nem selo verde de Conta Oficial (OBA).**
- Rodar na API oficial elimina o risco de banimento que vem de clientes de WhatsApp Web
  feitos por engenharia reversa. Isso **não** torna a conta imune a banimento: a Meta
  ainda pode restringir uma WhatsApp Business Account por qualidade, política ou
  verificação, e o ZapClaw expõe isso como `403` e pela família de webhooks `account.*`.

## Versões testadas

Veja [`docs/compatibility.md`](docs/compatibility.md). Ele é honesto sobre quais versões
do Chatwoot foram realmente rodadas de ponta a ponta e quais não foram. Se você rodar uma
combinação que não está listada, um issue relatando o resultado ajuda de verdade,
principalmente se for uma falha.

## Problemas comuns

Sete padrões de falha e as correções estão em [`docs/troubleshooting.md`](docs/troubleshooting.md)
(em inglês). Comece por lá antes de ler os logs do Chatwoot: o ZapClaw registra cada
entrega de webhook com a resposta bruta que o Chatwoot devolveu, o que costuma apontar o
problema mais rápido.

Vai abrir um issue? Leia antes o [`SECURITY.md`](SECURITY.md). Issues são públicos e
ficam espelhados para sempre, então nunca cole chave de API, segredo de assinatura,
número de telefone real ou URL de webhook de cliente. O `scripts/preflight.sh` não imprime
chave nem segredo de assinatura, mas mostra os ids que você passou, então apague esses
valores se o número for de um cliente.

## Links

- [ZapClaw](https://zapclaw.app), o gateway de WhatsApp que este repositório configura
- [Guia completo de configuração com Chatwoot](https://zapclaw.app/docs.html#chatwoot)
- [Referência de API e webhooks](https://zapclaw.app/docs.html)
- [Especificação OpenAPI](https://zapclaw.app/openapi.yaml)
- [Chatwoot](https://www.chatwoot.com/)

## Licença

MIT. Veja [LICENSE](LICENSE).

Este repositório é mantido pelo ZapClaw e não tem vínculo com o Chatwoot nem com a Meta,
nem é endossado por eles. WhatsApp é marca registrada da Meta Platforms, Inc.
