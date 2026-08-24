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

test('Execução joins local rois with the local cadastral projection', async (t) => {
  let refreshes = 0;
  const repository = {
    async listRois() {
      return [{
        id_rol: 10,
        id_obra: 1,
        valor: '12.50',
        obra_titulo: 'Obra exemplo',
        situacao_cadastral: 'PENDENTE_IDENTIFICACAO'
      }];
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

  const rois = await fetch(`${baseUrl}/rois`);
  assert.equal(rois.status, 200);
  assert.deepEqual(await rois.json(), {
    data: [{
      id_rol: 10,
      id_obra: 1,
      valor: '12.50',
      obra_titulo: 'Obra exemplo',
      situacao_cadastral: 'PENDENTE_IDENTIFICACAO'
    }],
    source: 'execucao.mv_obra_situacao'
  });

  const refresh = await fetch(`${baseUrl}/refresh-situacao`, { method: 'POST' });
  assert.equal(refresh.status, 200);
  assert.deepEqual(await refresh.json(), {
    status: 'refreshed',
    source: 'execucao.mv_obra_situacao'
  });
  assert.equal(refreshes, 1);
});
