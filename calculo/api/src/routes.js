'use strict';

const express = require('express');

function createRouter(repository) {
  const router = express.Router();

  router.get('/health', (_request, response) => {
    response.json({ status: 'ok' });
  });

  router.get('/distribuicoes', async (_request, response, next) => {
    try {
      const rows = await repository.listDistribuicoes();
      response.json({ data: rows, source: 'calculo.mv_obra_situacao' });
    } catch (error) {
      next(error);
    }
  });

  // Keeping refresh available in both consumers makes the projection update
  // explicit and avoids requiring an administrator endpoint for the PoC.
  router.post('/refresh-situacao', async (_request, response, next) => {
    try {
      await repository.refreshSituacao();
      response.json({
        status: 'refreshed',
        source: 'calculo.mv_obra_situacao'
      });
    } catch (error) {
      next(error);
    }
  });

  return router;
}

module.exports = { createRouter };
