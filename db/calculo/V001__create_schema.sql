-- Schema próprio do domínio Cálculo.

CREATE SCHEMA IF NOT EXISTS calculo;
ALTER SCHEMA calculo OWNER TO role_calculo_app;
REVOKE ALL ON SCHEMA calculo FROM PUBLIC;
GRANT ALL PRIVILEGES ON SCHEMA calculo TO role_calculo_app;
