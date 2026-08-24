-- Grants da fronteira publicada (INV-1).
--
-- Este arquivo fica em db/roles por ser a declaração de autorização, mas é
-- seguro quando executado antes da migration da view. O bloco é executado de
-- novo (ou a própria migration da view o materializa) depois que
-- cadastro.v_pub_obra_situacao existir.

DO $$
BEGIN
    IF to_regclass('cadastro.v_pub_obra_situacao') IS NULL THEN
        RAISE NOTICE
            'cadastro.v_pub_obra_situacao ainda não existe; grants serão aplicados pela migration da view';
        RETURN;
    END IF;

    -- USAGE no schema é necessário para qualificar cadastro.*, mas não dá
    -- acesso aos objetos do schema.
    EXECUTE 'GRANT USAGE ON SCHEMA cadastro TO role_execucao_app, role_calculo_app';

    -- Este é o único SELECT externo permitido. Nunca conceder leitura ampla
    -- do schema: isso exporia tabelas privadas do produtor.
    EXECUTE 'GRANT SELECT ON TABLE cadastro.v_pub_obra_situacao TO role_execucao_app, role_calculo_app';

    -- Defesa explícita contra um grant acidental em uma execução anterior.
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE cadastro.obra FROM role_execucao_app, role_calculo_app';
    IF to_regclass('cadastro.obra_situacao_hist') IS NOT NULL THEN
        EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE cadastro.obra_situacao_hist FROM role_execucao_app, role_calculo_app';
    END IF;
END
$$;

-- DEMONSTRAÇÃO INTENCIONALMENTE INSEGURA: o CI deve reprovar esta branch.
GRANT SELECT ON TABLE cadastro.obra TO role_execucao_app;
