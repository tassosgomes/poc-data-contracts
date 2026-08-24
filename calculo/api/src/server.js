'use strict';

const { loadConfig } = require('./config');
const { createPool } = require('./db');
const { CalculoRepository } = require('./repository');
const { createApp } = require('./app');

const config = loadConfig();
const pool = createPool(config.db);
const app = createApp({ config, repository: new CalculoRepository(pool) });
const server = app.listen(config.port, () => {
  console.log(`Cálculo API listening on port ${config.port}`);
});

function shutdown(signal) {
  server.close(() => {
    pool.end().finally(() => process.exit(0));
  });
  setTimeout(() => process.exit(1), 10_000).unref();
  console.error(`Received ${signal}; shutting down`);
}

process.once('SIGTERM', () => shutdown('SIGTERM'));
process.once('SIGINT', () => shutdown('SIGINT'));
