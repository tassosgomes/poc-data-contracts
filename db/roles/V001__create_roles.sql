-- FASE 1: roles de banco para os três domínios.
--
-- Este script deve ser executado por um administrador do PostgreSQL (por
-- exemplo, o usuário POSTGRES_USER do container). As senhas abaixo são
-- somente credenciais locais da PoC; em um ambiente real viriam de um
-- secret manager.

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_cadastro_owner') THEN
        CREATE ROLE role_cadastro_owner LOGIN PASSWORD 'cadastro_dev';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_execucao_app') THEN
        CREATE ROLE role_execucao_app LOGIN PASSWORD 'execucao_dev';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_calculo_app') THEN
        CREATE ROLE role_calculo_app LOGIN PASSWORD 'calculo_dev';
    END IF;
END
$$;

-- Os roles podem autenticar, mas não podem administrar o cluster nem criar
-- bancos. O dono do Cadastro não recebe SUPERUSER: isolamento continua
-- verificável mesmo quando a API produtora usa o role de dono.
ALTER ROLE role_cadastro_owner
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    INHERIT PASSWORD 'cadastro_dev';
ALTER ROLE role_execucao_app
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    INHERIT PASSWORD 'execucao_dev';
ALTER ROLE role_calculo_app
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    INHERIT PASSWORD 'calculo_dev';

COMMENT ON ROLE role_cadastro_owner IS
    'Dono do schema cadastro; único role com acesso à tabela base de obras';
COMMENT ON ROLE role_execucao_app IS
    'Aplicação do domínio Execução; lê somente sua MV e a view de contrato';
COMMENT ON ROLE role_calculo_app IS
    'Aplicação do domínio Cálculo; lê somente sua MV e a view de contrato';
