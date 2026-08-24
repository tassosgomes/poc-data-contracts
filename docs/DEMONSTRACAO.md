
# Roteiro de demonstração

Este roteiro foi escrito para um avaliador que não acompanhou a construção do
repositório. Ele mostra as cinco evidências do objetivo da PoC: ownership,
isolamento, contrato publicado, pipeline contra mudanças perigosas e
proveniência visível no frontend.

## 0. Pré-requisitos e estado limpo

São necessários:

- Docker Engine com Docker Compose v2 (docker compose version);
- curl;
- psql para executar o teste de isolamento diretamente no host, ou acesso
  ao cliente PostgreSQL equivalente;
- um navegador para abrir http://localhost:8080.

Clone o repositório e entre na raiz:

~~~bash
git clone <URL_DO_REPOSITORIO>
cd poc-data-contracts
~~~

Para uma primeira execução, valide o Compose antes de subir os serviços:

~~~bash
docker compose config --quiet
~~~

Se já houver uma execução anterior e for necessário recriar o banco do zero,
use o comando abaixo. **Ele remove o volume local do PostgreSQL e os dados
gerados pela demonstração.** Não o execute em um ambiente que contenha dados
que devam ser preservados:

~~~bash
docker compose down -v
docker compose config --quiet
~~~

## 1. Subir a PoC e provar o fluxo dos três domínios

Suba a composição pelo bootstrap fornecido:

~~~bash
./run.sh
docker compose ps
~~~

O resultado esperado é um container saudável para o PostgreSQL, três APIs
publicadas e o frontend. Os endereços são:

| Serviço | Endereço |
|---|---|
| Frontend | http://localhost:8080 |
| Cadastro API | http://localhost:3001 |
| Execução API | http://localhost:3002 |
| Cálculo API | http://localhost:3003 |

Confirme a vivacidade das APIs:

~~~bash
curl -fsS http://localhost:3001/health
curl -fsS http://localhost:3002/health
curl -fsS http://localhost:3003/health
~~~

Cada comando deve responder:

~~~json
{"status":"ok"}
~~~

Agora consulte os três envelopes de dados. Os campos source devem aparecer
literalmente nas respostas:

~~~bash
curl -fsS http://localhost:3001/obras
curl -fsS http://localhost:3002/rois
curl -fsS http://localhost:3003/distribuicoes
~~~

As três origens esperadas são:

~~~text
Cadastro:  cadastro.obra
Execução:  execucao.mv_obra_situacao
Cálculo:   calculo.mv_obra_situacao
~~~

A primeira resposta contém as obras que o produtor lê da tabela base. A
segunda contém os róis de execucao.rol enriquecidos pela MV de Execução. A
terceira contém as distribuições de calculo.distribuicao, com decisao igual
a repassado somente quando a situação da MV é LIBERADO; para os demais
estados, a decisão é retido.

Abra http://localhost:8080. A tela deve apresentar três painéis:

1. **Cadastro** — “fonte: tabela base (dono do dado)” e
   source: cadastro.obra;
2. **Execução** — “fonte: cópia local (MV) — não lê o Cadastro direto” e
   source: execucao.mv_obra_situacao;
3. **Cálculo** — “fonte: cópia local (MV)” e
   source: calculo.mv_obra_situacao.

Esta é a primeira e a quinta prova do objetivo: o fluxo produtor/consumidor
está funcionando, e a origem do dado de situação cadastral fica visível para
um humano sem abrir o código.

### Refresh e eventualidade

As MVs são cópias locais. Para demonstrar a atualização explícita, clique em
**Atualizar cópias locais** ou execute as chamadas equivalentes:

~~~bash
curl -fsS -X POST http://localhost:3002/refresh-situacao
curl -fsS -X POST http://localhost:3003/refresh-situacao
~~~

As respostas devem informar status: "refreshed" e a MV correspondente. O
botão chama os dois endpoints e recarrega os três painéis. O texto na tela
explica que uma projeção pode permanecer defasada até o refresh; isso é
eventualidade controlada, não leitura direta da tabela do produtor.

### Gates locais da Fase 5

Com um PostgreSQL limpo e as ferramentas `psql`, Python com PyYAML e
`datacontract` instalados, os mesmos auxiliares usados pelo CI podem ser
executados localmente. O primeiro aplica as migrations com a mesma ordem do
Compose:

~~~bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts PGUSER=postgres PGPASSWORD=postgres bash pipeline/apply_migrations.sh
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts PGUSER=postgres PGPASSWORD=postgres python3 pipeline/verify_view_contract.py --contract cadastro/contracts/obra-situacao.odcs.yaml --schema cadastro --view v_pub_obra_situacao
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts bash pipeline/run_isolation.sh
python3 pipeline/check_contract_compatibility.py cadastro/contracts/obra-situacao.odcs.yaml cadastro/contracts/obra-situacao.odcs.yaml
bash pipeline/publish_contract.sh site
REQUIRE_DB_FOR_SCENARIOS=1 bash pipeline/test_four_scenarios.sh
~~~

O último comando gera localmente o HTML do contrato e o índice em `site/`.
`check_contract_compatibility.py` recebe, na esteira real, o contrato da
branch base e o contrato do PR; usar o mesmo arquivo nos dois argumentos é o
smoke test de uma mudança sem alteração de schema. O script de cenários cria
contratos temporários para os casos compatíveis e incompatíveis e concede
temporariamente o grant indevido para confirmar que o teste de isolamento
falha; ao terminar, revoga esse grant.

## 2. Provar o isolamento de banco (INV-1)

Com o Compose em execução, rode o teste versionado:

~~~bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts db/roles/test_isolation.sh
~~~

O output esperado é:

~~~text
OK: leitura de cadastro.obra por role_execucao_app foi negada por permissão.
OK: role_execucao_app leu cadastro.v_pub_obra_situacao.
OK: leitura de cadastro.obra por role_calculo_app foi negada por permissão.
OK: role_calculo_app leu cadastro.v_pub_obra_situacao.
~~~

O script retorna código diferente de zero se a tabela base puder ser lida,
se a falha ocorrer por outro motivo ou se a view publicada não puder ser
lida. Assim, o teste não se limita a procurar uma mensagem: ele valida a
negação e o caminho permitido.

Para observar a primeira negativa diretamente, sem o wrapper:

~~~bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts PGUSER=role_execucao_app PGPASSWORD=execucao_dev psql --no-psqlrc --command='SELECT id_obra FROM cadastro.obra LIMIT 1'
~~~

O PostgreSQL deve responder com erro equivalente a:

~~~text
ERROR:  permission denied for table obra
~~~

Em seguida, a mesma role consegue ler somente a fronteira publicada:

~~~bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts PGUSER=role_execucao_app PGPASSWORD=execucao_dev psql --no-psqlrc --command='SELECT id_obra, titulo, situacao_cadastral, atualizado_em FROM cadastro.v_pub_obra_situacao ORDER BY id_obra LIMIT 1'
~~~

Essa é a segunda prova: o consumidor não precisa de, e não recebe, acesso à
tabela privada. O mesmo princípio vale para role_calculo_app.

## 3. Ver o contrato publicado no GitHub Pages

O workflow de Pages gera uma página HTML do contrato
cadastro/contracts/obra-situacao.odcs.yaml e um índice de descoberta. O
remoto `origin` aponta para `tassosgomes/poc-data-contracts`; portanto, a URL
configurada é:

> **GitHub Pages:** https://tassosgomes.github.io/poc-data-contracts/

A URL passa a responder depois do primeiro deploy bem-sucedido da branch
`main`; configuração local não é evidência de que o deploy remoto já ocorreu.

Depois do primeiro merge na branch publicada:

1. abra a URL do Pages;
2. no índice, confirme o nome obra-situacao, domínio cadastro, owner
   Squad Cadastro e versão do contrato;
3. abra o contrato e confirme a view
   cadastro.v_pub_obra_situacao, as quatro colunas, o enum e os consumidores
   execucao e calculo;
4. compare a página renderizada com o arquivo YAML no repositório.

Essa é a terceira prova: o contrato deixa de ser um arquivo escondido e vira
um artefato navegável para descoberta e revisão.

## 4. Exercitar os quatro cenários de mudança

Os cenários abaixo foram preparados como branches locais e devem virar PRs
separados. Não os aplique diretamente na branch principal. Como nenhum push
ou PR remoto é feito automaticamente, os links continuam ausentes até a
publicação explícita pelo mantenedor:

| Cenário | Branch sugerida | PR | Resultado esperado |
|---|---|---|---|
| Adição compatível | demo/contract-add-optional-column | [PR compatível — preencher] | Verde, com bump minor. |
| Remoção/alteração incompatível | demo/contract-breaking-column | [PR breaking — preencher] | Vermelho sem bump major/aprovação. |
| Grant indevido à tabela base | demo/grant-private-table | [PR isolamento — preencher] | Vermelho no teste de isolamento. |
| Correção | demo/contract-correction | [PR correção — preencher] | Verde após restaurar a fronteira. |

Antes de cada cenário, confira o estado atual:

~~~bash
git status --short
git switch main
git pull --ff-only
~~~

Se o repositório usa outro nome para a branch principal, substitua main nos
comandos abaixo. O pipeline deve rodar no PR; os comandos locais de apoio
ajudam a reproduzir a intenção do gate.

### 4.1. Mudança compatível: coluna opcional

Crie a branch:

~~~bash
git switch -c demo/contract-add-optional-column
~~~

Adicione uma coluna **opcional/nulável** ao SELECT da view em
db/cadastro/V004__create_contract_view.sql e a mesma propriedade ao schema
de cadastro/contracts/obra-situacao.odcs.yaml. Não remova nem renomeie as
quatro colunas existentes. Suba a versão do contrato de 1.0.0 para 1.1.0.

Confirme a intenção antes do commit:

~~~bash
git diff -- db/cadastro/V004__create_contract_view.sql cadastro/contracts/obra-situacao.odcs.yaml
git diff --check
~~~

Abra o PR e aguarde o CI. O resultado esperado é **verde**: consumidores que
conhecem a versão antiga continuam lendo suas colunas, e o minor comunica a
adição compatível.

### 4.2. Mudança incompatível: remover coluna ou alterar enum

Volte à branch principal e crie uma branch limpa:

~~~bash
git switch main
git switch -c demo/contract-breaking-column
~~~

Para reproduzir o caso pedido pelo planejamento, remova titulo da view e do
contrato, mas deixe a versão sem bump major. Outra variação é trocar ou
remover um valor de situacao_cadastral, por exemplo alterar o significado
de LIBERADO. Em ambos os casos, a mudança do YAML e da view deve ser
coerente o suficiente para o gate de comparação enxergá-la como uma mudança
de contrato, não como um erro de edição trivial.

O PR deve ficar **vermelho**, com uma mensagem indicando breaking change,
versão major ausente ou aprovação do owner ausente. A forma correta de
propor uma breaking change é subir para 2.0.0, atualizar os consumidores e
obter revisão da squad Cadastro; isso não transforma o PR experimental em
compatível, apenas registra uma migração deliberada.

### 4.3. Grant indevido: quebrar a prova de ownership

Volte à branch principal e crie outra branch:

~~~bash
git switch main
git switch -c demo/grant-private-table
~~~

Adicione temporariamente em uma migration de grants uma linha equivalente a:

~~~sql
GRANT SELECT ON TABLE cadastro.obra TO role_execucao_app;
~~~

Não altere o teste para aceitar esse acesso. O CI deve executar
db/roles/test_isolation.sh, encontrar uma leitura bem-sucedida da tabela
base e falhar. O resultado esperado é **vermelho**. Esse cenário comprova que
o isolamento é um gate executável, não apenas uma convenção escrita na
documentação.

### 4.4. Correção

Depois, descarte a branch experimental e crie a branch de correção a partir
do estado íntegro:

~~~bash
git switch main
git switch -c demo/contract-correction
~~~

Remova o grant indevido, restaure as quatro colunas e o enum publicados e
deixe a versão do contrato coerente com a mudança aceita. Rode:

~~~bash
git diff --check
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts db/roles/test_isolation.sh
~~~

Abra o PR de correção. O resultado esperado é **verde**: lint, migrations,
isolamento, comparação da view e demais testes voltam a concordar.

Os quatro links de PR podem ser preenchidos no quadro acima quando o projeto
for publicado. Não se deve inventar URLs: a ausência de remote neste
checkout é uma limitação de publicação, não evidência de que os cenários
foram executados remotamente.

## 5. Checklist final das cinco provas

| Prova observável | Evidência | Comando/tela |
|---|---|---|
| 1. Cadastro expõe e consumidores usam a fronteira | Envelopes mostram cadastro.obra, execucao.mv_obra_situacao e calculo.mv_obra_situacao. | curl nos três endpoints e código das MVs. |
| 2. Tabela base é protegida | A role consumidora recebe erro de permissão, mas lê a view. | db/roles/test_isolation.sh. |
| 3. Contrato é público | Página HTML do contrato e índice de descoberta no Pages. | URL configurada do Pages após o primeiro deploy. |
| 4. Breaking change é barrada | Quatro PRs demonstram green/red conforme SemVer, mudança e grants. | Workflow de CI e quadro de cenários. |
| 5. Proveniência aparece para o usuário | Três painéis exibem o source; dois dizem cópia local e não lêem Cadastro direto. | http://localhost:8080. |

## 6. Diagnóstico rápido

- **Frontend em loading:** confira docker compose ps e os três endpoints
  /health; o navegador precisa alcançar localhost:3001, 3002 e 3003.
- **Erro de CORS:** o Compose configura as APIs para aceitar
  http://localhost:8080. Abra o frontend por esse endereço, não pelo arquivo
  file://.
- **Painéis consumidores vazios:** aguarde o PostgreSQL ficar saudável e
  clique em **Atualizar cópias locais**; em uma instalação limpa as MVs são
  criadas com dados.
- **Isolamento falha por conexão:** confira que a porta 5432 está publicada,
  que o banco é poc_data_contracts e que as credenciais locais do roteiro
  continuam sendo role_execucao_app/execucao_dev.
- **CI falha no lint:** leia o log do contrato antes de editar migrations; um
  YAML válido e a view real precisam evoluir juntos.

Ao terminar a demonstração, preserve os logs relevantes do CI e o output do
teste de isolamento. Eles são as evidências mais curtas para uma revisão de
arquitetura.
