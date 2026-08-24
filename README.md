
# PoC — Contratos de Dados sobre Service-Based Architecture

Esta PoC demonstra o ciclo completo de um contrato de dados em um cenário
simplificado do ECAD: o domínio Cadastro é dono da situação cadastral de
obras, e os domínios Execução e Cálculo consomem uma fronteira publicada sem
ler a tabela privada do produtor.

O banco é PostgreSQL 16; as APIs são Node.js + Express; o frontend é HTML,
CSS e JavaScript puro. A composição local sobe todos os serviços sem build do
frontend.

## O que a PoC prova

Um revisor deve conseguir observar:

1. Cadastro expõe o contrato e Execução/Cálculo consomem cópias locais;
2. uma leitura de cadastro.obra por um role consumidor falha por permissão;
3. o contrato ODCS é renderizado como página navegável no GitHub Pages;
4. mudanças compatíveis passam e mudanças incompatíveis ou grants indevidos
   deixam o pipeline vermelho;
5. os três dados aparecem no frontend com o campo source visível, mostrando
   tabela base no produtor e MV local nos consumidores.

A regra de negócio é propositalmente mínima. Em Cálculo, somente obras
LIBERADO são marcadas como repassado; todos os outros estados resultam em
retido. O foco é a fronteira, o isolamento e o ciclo de validação.

## Arquitetura

~~~mermaid
flowchart LR
    subgraph DB[PostgreSQL 16 - um banco, três schemas]
        C[(cadastro.obra<br/>privada)]
        V[[cadastro.v_pub_obra_situacao<br/>view de contrato]]
        E[(execucao.mv_obra_situacao<br/>cópia local)]
        K[(calculo.mv_obra_situacao<br/>cópia local)]
        R[(execucao.rol)]
        D[(calculo.distribuicao)]
    end

    C -->|dono Cadastro| APIc[API Cadastro :3001]
    C --> V
    V --> E
    V --> K
    R --> APIe[API Execução :3002]
    E --> APIe
    D --> APIk[API Cálculo :3003]
    K --> APIk
    APIc --> UI[Frontend :8080]
    APIe --> UI
    APIk --> UI
    C -.->|SELECT negado| E
    C -.->|SELECT negado| K
~~~

A view publicada é a fronteira: ela expõe exatamente id_obra, titulo,
situacao_cadastral e atualizado_em. A tabela privada pode conter
observacao_interna, mas esse campo não integra o contrato.

## Contrato e interfaces

O contrato vive no repositório do produtor:

- [contrato ODCS](cadastro/contracts/obra-situacao.odcs.yaml);
- [interfaces entre trilhas](docs/INTERFACES.md);
- [documentação do fluxo e dos riscos](docs/COMO-FUNCIONA.md);
- [roteiro reproduzível](docs/DEMONSTRACAO.md).

A view física é cadastro.v_pub_obra_situacao. Os estados publicados de
situacao_cadastral são LIBERADO, PENDENTE_IDENTIFICACAO, EM_DUPLICIDADE,
BLOQUEADO e CANCELADO.

As respostas de listagem seguem o envelope:

~~~json
{
  "data": [],
  "source": "schema.objeto"
}
~~~

| API | Endpoint principal | source |
|---|---|---|
| Cadastro | GET /obras | cadastro.obra |
| Execução | GET /rois | execucao.mv_obra_situacao |
| Cálculo | GET /distribuicoes | calculo.mv_obra_situacao |

As credenciais de runtime são role_cadastro_owner,
role_execucao_app e role_calculo_app. Os consumidores não recebem SELECT nas
tabelas privadas de Cadastro.

## Como executar localmente

Pré-requisitos: Docker Engine com Docker Compose v2, curl e um navegador.

Valide a configuração e suba tudo:

~~~bash
docker compose config --quiet
./run.sh
docker compose ps
~~~

O script imprime:

- frontend em http://localhost:8080;
- API Cadastro em http://localhost:3001;
- API Execução em http://localhost:3002;
- API Cálculo em http://localhost:3003;
- o comando do teste de isolamento.

Verifique as APIs:

~~~bash
curl -fsS http://localhost:3001/health
curl -fsS http://localhost:3002/health
curl -fsS http://localhost:3003/health
curl -fsS http://localhost:3001/obras
curl -fsS http://localhost:3002/rois
curl -fsS http://localhost:3003/distribuicoes
~~~

Depois abra http://localhost:8080. Os três painéis exibem dados e a origem
source da resposta. O botão Atualizar cópias locais chama
POST /refresh-situacao nas APIs de Execução e Cálculo e recarrega a tela.

Para reconstruir um banco descartável do zero:

~~~bash
docker compose down -v
./run.sh
~~~

O parâmetro -v remove o volume postgres-data; não use esse comando quando
houver dados locais que precisem ser preservados.

## Testes

Teste o isolamento que materializa o INV-1:

~~~bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts db/roles/test_isolation.sh
~~~

O resultado esperado é uma negativa para cadastro.obra e uma leitura bem
sucedida de cadastro.v_pub_obra_situacao:

~~~text
OK: leitura de cadastro.obra por role_execucao_app foi negada por permissão.
OK: role_execucao_app leu cadastro.v_pub_obra_situacao.
OK: leitura de cadastro.obra por role_calculo_app foi negada por permissão.
OK: role_calculo_app leu cadastro.v_pub_obra_situacao.
~~~

As suítes unitárias das APIs usam Node Test Runner:

~~~bash
(cd cadastro/api && npm ci && npm test)
(cd execucao/api && npm ci && npm test)
(cd calculo/api && npm ci && npm test)
~~~

A ordem das migrations e os ownerships estão documentados em
[db/README.md](db/README.md). O bootstrap do container está em
[db/bootstrap.sh](db/bootstrap.sh), e o refresh manual está em
[db/refresh_mvs.sql](db/refresh_mvs.sql).

## CI, breaking changes e GitHub Pages

A validação contínua deve ser lida junto dos workflows em
.github/workflows/ e dos scripts em pipeline/. Ela valida o contrato ODCS,
instala o banco em PostgreSQL efêmero, executa o teste de isolamento, compara
a view real com o contrato, verifica breaking changes e publica o HTML do
contrato no Pages.

- [CI de contrato](.github/workflows/contract-ci.yml): lint, migrations,
  isolamento, view × contrato, SemVer e cenários de regressão;
- [publicação no Pages](.github/workflows/pages.yml): lint, exportação HTML e
  índice de descoberta;
- [CODEOWNERS](.github/CODEOWNERS): revisão da squad dona do contrato.

Os auxiliares da esteira são `pipeline/apply_migrations.sh`,
`pipeline/run_isolation.sh`, `pipeline/verify_view_contract.py`,
`pipeline/check_contract_compatibility.py`,
`pipeline/test_four_scenarios.sh` e `pipeline/publish_contract.sh`.
O catálogo é gerado por `pipeline/generate_contract_index.py` e as mudanças
em `cadastro/contracts/` exigem o owner declarado em `.github/CODEOWNERS`.

Para reproduzir localmente os gates, com PostgreSQL, `psql`, PyYAML e
`datacontract-cli==1.1.1` disponíveis, veja os comandos na seção de gates
locais de [`docs/DEMONSTRACAO.md`](docs/DEMONSTRACAO.md).

A política de evolução é:

- patch para descrição, exemplos ou documentação;
- minor para uma coluna opcional/nulável adicional;
- major para remover/renomear coluna, mudar tipo ou nulabilidade, ou alterar
  o enum;
- mudança major exige revisão da squad Cadastro e avaliação de Execução e
  Cálculo.

URL configurada para o Pages:
https://tassosgomes.github.io/poc-data-contracts/ (fica disponível após o
primeiro deploy bem-sucedido da branch `main`). Os quatro cenários também
existem como branches locais `demo/*`; o roteiro explica como publicá-los
como PRs sem inventar links que ainda não existem no GitHub.

## Estrutura

~~~text
cadastro/
  api/                         API e testes do produtor
  contracts/                   contrato ODCS, dono Cadastro
calculo/api/                   API e testes do consumidor
db/                            migrations, roles, isolamento e refresh
docs/                          interfaces, explicação e demonstração
execucao/api/                  API e testes do consumidor
frontend/index.html            frontend sem framework ou build
pipeline/                      auxiliares executados pelo CI
.github/workflows/             workflows de CI e GitHub Pages
docker-compose.yml             PostgreSQL, APIs e frontend
run.sh                         bootstrap local e URLs
~~~

## Limites intencionais

A PoC não implementa autenticação de usuário, regra real de distribuição,
Oracle, replicação física, mensageria, agendamento produtivo de refresh ou
persistência do banco fora do container. Esses limites mantêm o experimento
pequeno e deixam nítida a tese: uma view versionada pode funcionar como
fronteira, com cópias locais e gates automatizados antes do merge.
