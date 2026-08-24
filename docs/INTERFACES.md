# Contratos de interface entre as trilhas

Este documento é a fonte de verdade compartilhada pelas implementações de
banco, APIs e frontend. Alterações nestas interfaces precisam ser refletidas
nas três trilhas.

## View publicada por Cadastro

Nome qualificado: `cadastro.v_pub_obra_situacao`.

| Coluna | Tipo PostgreSQL | Tipo JSON | Nulo | Significado |
|---|---|---|---|---|
| `id_obra` | `integer` | number inteiro | não | Identificador estável da obra. |
| `titulo` | `text` | string | não | Título corrente da obra. |
| `situacao_cadastral` | `text` | string enum | não | Estado cadastral corrente. |
| `atualizado_em` | `timestamp with time zone` | string ISO 8601 | não | Instante da última atualização cadastral. |

A view expõe exatamente essas quatro colunas. A tabela privada pode ter outros
campos, que não integram o contrato.

Valores válidos para `situacao_cadastral`:

- `LIBERADO`
- `PENDENTE_IDENTIFICACAO`
- `EM_DUPLICIDADE`
- `BLOQUEADO`
- `CANCELADO`

## Envelope HTTP

Toda resposta de listagem usa JSON e o envelope:

```json
{
  "data": [],
  "source": "schema.objeto"
}
```

`data` contém os registros do endpoint. `source` identifica a relação de banco
que forneceu a situação cadastral e deve refletir a consulta real:

| API | Endpoint principal | `source` |
|---|---|---|
| Cadastro | `GET /obras` | `cadastro.obra` |
| Execução | `GET /rois` | `execucao.mv_obra_situacao` |
| Cálculo | `GET /distribuicoes` | `calculo.mv_obra_situacao` |

`GET /obras/:id/situacao` usa o mesmo envelope e devolve zero ou um registro.
Respostas de saúde usam `{ "status": "ok" }`. O refresh das projeções responde
com `{ "status": "refreshed", "source": "<MV local>" }`.

## Portas

| Serviço | Porta no host |
|---|---:|
| PostgreSQL | 5432 |
| API Cadastro | 3001 |
| API Execução | 3002 |
| API Cálculo | 3003 |
| Frontend | 8080 |

## Configuração das APIs

Cada API lê exclusivamente estas variáveis:

| Variável | Significado |
|---|---|
| `PORT` | Porta HTTP da API (`3001`, `3002` ou `3003`). |
| `DB_HOST` | Host PostgreSQL. |
| `DB_PORT` | Porta PostgreSQL, padrão `5432`. |
| `DB_NAME` | Nome do banco. |
| `DB_USER` | Role do domínio. |
| `DB_PASSWORD` | Senha do role do domínio. |
| `DB_SCHEMA` | Schema próprio: `cadastro`, `execucao` ou `calculo`. |

As credenciais em runtime são `role_cadastro_owner`, `role_execucao_app` e
`role_calculo_app`, respectivamente. Consumidores consultam somente sua MV
local; nenhuma query de API consumidora referencia objetos `cadastro.*`.

## CORS e endereços para o frontend

As APIs aceitam requisições do frontend local em `http://localhost:8080`. O
frontend acessa `http://localhost:3001`, `http://localhost:3002` e
`http://localhost:3003`, sem acesso direto ao PostgreSQL.

