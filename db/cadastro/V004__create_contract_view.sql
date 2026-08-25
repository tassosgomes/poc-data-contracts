-- Fronteira publicada do Cadastro.
--
-- A lista explícita de colunas é intencional: observacao_interna e qualquer
-- futuro campo do modelo privado não podem vazar para consumidores.

CREATE OR REPLACE VIEW cadastro.v_pub_obra_situacao (
    id_obra,
    titulo,
    situacao_cadastral,
    atualizado_em,
    codigo_legado
) AS
SELECT
    o.id_obra,
    o.titulo,
    o.situacao_cadastral::text AS situacao_cadastral,
    o.atualizado_em,
    NULL::text AS codigo_legado
FROM cadastro.obra AS o;

ALTER VIEW cadastro.v_pub_obra_situacao OWNER TO role_cadastro_owner;
COMMENT ON VIEW cadastro.v_pub_obra_situacao IS
    'Contrato público de situação cadastral; único ponto de leitura externa';

-- Grants repetidos aqui tornam a ordem de bootstrap tolerante: se o arquivo
-- db/roles/V002 ainda não foi executado, os consumidores continuam aptos a
-- construir suas MVs; V002 permanece como a declaração canônica de roles.
GRANT USAGE ON SCHEMA cadastro TO role_execucao_app, role_calculo_app;
GRANT SELECT ON TABLE cadastro.v_pub_obra_situacao TO role_execucao_app, role_calculo_app;
REVOKE ALL PRIVILEGES ON TABLE cadastro.obra FROM role_execucao_app, role_calculo_app;
REVOKE ALL PRIVILEGES ON TABLE cadastro.obra_situacao_hist FROM role_execucao_app, role_calculo_app;
