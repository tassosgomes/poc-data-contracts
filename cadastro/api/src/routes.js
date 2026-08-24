'use strict';

const express = require('express');

function parseObraId(value) {
  if (!/^\d+$/.test(value)) return null;
  const id = Number(value);
  return Number.isSafeInteger(id) && id > 0 ? id : null;
}

function createRouter(repository) {
  const router = express.Router();

  router.get('/health', (_request, response) => {
    response.json({ status: 'ok' });
  });

  router.get('/obras', async (_request, response, next) => {
    try {
      const rows = await repository.listObras();
      response.json({ data: rows, source: 'cadastro.obra' });
    } catch (error) {
      next(error);
    }
  });

  router.get('/obras/:id/situacao', async (request, response, next) => {
    const idObra = parseObraId(request.params.id);
    if (idObra === null) {
      response.status(400).json({ error: 'id must be a positive integer' });
      return;
    }

    try {
      const rows = await repository.findObraSituacao(idObra);
      response.json({ data: rows, source: 'cadastro.obra' });
    } catch (error) {
      next(error);
    }
  });

  return router;
}

module.exports = { createRouter, parseObraId };
