# Como funciona a PoC

Esta PoC mostra como aplicar contratos de dados a uma arquitetura baseada em
serviços (SBA) sem permitir que os consumidores dependam das tabelas internas
de outro domínio. O cenário usa três domínios do ECAD:

- **Cadastro** é o dono da situação cadastral das obras;
- **Execução** precisa dessa situação para consultar seus róis;
- **Cálculo** precisa dela para decidir se uma distribuição é repassada ou
  retida.

O objetivo não é reproduzir a regra de negócio do ECAD. O objetivo é tornar
observável um mecanismo de governança: uma mudança no produtor só chega aos
consumidores depois que a fronteira publicada, o banco, o contrato escrito e
os consumidores continuam coerentes.

## 1. Resumo para decisão

Um contrato de dados é uma promessa explícita entre o domínio que publica um
dado e os domínios que o consomem. Nesta PoC, a promessa é implementada por
`cadastro.v_pub_obra_situacao`, uma view com quatro colunas estáveis. A tabela
`cadastro.obra` continua privada: ela contém inclusive
`observacao_interna`, que deliberadamente não aparece na view.

Isso reduz quatro riscos que costumam aparecer quando equipes integram
serviços diretamente pelo banco:

| Risco operacional | O que aconteceria sem a PoC | Controle demonstrado |
|---|---|---|
| Acoplamento estrutural | Uma alteração interna na tabela do Cadastro quebra um consumidor ou expõe dados que não eram parte da API. | Consumidores recebem somente a view publicada e as suas MVs locais. |
| Acesso indevido | Um role de Execução ou Cálculo consegue consultar a tabela privada do produtor. | `GRANT SELECT` somente na view e teste negativo de permissão. |
| Mudança incompatível | Um contrato com coluna removida ou enum alterado chega ao merge sem que os consumidores sejam avisados. | Lint, comparação de contrato/view e verificação de breaking change no CI. |
| Origem não auditável | Um usuário não sabe se a tela mostra o dado do dono ou uma cópia stale. | O envelope HTTP e o frontend exibem `source` em cada painel. |

O ganho para adoção real é um limite de responsabilidade claro: Cadastro
pode evoluir seu modelo privado, e Execução/Cálculo podem evoluir seus
modelos locais, desde que a promessa publicada permaneça válida e a evolução
seja revisada pelos consumidores registrados.

## 2. A fronteira do contrato

O contrato mora no repositório do produtor, em
[`cadastro/contracts/obra-situacao.odcs.yaml`](../cadastro/contracts/obra-situacao.odcs.yaml).
Ele está na versão `1.0.0`, é ativo, pertence ao domínio `cadastro` e registra
Execução e Cálculo como consumidores.

A view física é `cadastro.v_pub_obra_situacao` e expõe exatamente:

| Campo | Tipo | Garantia |
|---|---|---|
| `id_obra` | `integer` | Identificador estável e não nulo. |
| `titulo` | `text` | Título corrente e não nulo. |
| `situacao_cadastral` | `text` | Um dos cinco valores publicados. |
| `atualizado_em` | `timestamp with time zone` | Instante da última atualização e não nulo. |

Os valores válidos de `situacao_cadastral` são `LIBERADO`,
`PENDENTE_IDENTIFICACAO`, `EM_DUPLICIDADE`, `BLOQUEADO` e `CANCELADO`.
O tipo enum usado internamente no Cadastro não vaza para a fronteira: a view
publica o tipo físico `text` acordado em
[`docs/INTERFACES.md`](INTERFACES.md).

O envelope das APIs de listagem é:

```json
{
  "data": [],
  "source": "schema.objeto"
}
```

As origens corretas são `cadastro.obra` para o produtor,
`execucao.mv_obra_situacao` para Execução e
`calculo.mv_obra_situacao` para Cálculo. `source` não é um texto decorativo:
é a evidência visível de qual relação realmente forneceu a situação
cadastral.

## 3. Fluxo ponta a ponta de um dado

O caminho abaixo acompanha a situação de uma obra desde a posse do Cadastro
até a tela. As setas tracejadas representam acessos que devem falhar; elas
não são um caminho alternativo aceitável.

```mermaid
flowchart LR
    B[(cadastro.obra<br/>tabela privada)]
    V[[cadastro.v_pub_obra_situacao<br/>fronteira do contrato]]
    EM[(execucao.mv_obra_situacao<br/>cópia local)]
    CM[(calculo.mv_obra_situacao<br/>cópia local)]
    EA[API Execução<br/>GET /rois]
    CA[API Cálculo<br/>GET /distribuicoes]
    PA[API Cadastro<br/>GET /obras]
    UI[frontend/index.html<br/>três painéis + source]

    B -->|Cadastro lê como dono| PA
    B -->|view publica só quatro colunas| V
    V -->|snapshot / refresh| EM
    V -->|snapshot / refresh| CM
    EM --> EA
    CM --> CA
    PA --> UI
    EA --> UI
    CA --> UI
    B -.->|negado pelo PostgreSQL| EM
    B -.->|negado pelo PostgreSQL| CM
```

### O que cada etapa garante

1. **Tabela privada:** o produtor possui o modelo interno e pode manter
   histórico e observações sem transformá-los em dependências externas.
2. **View publicada:** a lista explícita de colunas cria uma superfície
   pequena e revisável. A view é a fronteira; a tabela não é a API.
3. **Materialized views:** cada consumidor mantém uma cópia no próprio
   schema. Isso limita o acoplamento físico e torna eventual a propagação de
   alterações, com refresh explícito.
4. **APIs:** cada serviço consulta seu role e seu objeto local. A API de
   Cadastro pode ler `cadastro.obra`; as APIs consumidoras consultam suas MVs.
5. **Frontend:** a tela torna a proveniência verificável por um revisor sem
   precisar ler SQL: um painel mostra `cadastro.obra`, dois mostram as MVs.

## 4. Isolamento e operação local

O banco é PostgreSQL 16 em um único container, com os schemas lógicos
`cadastro`, `execucao` e `calculo`. O isolamento relevante é de ownership e
privilégio:

- `role_cadastro_owner` é dono do schema e das tabelas privadas do Cadastro;
- `role_execucao_app` é dono do schema Execução e lê sua MV;
- `role_calculo_app` é dono do schema Cálculo e lê sua MV;
- os dois consumidores recebem `USAGE` no schema `cadastro` e `SELECT` apenas
  em `cadastro.v_pub_obra_situacao` para materializar a projeção;
- nenhum consumidor recebe `SELECT` em `cadastro.obra` ou
  `cadastro.obra_situacao_hist`.

A ordem implementada pelo bootstrap é importante:

1. `db/roles/V001__create_roles.sql` cria os roles;
2. `db/cadastro/V001__` até `V004__` criam schema, tabelas, seed e view;
3. `db/roles/V002__grant_contract_view.sql` declara o grant da fronteira;
4. as migrations de `db/execucao/` criam o schema, os róis e a MV;
5. as migrations de `db/calculo/` criam o schema, as distribuições e a MV.

O script [`db/bootstrap.sh`](../db/bootstrap.sh) aplica essa sequência quando
o volume do PostgreSQL é inicializado. O script
[`db/refresh_mvs.sql`](../db/refresh_mvs.sql) atualiza as duas cópias locais
depois de uma alteração no produtor. As duas APIs consumidoras também expõem
`POST /refresh-situacao`, para que o botão da página demonstre esse passo sem
acesso administrativo ao banco.

O [`docker-compose.yml`](../docker-compose.yml) adiciona um healthcheck ao
PostgreSQL e só inicia as APIs depois que o banco está saudável. O
[`run.sh`](../run.sh) sobe a composição em segundo plano e imprime os
endereços locais.

## 5. O que o pipeline protege

O pipeline é uma sequência de gates. Cada gate responde a uma pergunta de
risco, e não apenas executa uma ferramenta. A implementação executável fica
em `.github/workflows/` e `pipeline/`; os nomes e comandos abaixo devem ser
mantidos sincronizados com esses arquivos.

Os auxiliares versionados que sustentam os gates são:

- `pipeline/apply_migrations.sh`, que aplica roles, Cadastro, grants,
  Execução e Cálculo na ordem do Compose;
- `pipeline/run_isolation.sh`, que delega a prova ao script autoritativo
  `db/roles/test_isolation.sh`;
- `pipeline/verify_view_contract.py`, que consulta
  `information_schema.columns` e os valores observados do enum;
- `pipeline/check_contract_compatibility.py`, que executa primeiro
  `datacontract changelog` e depois aplica a política SemVer para remoções,
  tipos, nulabilidade e enums;
- `pipeline/publish_contract.sh`, que roda lint, exporta o HTML e chama
  `pipeline/generate_contract_index.py` para criar o índice do catálogo;
- `pipeline/test_four_scenarios.sh`, que automatiza descrição, adição
  opcional, remoção, enum, nulabilidade e o grant indevido;
- `.github/CODEOWNERS`, que aponta `cadastro/contracts/` para
  `@tassosgomes`.

O workflow [`contract-ci.yml`](../.github/workflows/contract-ci.yml) instala
`datacontract-cli==1.1.1` e PyYAML, executa os gates de banco e compatibilidade
em pull request/push e roda os quatro cenários automatizados. O workflow
[`pages.yml`](../.github/workflows/pages.yml) roda na branch `main` (ou por
`workflow_dispatch`) e publica o catálogo gerado por
`pipeline/publish_contract.sh`.

```mermaid
flowchart TD
    A[Pull request ou push] --> B[Lint do contrato ODCS]
    B -->|válido| C[PostgreSQL efêmero]
    C --> D[Bootstrap das migrations]
    D --> E[Teste de isolamento]
    E -->|tabela base negada| F[View real x contrato YAML]
    F -->|colunas/tipos coerentes| G[Detecção de breaking change + SemVer]
    G -->|aprovado| H[Quatro cenários de compatibilidade e grant]
    H --> I[Export HTML + índice de descoberta]
    I --> J[GitHub Pages]

    B -.-> X[contrato malformado não chega aos consumidores]
    E -.-> Y[grant indevido deixa o CI vermelho]
    F -.-> Z[view divergente deixa o CI vermelho]
    G -.-> W[mudança incompatível exige major/dono]
```

### Gates e proteção correspondente

| Gate | O que verifica | O que quebraria sem ele |
|---|---|---|
| Lint ODCS | O YAML tem a estrutura e os tipos esperados pelo padrão. | Um arquivo que parece contrato, mas não pode ser interpretado por consumidores e ferramentas, seria publicado. |
| PostgreSQL efêmero + migrations | A instalação parte de um banco limpo e a ordem de dependências é reproduzível. | Um contrato passaria no texto, mas falharia na primeira instalação ou em um ambiente novo. |
| Teste de isolamento | `role_execucao_app` não consegue ler `cadastro.obra` e consegue ler a view publicada. | Um grant acidental apagaria a fronteira de ownership sem que uma revisão textual percebesse. |
| View real × contrato | `information_schema.columns` da view bate com as colunas e tipos declarados no ODCS. | O YAML diria uma coisa e o objeto que as APIs materializam entregaria outra. |
| Breaking change + SemVer | Remoção, renomeação, aperto de nulabilidade, alteração de tipo ou enum não passa como mudança compatível. | Um merge poderia quebrar dois consumidores silenciosamente. |
| Quatro cenários | Mudança só de descrição passa; adição opcional exige minor; remoção/enum/nulabilidade exigem major; grant indevido falha isolamento. | Uma política poderia existir no texto, mas não teria regressão executável. |
| Exportação e publicação | O contrato que foi validado vira uma página navegável e um índice de descoberta. | A governança existiria apenas no CI e o revisor não teria um catálogo público para consultar. |

O ponto de controle mais importante é que o pipeline testa três camadas
independentes: o contrato escrito, a view efetivamente criada e o privilégio
que limita a leitura. Um resultado verde só é significativo quando as três
camadas estão alinhadas.

## 6. Versionamento e evolução

O contrato usa SemVer. A versão comunica o impacto esperado para quem já
consome a fronteira:

| Tipo de mudança | Exemplo | Versão esperada | Resultado |
|---|---|---:|---|
| Patch | Corrigir descrição, exemplo ou documentação sem mudar schema/semântica. | `1.0.1` | Compatível; revisão normal. |
| Minor | Adicionar uma coluna opcional à view e ao contrato, preservando as quatro colunas existentes. | `1.1.0` | Compatível; consumidores antigos continuam válidos. |
| Major | Remover/renomear uma coluna, mudar tipo ou nulabilidade, ou remover/alterar um valor do enum. | `2.0.0` | Breaking; exige revisão/aprovação da squad Cadastro e avaliação dos consumidores. |

Adicionar uma coluna obrigatória não é um minor: um consumidor que valida o
schema antigo pode falhar. Da mesma forma, trocar o significado de
`LIBERADO` é breaking mesmo que o nome da coluna permaneça igual. O registro
de `execucao` e `calculo` no contrato existe para tornar explícito quem deve
participar da avaliação.

O versionamento não substitui testes. Um major autorizado ainda precisa
passar pelo lint, pela comparação view × contrato, pelas migrations e pelos
testes de API. O major documenta a decisão e sinaliza aos consumidores que
eles precisam migrar; não transforma uma alteração quebrada em alteração
segura.

## 7. Papel das fases

| Fase | Entrega | Pergunta de risco que responde |
|---|---|---|
| 0 — Fundação | Estrutura e [`INTERFACES.md`](INTERFACES.md). | As trilhas estão implementando a mesma view, envelope e portas? |
| 1 — Produtor | Tabelas privadas, view, MVs, roles, grants, contrato ODCS e refresh. | Quem é dono do dado e qual superfície pode ser consumida? |
| 2 — APIs | Três APIs Express com repositório, configuração por ambiente e Dockerfile. | A fronteira de banco chega à HTTP sem esconder a origem? |
| 3 — Frontend | HTML/JS puro, três painéis, `source`, loading/erro e refresh. | Um humano consegue observar a diferença entre tabela e cópia local? |
| 4 — Integração | Compose, healthcheck, bootstrap e seed populado. | Alguém consegue reproduzir a instalação sem uma sequência manual oculta? |
| 5 — CI/Pages | Gates de contrato, banco, isolamento, breaking change e publicação. | Uma alteração perigosa falha antes do merge e o contrato fica descobrível? |
| 6 — Documentação | Este documento e [`DEMONSTRACAO.md`](DEMONSTRACAO.md). | Um revisor consegue repetir as provas e entender o risco controlado? |

## 8. Limites conscientes

Esta é uma prova de mecanismo, não uma plataforma de produção. Ela não
implementa autenticação de usuário, regra real de distribuição, Oracle,
replicação física, mensageria, agendador de refresh ou persistência do banco
fora do container. Esses limites evitam que componentes acessórios escondam a
ideia principal: uma view versionada pode funcionar como fronteira de dados,
com cópias locais e validação automatizada antes do merge.

Para adoção no ECAD real, os próximos controles seriam gestão de segredos,
observabilidade do atraso das MVs, política de compatibilidade formal,
aprovação de owners, rollout/rollback e operação do banco. A PoC já deixa os
pontos de extensão explícitos: o contrato, a view, os roles, o refresh e os
gates do pipeline.
