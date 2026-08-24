'use strict';

const DEFAULT_PORT = 3001;
const DEFAULT_DB_PORT = 5432;
const CORS_ORIGIN = 'http://localhost:8080';

function integerFromEnvironment(value, fallback, variableName) {
  if (value === undefined || value === '') return fallback;

  const parsed = Number(value);
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > 65535) {
    throw new Error(`${variableName} must be an integer between 1 and 65535`);
  }
  return parsed;
}

/**
 * Build runtime configuration from the interface-defined environment.
 * Keeping this function injectable makes the HTTP layer straightforward to
 * test without opening a database connection.
 */
function loadConfig(environment = process.env) {
  return {
    port: integerFromEnvironment(environment.PORT, DEFAULT_PORT, 'PORT'),
    corsOrigin: CORS_ORIGIN,
    db: {
      host: environment.DB_HOST,
      port: integerFromEnvironment(environment.DB_PORT, DEFAULT_DB_PORT, 'DB_PORT'),
      database: environment.DB_NAME,
      user: environment.DB_USER,
      password: environment.DB_PASSWORD,
      schema: environment.DB_SCHEMA
    }
  };
}

module.exports = {
  CORS_ORIGIN,
  DEFAULT_DB_PORT,
  DEFAULT_PORT,
  loadConfig
};
