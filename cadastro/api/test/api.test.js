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

test('Cadastro API exposes liveness and table-backed obra endpoints', async (t) => {
  const repository = {
    async listObras() {
      return [{
        id_obra: 1,
        titulo: 'Obra exemplo',
        situacao_cadastral: 'LIBERADO',
        atualizado_em: '2026-01-01T00:00:00.000Z'
      }];
    },
    async findObraSituacao(idObra) {
      return idObra === 1 ? [{ id_obra: 1, situacao_cadastral: 'LIBERADO' }] : [];
    }
  };
  const { server, baseUrl } = await start(createApp({
    config: { corsOrigin: 'http://localhost:8080' },
    repository
  }));
  t.after(() => server.close());

  const health = await fetch(`${baseUrl}/health`);
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { status: 'ok' });

  const obras = await fetch(`${baseUrl}/obras`, {
    headers: { Origin: 'http://localhost:8080' }
  });
  assert.equal(obras.status, 200);
  assert.equal(obras.headers.get('access-control-allow-origin'), 'http://localhost:8080');
  assert.deepEqual(await obras.json(), {
    data: [{
      id_obra: 1,
      titulo: 'Obra exemplo',
      situacao_cadastral: 'LIBERADO',
      atualizado_em: '2026-01-01T00:00:00.000Z'
    }],
    source: 'cadastro.obra'
  });

  const situacao = await fetch(`${baseUrl}/obras/1/situacao`);
  assert.deepEqual(await situacao.json(), {
    data: [{ id_obra: 1, situacao_cadastral: 'LIBERADO' }],
    source: 'cadastro.obra'
  });
});

test('Cadastro API rejects malformed obra ids', async (t) => {
  const { server, baseUrl } = await start(createApp({
    config: { corsOrigin: 'http://localhost:8080' },
    repository: { findObraSituacao: async () => { throw new Error('must not query'); } }
  }));
  t.after(() => server.close());

  const response = await fetch(`${baseUrl}/obras/nope/situacao`);
  assert.equal(response.status, 400);
  assert.deepEqual(await response.json(), { error: 'id must be a positive integer' });
});
