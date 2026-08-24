'use strict';

const cors = require('cors');
const express = require('express');

const { loadConfig } = require('./config');
const { createPool } = require('./db');
const { CadastroRepository } = require('./repository');
const { createRouter } = require('./routes');

function createApp({ config = loadConfig(), repository } = {}) {
  const app = express();
  const dataRepository = repository || new CadastroRepository(createPool(config.db));

  app.disable('x-powered-by');
  app.use(cors({ origin: config.corsOrigin }));
  app.use(express.json());
  app.use(createRouter(dataRepository));

  app.use((error, _request, response, _next) => {
    // Do not expose database details through the public HTTP boundary.
    response.status(500).json({ error: 'internal server error' });
  });

  return app;
}

module.exports = { createApp };
