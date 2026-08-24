-- Schema próprio do domínio Execução.

CREATE SCHEMA IF NOT EXISTS execucao;
ALTER SCHEMA execucao OWNER TO role_execucao_app;
REVOKE ALL ON SCHEMA execucao FROM PUBLIC;
GRANT ALL PRIVILEGES ON SCHEMA execucao TO role_execucao_app;
