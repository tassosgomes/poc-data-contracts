'use strict';

const assert = require('node:assert/strict');
const http = require('node:http');
const test = require('node:test');

const { createApp } = require('../src/app');

function start(app) {
  return new Promise((resolve) => {
    const server = http.createServer(app).listen(0, '127.0.0.1', () => {
      const { port } = server.address();
      resolve({ server, baseUrl: `http://127.0.0.1:${port}` });
    });
  });
}

test('Cálculo decides repassado only for LIBERADO rows from its local MV', async (t) => {
  let refreshes = 0;
  const repository = {
    async listDistribuicoes() {
      return [
        {
          id_distribuicao: 20,
          id_obra: 1,
          valor: '100.00',
          situacao_cadastral: 'LIBERADO',
          decisao: 'repassado'
        },
        {
          id_distribuicao: 21,
          id_obra: 2,
          valor: '50.00',
          situacao_cadastral: 'BLOQUEADO',
          decisao: 'retido'
        }
      ];
    },
    async refreshSituacao() {
      refreshes += 1;
    }
  };
  const { server, baseUrl } = await start(createApp({
    config: { corsOrigin: 'http://localhost:8080' },
    repository
  }));
  t.after(() => server.close());

  const distribuicoes = await fetch(`${baseUrl}/distribuicoes`, {
    headers: { Origin: 'http://localhost:8080' }
  });
  assert.equal(distribuicoes.status, 200);
  assert.equal(distribuicoes.headers.get('access-control-allow-origin'), 'http://localhost:8080');
  assert.deepEqual(await distribuicoes.json(), {
    data: [
      {
        id_distribuicao: 20,
        id_obra: 1,
        valor: '100.00',
        situacao_cadastral: 'LIBERADO',
        decisao: 'repassado'
      },
      {
        id_distribuicao: 21,
        id_obra: 2,
        valor: '50.00',
        situacao_cadastral: 'BLOQUEADO',
        decisao: 'retido'
      }
    ],
    source: 'calculo.mv_obra_situacao'
  });

  const refresh = await fetch(`${baseUrl}/refresh-situacao`, { method: 'POST' });
  assert.equal(refresh.status, 200);
  assert.deepEqual(await refresh.json(), {
    status: 'refreshed',
    source: 'calculo.mv_obra_situacao'
  });
  assert.equal(refreshes, 1);
});
