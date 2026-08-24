-- Schema dono do produtor Cadastro.

CREATE SCHEMA IF NOT EXISTS cadastro;
ALTER SCHEMA cadastro OWNER TO role_cadastro_owner;

-- Não deixar o PUBLIC descobrir ou criar objetos no domínio por acidente.
REVOKE ALL ON SCHEMA cadastro FROM PUBLIC;
GRANT ALL PRIVILEGES ON SCHEMA cadastro TO role_cadastro_owner;
