-- Projeção local do contrato de Cadastro.
-- A origem abaixo deve permanecer na view de contrato; consultar uma tabela
-- privada do produtor aqui quebraria o isolamento que esta PoC demonstra.

CREATE MATERIALIZED VIEW IF NOT EXISTS execucao.mv_obra_situacao AS
SELECT
    id_obra,
    titulo,
    situacao_cadastral,
    atualizado_em
FROM cadastro.v_pub_obra_situacao
WITH DATA;

ALTER MATERIALIZED VIEW execucao.mv_obra_situacao OWNER TO role_execucao_app;
REVOKE ALL PRIVILEGES ON TABLE execucao.mv_obra_situacao FROM PUBLIC;
GRANT SELECT ON TABLE execucao.mv_obra_situacao TO role_execucao_app;

CREATE UNIQUE INDEX IF NOT EXISTS ux_execucao_mv_obra_situacao_id
    ON execucao.mv_obra_situacao (id_obra);
