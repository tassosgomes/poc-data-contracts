# PoC — Contratos de Dados sobre Service-Based Architecture

**Planejamento de execução para IA. Cenário: domínios do ECAD. Objetivo: provar o ciclo completo do contrato de dados, do banco ao consumidor, com o contrato barrando mudanças que quebram.**

---

## 0. Contexto e regras que valem para todas as fases

Antes de qualquer fase, a IA executora deve ler esta seção inteira. Ela define invariantes que, se violados, invalidam a PoC mesmo que o código "funcione".

### 0.1. O que esta PoC prova

Um domínio (**Cadastro**) é dono de um dado (situação cadastral de obras). Outros dois domínios (**Execução** e **Cálculo**) precisam desse dado, mas **nunca leem a tabela base de Cadastro**. Eles leem uma *view de contrato* que Cadastro publica, e mantêm uma cópia local (materialized view) para consumo. O contrato é versionado, renderizado como página web navegável, e uma alteração que quebraria os consumidores **falha o pipeline antes do merge**.

A PoC é bem-sucedida quando um revisor consegue, sem conhecer o código, observar estas cinco coisas acontecendo:

1. Cadastro expõe um contrato; Execução e Cálculo consomem sem tocar na tabela base.
2. Uma tentativa de ler a tabela base a partir de outro schema **falha por falta de permissão**.
3. O contrato aparece renderizado numa página web pública (GitHub Pages).
4. Uma mudança compatível na view (adicionar coluna) passa no pipeline; uma mudança incompatível (remover/renomear coluna, alterar enum) **reprova o pipeline**.
5. Um frontend HTML mostra dados vindos das três APIs, e a origem do dado de situação cadastral nos consumidores é a cópia local, não Cadastro.

### 0.2. Invariantes inegociáveis

Estes valem em todas as fases. A IA executora não deve "otimizar" contra eles.

- **INV-1 — Ninguém lê tabela base alheia.** Execução e Cálculo só têm `GRANT SELECT` sobre a *view de contrato* de Cadastro. Nunca sobre as tabelas base de Cadastro. Isto deve ser verificável: existe um teste que tenta ler a tabela base a partir do role consumidor e espera erro de permissão.
- **INV-2 — Cada domínio é dono do seu schema.** Um domínio nunca escreve no schema de outro. Escrita cruzada, se algum dia necessária, seria exceção documentada — nesta PoC ela não existe.
- **INV-3 — O contrato mora no repositório do produtor.** O arquivo de contrato de Cadastro fica sob o diretório de Cadastro. Os consumidores referenciam, não copiam a definição.
- **INV-4 — A view é a fronteira, não a tabela.** Toda evolução do modelo interno de Cadastro é livre desde que a view de contrato continue cumprindo o contrato publicado. O pipeline é quem garante isso.
- **INV-5 — Simplicidade de negócio.** Regra de negócio é irrelevante. Tabelas com poucas colunas, dados de exemplo mínimos (5 a 10 linhas). O foco é o mecanismo do contrato, não o domínio musical. Não inventar complexidade de cálculo de direitos.

### 0.3. Decisões de arquitetura já tomadas (não reabrir)

| Decisão | Valor | Motivo |
|---|---|---|
| Banco | PostgreSQL 16 | Reproduzível; substitui o Oracle real da PoC |
| Isolamento | Dois... três **schemas** num **único** banco | Espelha o isolamento lógico do ECAD (um Exadata, schemas separados) |
| Contrato | Materialized view local lendo view de contrato do produtor | Fiel ao desenho MV-como-projeção discutido |
| Especificação de contrato | ODCS (Open Data Contract Standard) v3.x, YAML | Padrão de mercado (Linux Foundation / Bitol) |
| Linguagem das APIs | Node.js + Express | Concisão; escolha do time |
| Frontend | HTML + JS puro (fetch), sem build | "Simples consumindo a API" |
| Orquestração local | docker-compose | Tudo sobe com um comando |
| Pipeline | GitHub Actions, Postgres efêmero no runner | Nada persistente; reproduzível por quem clonar |
| Publicação do contrato | GitHub Pages, HTML estático gerado no pipeline | Sem componente novo para operar |
| Detecção de breaking change | datacontract CLI (`datacontract-cli`) no CI | Ferramenta pronta do ecossistema ODCS |

### 0.4. Os três domínios da PoC

- **Cadastro** — *produtor*. Dono da situação cadastral de obras musicais. Publica a view de contrato `v_pub_obra_situacao`.
- **Execução** — *consumidor 1*. Precisa saber se uma obra está liberada para registrar execução. Mantém MV local da situação cadastral.
- **Cálculo** — *consumidor 2*. Precisa da situação cadastral para decidir se um valor é repassado ou retido. Mantém MV local da mesma view de contrato.

O fato de **dois** consumidores lerem **o mesmo** contrato é deliberado: prova o argumento "um contrato, N consumidores" e faz o registro de consumidores no contrato ter mais de uma entrada.

### 0.5. Convenção de nomenclatura (a IA deve seguir à risca)

- Schemas: `cadastro`, `execucao`, `calculo`.
- Tabela base (privada, só Cadastro acessa): `cadastro.obra`, `cadastro.obra_situacao_hist`.
- View de contrato (pública, o único ponto de leitura externa): `cadastro.v_pub_obra_situacao`. O prefixo `v_pub_` marca visualmente "isto é fronteira publicada".
- MV do consumidor: `execucao.mv_obra_situacao`, `calculo.mv_obra_situacao`.
- Roles Postgres: `role_cadastro_owner`, `role_execucao_app`, `role_calculo_app`.
- Contrato: `cadastro/contracts/obra-situacao.odcs.yaml`.

---

## Mapa de fases e paralelismo

```
FASE 0 — Fundação do repositório  [BLOQUEANTE — nada começa antes]
        │
        ├──────────────┬──────────────┬───────────────┐
        ▼              ▼              ▼               ▼
   FASE 1          FASE 2         FASE 3          (documentação
   Produtor:       APIs dos       Frontend         começa a ser
   banco +         3 domínios     HTML             escrita em
   contrato                                        paralelo, cap.
        │              │              │             final na Fase 6)
        └──────────────┴──────────────┴───────────────┘
                       ▼
                  FASE 4 — docker-compose integrado
                  [converge as três trilhas]
                       │
                       ▼
                  FASE 5 — Pipeline CI + GitHub Pages
                  [depende de Fase 1 e Fase 4]
                       │
                       ▼
                  FASE 6 — Documentação final + demonstração de breaking change
                  [depende de tudo]
```

**Regra de paralelização:** Fases 1, 2 e 3 podem ser executadas por três agentes simultâneos após a Fase 0, porque só dependem dos contratos de interface definidos na Fase 0 (schema de banco acordado, formato de resposta das APIs, portas). Fase 4 exige as três prontas. Fase 5 exige 1 e 4. Fase 6 exige tudo.

---

## FASE 0 — Fundação do repositório

**Objetivo:** criar o esqueleto que permite as três trilhas paralelas arrancarem sem colidir. É a fase mais importante para o paralelismo: tudo que uma trilha precisa saber sobre as outras é fixado aqui como contrato de interface.

**Depende de:** nada.
**Habilita:** Fases 1, 2, 3.

### Entregáveis

1. **Estrutura de diretórios** exatamente assim:

```
poc-data-contracts/
├── README.md                      # visão geral + como rodar (esqueleto na Fase 0, completo na Fase 6)
├── docker-compose.yml             # esqueleto vazio comentado (preenchido na Fase 4)
├── db/
│   ├── cadastro/                  # migrations do produtor (Fase 1)
│   ├── execucao/                  # migrations do consumidor 1 (Fase 1)
│   ├── calculo/                   # migrations do consumidor 2 (Fase 1)
│   └── roles/                     # criação de roles e grants (Fase 1)
├── cadastro/
│   ├── contracts/                 # o contrato ODCS vive aqui (INV-3)
│   └── api/                       # API Node do produtor (Fase 2)
├── execucao/
│   └── api/                       # API Node consumidor 1 (Fase 2)
├── calculo/
│   └── api/                       # API Node consumidor 2 (Fase 2)
├── frontend/                      # HTML+JS (Fase 3)
├── pipeline/                      # scripts auxiliares do CI (Fase 5)
├── .github/
│   └── workflows/                 # GitHub Actions (Fase 5)
└── docs/                          # documentação da pipe (Fase 6)
```

2. **Documento de contrato de interface** em `docs/INTERFACES.md` — o artefato que permite o paralelismo. Deve fixar, para que cada trilha saiba o que esperar das outras sem lê-las:
   - **Esquema lógico acordado da view de contrato**: colunas, tipos, o que cada uma significa. (A Fase 1 implementa; as Fases 2 e 3 assumem este formato.) Definir: `id_obra` (inteiro), `titulo` (texto), `situacao_cadastral` (texto, enum), `atualizado_em` (timestamp).
   - **Enum de situação cadastral**: `LIBERADO`, `PENDENTE_IDENTIFICACAO`, `EM_DUPLICIDADE`, `BLOQUEADO`, `CANCELADO`. (Usar os estados reais do domínio ECAD dá pertencimento.)
   - **Formato de resposta HTTP de cada API**: JSON, estrutura `{ data: [...], source: "..." }` onde `source` declara de onde o dado veio (`cadastro.tabela_base` para o produtor; `execucao.mv_obra_situacao` para os consumidores). Este campo `source` é o que torna o INV visível no frontend.
   - **Portas fixas**: Cadastro API `3001`, Execução API `3002`, Cálculo API `3003`, Postgres `5432`, frontend servido em `8080`.
   - **Variáveis de ambiente** que cada API espera (host, porta, user, password, schema do banco).

3. **README.md esqueleto** com seções vazias marcadas com `<!-- FASE N -->` para preenchimento incremental.

4. **.gitignore** para Node (`node_modules`, `.env`).

### Critério de pronto

- A estrutura de diretórios existe e está vazia nos pontos previstos.
- `docs/INTERFACES.md` responde, sem ambiguidade, estas perguntas: qual o schema da view de contrato? quais os valores válidos de situação? qual o formato JSON de cada API? quais as portas? Se um agente das Fases 2 ou 3 precisar perguntar algo sobre o banco, a resposta tem que estar aqui.

### Instrução explícita para a IA

> Não implemente nada de banco, API ou frontend nesta fase. O único código-verdade aqui é o `docs/INTERFACES.md`. Trate-o como o contrato entre as trilhas paralelas: se estiver incompleto, as trilhas vão divergir e a Fase 4 vai falhar na integração. Capriche nele.

---

## FASE 1 — Produtor: banco e contrato

**Objetivo:** implementar o coração da PoC — a tabela base privada, a view de contrato pública, as materialized views dos consumidores, os roles e grants que provam o isolamento, e o arquivo de contrato ODCS versionado.

**Depende de:** Fase 0 (estrutura + `INTERFACES.md`).
**Habilita:** Fase 5 (pipeline valida este contrato). Paraleliza com Fases 2 e 3.

### Entregáveis

1. **Migrations do schema `cadastro`** em `db/cadastro/`, numeradas (`V001__`, `V002__`, ...):
   - Criação do schema `cadastro`.
   - `cadastro.obra` — tabela base: `id_obra`, `titulo`, `situacao_cadastral`, `atualizado_em`. Mais uma coluna deliberadamente "interna" que **não** vai para a view (ex.: `observacao_interna`) — serve para demonstrar depois que o modelo interno tem mais do que o contrato expõe (INV-4).
   - `cadastro.v_pub_obra_situacao` — a view de contrato, selecionando **apenas** as colunas do contrato acordado em `INTERFACES.md`. A coluna interna fica de fora.
   - Dados de exemplo: 5 a 10 obras, cobrindo pelo menos 3 dos 5 estados do enum.

2. **Migrations dos schemas `execucao` e `calculo`** em `db/execucao/` e `db/calculo/`:
   - Criação do schema.
   - Materialized view local (`execucao.mv_obra_situacao`, `calculo.mv_obra_situacao`) que faz `SELECT ... FROM cadastro.v_pub_obra_situacao`. **Nunca** de `cadastro.obra`.
   - Cada schema pode ter também uma tabela própria trivial (ex.: `execucao.rol` com um punhado de linhas referenciando `id_obra`) só para o consumidor ter dado próprio a cruzar com a MV. Manter mínimo.

3. **Roles e grants** em `db/roles/`:
   - `role_cadastro_owner` — dono do schema `cadastro`, acesso total a ele.
   - `role_execucao_app`, `role_calculo_app` — cada um dono do seu schema, e com **`GRANT SELECT` apenas sobre `cadastro.v_pub_obra_situacao`**. Sem nenhum grant sobre `cadastro.obra`.
   - Comentário no script explicando que este grant é a materialização do INV-1.

4. **Teste de isolamento** em `db/roles/` (script SQL ou de shell): conecta como `role_execucao_app` e tenta `SELECT FROM cadastro.obra`. O resultado esperado é **erro de permissão**. Este teste é citado na Fase 5 (o pipeline o executa) e na Fase 6 (a doc mostra o erro como prova).

5. **Contrato ODCS** em `cadastro/contracts/obra-situacao.odcs.yaml`:
   - Seção de fundamentos: `id`, `version` (começar em `1.0.0`), `status: active`, `domain: cadastro`.
   - Time/dono: squad Cadastro.
   - Schema: descreve `v_pub_obra_situacao` e cada coluna com tipo lógico e físico. A coluna `situacao_cadastral` **declara o enum** — este é o ponto que permite detectar mudança de significado, não só de estrutura.
   - Registro de consumidores (em `customProperties` ou equivalente): `execucao` e `calculo`. Sem este registro, ninguém sabe quem quebra numa mudança.
   - SLA: frequência de refresh da projeção (valor ilustrativo, ex.: 5 minutos).

6. **Script de refresh das MVs** — um SQL simples que roda `REFRESH MATERIALIZED VIEW` nas duas MVs consumidoras. Citado pela API e pela doc. Numa PoC pode ser chamado manualmente ou por endpoint; não precisa de agendador real.

### Critério de pronto

- Subindo o banco e aplicando as migrations na ordem (roles → cadastro → execucao → calculo), o teste de isolamento **falha ao ler a tabela base** e **tem sucesso ao ler a view de contrato**, a partir dos roles consumidores.
- O contrato ODCS valida contra o JSON Schema do ODCS (a Fase 5 vai rodar `datacontract lint`; aqui já deixar válido).
- A view de contrato expõe exatamente as colunas de `INTERFACES.md` — nem mais, nem menos.

### Instrução explícita para a IA

> A ordem de aplicação das migrations importa: roles e schema do produtor antes dos consumidores, porque a MV do consumidor depende da view de contrato existir e do grant. Documente a ordem no topo de `db/README.md`. Não conceda nenhum privilégio sobre `cadastro.obra` aos roles consumidores — se fizer isso "para funcionar", você quebrou a única coisa que a PoC existe para provar.

---

## FASE 2 — APIs dos três domínios

**Objetivo:** três APIs Node/Express mínimas que expõem os dados por HTTP. A arquitetura importa; a regra de negócio não.

**Depende de:** Fase 0 (`INTERFACES.md` fixa formato de resposta e portas).
**Habilita:** Fases 3 e 4. Paraleliza com Fases 1 e 3.

> **Nota de paralelismo:** esta fase pode ser escrita **antes** do banco da Fase 1 existir, porque depende só do formato acordado em `INTERFACES.md`. Para desenvolver isolada, cada API pode começar apontando para um banco que ainda não existe; a integração real acontece na Fase 4. Se preciso, criar um modo "mock" que devolve dado fixo quando o banco não responde — mas o caminho principal lê do Postgres.

### Entregáveis

Para **cada** domínio, sob `<dominio>/api/`:

1. **Estrutura mínima de API Express**: separação clara entre camada HTTP (rotas), camada de acesso a dados (query ao Postgres) e configuração (env vars). Não precisa de framework de camada; só não misturar SQL dentro do handler de rota — a PoC também demonstra organização.

2. **Endpoints:**
   - **Cadastro API** (`:3001`):
     - `GET /health` — vivacidade.
     - `GET /obras` — lista obras da **tabela base** (`cadastro.obra`), pois Cadastro é o dono. Resposta com `source: "cadastro.obra"`.
     - `GET /obras/:id/situacao` — situação de uma obra.
   - **Execução API** (`:3002`):
     - `GET /health`.
     - `GET /rois` — lista os róis locais, **cruzando com a situação cadastral vinda da MV local** (`execucao.mv_obra_situacao`). Resposta com `source: "execucao.mv_obra_situacao"`. Este `source` é a prova de que o consumidor lê a cópia, não o produtor.
     - `POST /refresh-situacao` (opcional) — dispara o refresh da MV; demonstra o mecanismo de atualização da projeção.
   - **Cálculo API** (`:3003`):
     - `GET /health`.
     - `GET /distribuicoes` — lista um punhado de distribuições fictícias e, para cada uma, decide `repassado` ou `retido` **com base na situação cadastral vinda da MV local** (`calculo.mv_obra_situacao`). Regra trivial: se `LIBERADO` → repassado; senão → retido. Resposta com `source: "calculo.mv_obra_situacao"`.

3. **Configuração por ambiente**: cada API lê host/porta/credenciais do banco de env vars conforme `INTERFACES.md`. Nada hardcoded.

4. **Dockerfile** por API (usado na Fase 4).

### Critério de pronto

- Cada API sobe isolada, responde `/health`, e — apontada para o banco da Fase 1 — devolve dado real no formato de `INTERFACES.md`.
- O campo `source` em cada resposta reflete a verdade: produtor lê tabela base, consumidores leem MV.
- Nenhuma API consumidora tem qualquer query a `cadastro.*` que não seja através da MV local. (Na verdade, os consumidores não devem nem ter credencial para `cadastro` além do necessário; idealmente cada API usa o role do seu próprio domínio.)

### Instrução explícita para a IA

> Cada API deve conectar ao banco com o role do seu próprio domínio (`role_execucao_app` para a API de Execução, etc.), não com um superusuário. Isto faz o INV-1 valer em tempo de execução: se a API de Execução tentar ler `cadastro.obra`, o próprio Postgres nega. Não use um usuário admin comum "para simplificar" — isso apagaria a demonstração de isolamento.

---

## FASE 3 — Frontend HTML

**Objetivo:** uma página que consome as três APIs e torna visível, para um humano, que o consumidor lê a cópia local e não o produtor.

**Depende de:** Fase 0 (`INTERFACES.md` fixa portas e formato).
**Habilita:** Fase 4. Paraleliza com Fases 1 e 2.

### Entregáveis

1. **`frontend/index.html`** — HTML + JS puro, sem build, sem framework. Um `fetch` para cada API.

2. **Três painéis na tela:**
   - **Cadastro** — tabela de obras com sua situação, rotulada "fonte: tabela base (dono do dado)".
   - **Execução** — róis com a situação da obra, rotulada "fonte: cópia local (MV) — não lê o Cadastro direto".
   - **Cálculo** — distribuições com decisão repassado/retido, rotulada "fonte: cópia local (MV)".

3. **Exibição do campo `source`** de cada resposta, visível na tela. É o elemento didático central: o usuário vê, lado a lado, que dois painéis dizem "cópia local" e um diz "tabela base".

4. **(Opcional, forte para a demo)** um botão "atualizar cópias" que chama o `POST /refresh-situacao`, e uma nota explicando que, até clicar, os consumidores podem estar com dado defasado — tornando o conceito de projeção eventual tangível.

### Critério de pronto

- Abrindo `http://localhost:8080`, os três painéis carregam dados reais das três APIs.
- O `source` de cada painel está visível e correto.
- Nenhuma chamada do frontend vai direto ao banco; tudo passa pelas APIs.

### Instrução explícita para a IA

> Mantenha o frontend deliberadamente feio e simples — sem framework, sem bundler, um único HTML. O valor está em tornar visível o `source` do dado, não em estética. Não instale React nem nada com passo de build.

---

## FASE 4 — Integração via docker-compose

**Objetivo:** costurar banco + três APIs + frontend num único `docker-compose up`. É o ponto de convergência das trilhas paralelas.

**Depende de:** Fases 1, 2, 3.
**Habilita:** Fase 5 (o CI reaproveita partes disto) e a demonstração local.

### Entregáveis

1. **`docker-compose.yml`** com serviços:
   - `postgres` (Postgres 16), com volume de init que aplica as migrations da Fase 1 **na ordem correta** (roles → cadastro → execucao → calculo). Portas conforme `INTERFACES.md`.
   - `api-cadastro`, `api-execucao`, `api-calculo` — cada um buildando seu Dockerfile, com env vars apontando para `postgres`, cada um com o role do seu domínio.
   - `frontend` — servidor estático simples (ex.: um Nginx ou um http-server Node) servindo `frontend/` na porta 8080.
   - Dependências declaradas (`depends_on`) para as APIs subirem depois do banco estar pronto — com healthcheck no Postgres, não só `depends_on`, para evitar corrida.

2. **Script de bootstrap** (ex.: `make up` ou `./run.sh`) que sobe tudo e, ao final, imprime as URLs (frontend, cada API, e o comando para ver o teste de isolamento).

3. **Seed e refresh**: garantir que, após subir, as MVs dos consumidores já estejam populadas (refresh inicial), senão os painéis de Execução e Cálculo aparecem vazios e confundem a demo.

### Critério de pronto

- `docker-compose up` (ou o wrapper) sobe tudo do zero, sem passo manual.
- As três APIs respondem, o frontend mostra os três painéis populados.
- O teste de isolamento pode ser rodado contra o banco do compose e falha como esperado ao ler a tabela base.

### Instrução explícita para a IA

> O erro mais provável aqui é corrida de inicialização: API sobe antes do banco aplicar migrations, ou frontend sobe antes das APIs. Use healthcheck no Postgres e `depends_on` com condição de saúde. Teste subir do zero (`docker-compose down -v && docker-compose up`) pelo menos uma vez e confirme que não precisa de nenhum toque manual.

---

## FASE 5 — Pipeline CI + GitHub Pages

**Objetivo:** o pipeline que dá sentido à PoC — valida o contrato, detecta breaking change, aplica o banco num Postgres efêmero, roda o teste de isolamento, gera o HTML do contrato e publica no GitHub Pages.

**Depende de:** Fase 1 (contrato e migrations) e Fase 4 (compose reaproveitável).
**Habilita:** Fase 6.

### Entregáveis

1. **Workflow de validação** em `.github/workflows/contract-ci.yml`, disparado em pull request e push. Passos, em ordem:
   - **Lint do contrato** — `datacontract lint` sobre `obra-situacao.odcs.yaml`. Falha se o YAML não for ODCS válido.
   - **Sobe Postgres efêmero** (service container do Actions), aplica as migrations na ordem.
   - **Teste de isolamento** — roda o script da Fase 1; o passo **falha o build** se a leitura da tabela base pelo role consumidor **não** for negada. (Ou seja: se alguém afrouxar o grant, o CI vermelho.)
   - **Verificação view × contrato** — consulta o catálogo do Postgres (`information_schema.columns`) para a view de contrato e compara colunas/tipos com o declarado no ODCS. Diverge → falha. (Isto é a "camada 3" discutida: garante que a view real cumpre o contrato escrito.)

2. **Workflow / passo de breaking change** — o passo mais didático:
   - Compara o contrato do PR com o contrato da branch base usando o comando de detecção de breaking change do `datacontract-cli`.
   - Mudança compatível (ex.: coluna nova opcional) → passa, mas exige que a `version` do contrato tenha subido em *minor*.
   - Mudança incompatível (remover/renomear coluna, alterar enum, apertar nulabilidade) → **falha o build**, a menos que a `version` suba em *major* e haja aprovação de dono (CODEOWNERS).
   - Documentar no workflow, em comentário, qual comando faz a detecção e como interpretar o resultado.

3. **CODEOWNERS** em `.github/` apontando `cadastro/contracts/` para a squad dona — assim uma mudança de contrato exige revisão do dono.

4. **Workflow de publicação do Pages** em `.github/workflows/pages.yml`:
   - Roda `datacontract export html` (ou equivalente) para gerar a página do contrato.
   - Gera também um **índice** `index.html` que lista todos os contratos (nesta PoC, um só, mas o índice é o embrião do "catálogo de descoberta"): nome, domínio, dono, versão, link para a página do contrato.
   - Publica o conjunto no GitHub Pages.

5. **Scripts auxiliares** em `pipeline/` que os workflows chamam (aplicar migrations, rodar teste de isolamento, comparar view×contrato, gerar índice). Manter a lógica em scripts versionados, não embutida em YAML gigante — assim dá para rodar localmente também.

### Critério de pronto

- Um PR que só corrige descrição do contrato → pipeline verde.
- Um PR que **adiciona** uma coluna à view e ao contrato com bump *minor* → verde.
- Um PR que **remove** uma coluna da view sem bump *major* → **vermelho**, com mensagem clara de breaking change.
- Um PR que afrouxa o grant (dá acesso à tabela base ao consumidor) → **vermelho** no teste de isolamento.
- Após merge na branch principal, o GitHub Pages mostra a página do contrato e o índice.

### Instrução explícita para a IA

> Os quatro cenários do critério de pronto **são a demonstração** — eles precisam funcionar de verdade, não só existir no YAML. Depois de escrever os workflows, crie mentalmente (ou como branches de teste na Fase 6) cada um dos quatro PRs e confirme a cor esperada. Se a detecção de breaking change do `datacontract-cli` não cobrir algum caso (ex.: mudança de enum), complemente com um script próprio em `pipeline/` — mas não deixe o cenário sem cobertura. O ponto inteiro da PoC é o pipeline dizer "não" quando deve.

---

## FASE 6 — Documentação final e roteiro de demonstração

**Objetivo:** a documentação que explica como a pipe funciona, e um roteiro reproduzível que prova cada afirmação da PoC. Parte da doc pode ser escrita em paralelo desde a Fase 1; a captura final depende de tudo pronto.

**Depende de:** todas as anteriores.

### Entregáveis

1. **`docs/COMO-FUNCIONA.md`** — a peça central pedida ("documentação falando como funciona a pipe"). Deve explicar, em prosa clara, para alguém que não acompanhou a construção:
   - O conceito: contrato de dados sobre SBA, por que a view é a fronteira.
   - O fluxo de ponta a ponta, seguindo um dado: nasce em `cadastro.obra`, é exposto por `v_pub_obra_situacao`, copiado para as MVs, lido pelas APIs consumidoras, mostrado no frontend.
   - O papel de cada fase do pipeline, passo a passo, explicando **o que cada passo protege**. Não "roda datacontract lint", mas "valida que o contrato é bem-formado, para que uma alteração malformada não chegue aos consumidores".
   - Como o versionamento funciona: o que é minor, o que é major, o que dispara aprovação de dono.
   - Um diagrama (pode ser Mermaid) do fluxo do dado e um do fluxo do pipeline.

2. **`docs/DEMONSTRACAO.md`** — roteiro passo a passo, reproduzível, que um avaliador segue para ver as cinco provas da seção 0.1 acontecendo:
   - Passo a subir tudo localmente e ver os três painéis.
   - Passo a rodar o teste de isolamento e ver o erro de permissão (com o output esperado transcrito).
   - Link para a página do contrato no Pages.
   - Passo a abrir os quatro PRs de teste (compatível, incompatível, afrouxamento de grant, correção) e a cor esperada de cada um — idealmente com PRs de exemplo já criados no repositório para o avaliador só olhar.

3. **README.md completo** — visão geral, arquitetura em um diagrama, como rodar, link para as docs detalhadas.

4. **Quatro branches (ou PRs) de demonstração de breaking change**, correspondentes aos cenários da Fase 5, para que a prova do pipeline seja clicável e não hipotética.

### Critério de pronto

- Uma pessoa que nunca viu o projeto consegue, seguindo `docs/DEMONSTRACAO.md`, reproduzir as cinco provas sem pedir ajuda.
- `docs/COMO-FUNCIONA.md` explica o pipeline em termos de *o que cada passo protege*, não só o que ele faz.

### Instrução explícita para a IA

> Escreva `COMO-FUNCIONA.md` para o leitor que vai *decidir adotar* isto no ECAD real — um gerente técnico, não só um dev. Ele precisa terminar a leitura entendendo por que este mecanismo reduz risco, não só como os arquivos se conectam. Ancore cada passo do pipeline na pergunta "o que quebraria se este passo não existisse?".

---

## Resumo dos entregáveis finais (checklist do que você pediu)

| Pedido original | Onde é entregue | Fase |
|---|---|---|
| 2–3 APIs simples | `cadastro/api`, `execucao/api`, `calculo/api` (3 APIs) | 2 |
| Scripts de banco | `db/` (migrations, roles, grants, MVs) | 1 |
| Pipeline que aplica no banco | `.github/workflows/contract-ci.yml` + `pipeline/` | 5 |
| Contratos versionados | `cadastro/contracts/obra-situacao.odcs.yaml` + SemVer + CODEOWNERS | 1, 5 |
| GH Pages com contrato renderizado | `.github/workflows/pages.yml` + índice de descoberta | 5 |
| Frontend consumindo a API | `frontend/index.html` | 3 |
| Documentação de como a pipe funciona | `docs/COMO-FUNCIONA.md` + `docs/DEMONSTRACAO.md` | 6 |

## Sugestão de sequência de execução

- **Sprint 1 (paralelo):** Fase 0 → depois, simultaneamente, Fases 1, 2, 3 por três agentes.
- **Sprint 2:** Fase 4 (integração) → Fase 5 (pipeline).
- **Sprint 3:** Fase 6 (documentação + PRs de demonstração).

Um agente sozinho executa na ordem 0 → 1 → 2 → 3 → 4 → 5 → 6, sem prejuízo — o paralelismo é oportunidade, não exigência.

---

## O que esta PoC deliberadamente NÃO faz

Registrar aqui evita que a IA executora "melhore" a PoC para além do escopo e a torne pesada demais para o propósito de demonstração.

- Não implementa regra de negócio real de distribuição de direitos.
- Não usa Oracle (usa Postgres como substituto reproduzível).
- Não implementa replicação física entre bancos (usa schemas num banco só, fiel ao isolamento lógico do ECAD).
- Não implementa eventos/mensageria — esta PoC demonstra o mecanismo **view-como-contrato**; o mecanismo de eventos seria uma PoC irmã, separada.
- Não implementa autenticação/autorização de usuário nas APIs (o controle relevante aqui é o do banco, via roles).
- Não persiste o banco fora do container (o Postgres do CI é efêmero por escolha; a instância de servidor que você vai subir depois é passo posterior, fora desta PoC).
- Não monta Backstage nem catálogo sofisticado — o índice HTML no Pages é o embrião de descoberta, propositalmente mínimo.