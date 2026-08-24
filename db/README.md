# Banco da PoC

## Ordem de aplicação

As migrations são SQL idempotente e pressupõem PostgreSQL 16. O usuário que
as aplica precisa ser administrador do banco, pois cria roles, schemas e
transfere a propriedade dos objetos. A ordem lógica é:

1. `db/roles/V001__create_roles.sql`
2. Todas as migrations de `db/cadastro/` (`V001__` até `V004__`): cria o
   schema dono, o modelo privado, o seed e a view publicada.
3. `db/roles/V002__grant_contract_view.sql`: registra explicitamente a
   autorização da fronteira. O arquivo é tolerante se for executado antes da
   view e também há um grant de segurança na migration da própria view.
4. Todas as migrations de `db/execucao/`: schema, tabela local e
   `execucao.mv_obra_situacao`.
5. Todas as migrations de `db/calculo/`: schema, tabela local e
   `calculo.mv_obra_situacao`.
6. `db/refresh_mvs.sql`, caso seja necessário repopular as projeções após
   alterar dados em `cadastro.obra`.

Um bootstrap que percorre `db/roles`, `db/cadastro`, `db/execucao` e
`db/calculo` em ordem também funciona: `V002__grant_contract_view.sql` não
falha antes da view, e `db/cadastro/V004__create_contract_view.sql` aplica as
grants antes de as MVs serem criadas.

## Objetos e ownership

| Domínio | Schema/objeto | Owner | Uso externo |
|---|---|---|---|
| Cadastro | `cadastro.obra` | `role_cadastro_owner` | nenhum |
| Cadastro | `cadastro.obra_situacao_hist` | `role_cadastro_owner` | nenhum |
| Cadastro | `cadastro.v_pub_obra_situacao` | `role_cadastro_owner` | `SELECT` dos dois consumidores |
| Execução | `execucao.rol` | `role_execucao_app` | somente o próprio app |
| Execução | `execucao.mv_obra_situacao` | `role_execucao_app` | somente o próprio app |
| Cálculo | `calculo.distribuicao` | `role_calculo_app` | somente o próprio app |
| Cálculo | `calculo.mv_obra_situacao` | `role_calculo_app` | somente o próprio app |

`role_execucao_app` e `role_calculo_app` recebem `USAGE` no schema `cadastro`
e `SELECT` somente em `cadastro.v_pub_obra_situacao`. Não existe grant de
`SELECT` em `cadastro.obra` nem em `cadastro.obra_situacao_hist`; a ausência é
verificada explicitamente pelo script de isolamento.

## Teste de isolamento

Com o banco acessível e as migrations aplicadas:

```bash
PGHOST=localhost PGPORT=5432 PGDATABASE=poc_data_contracts \
  db/roles/test_isolation.sh
```

O script conecta como `role_execucao_app`, exige erro de permissão ao
consultar `cadastro.obra` e depois exige sucesso ao consultar a view publicada.
Para outro ambiente, use `ISOLATION_DB_USER` e `ISOLATION_DB_PASSWORD`; os
defaults locais são `role_execucao_app` e `execucao_dev`.
