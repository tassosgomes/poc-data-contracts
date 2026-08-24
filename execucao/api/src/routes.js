'use strict';

const express = require('express');

function createRouter(repository) {
  const router = express.Router();

  router.get('/health', (_request, response) => {
    response.json({ status: 'ok' });
  });

  router.get('/rois', async (_request, response, next) => {
    try {
      const rows = await repository.listRois();
      response.json({ data: rows, source: 'execucao.mv_obra_situacao' });
    } catch (error) {
      next(error);
    }
  });

  router.post('/refresh-situacao', async (_request, response, next) => {
    try {
      await repository.refreshSituacao();
      response.json({
        status: 'refreshed',
        source: 'execucao.mv_obra_situacao'
      });
    } catch (error) {
      next(error);
    }
  });

  return router;
}

module.exports = { createRouter };
