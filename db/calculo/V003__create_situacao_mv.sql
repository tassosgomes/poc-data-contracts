-- Projeção local do contrato de Cadastro.
-- Nunca trocar a origem por uma tabela privada do produtor: a única
-- fronteira permitida é a view publicada.

CREATE MATERIALIZED VIEW IF NOT EXISTS calculo.mv_obra_situacao AS
SELECT
    id_obra,
    titulo,
    situacao_cadastral,
    atualizado_em
FROM cadastro.v_pub_obra_situacao
WITH DATA;

ALTER MATERIALIZED VIEW calculo.mv_obra_situacao OWNER TO role_calculo_app;
REVOKE ALL PRIVILEGES ON TABLE calculo.mv_obra_situacao FROM PUBLIC;
GRANT SELECT ON TABLE calculo.mv_obra_situacao TO role_calculo_app;

CREATE UNIQUE INDEX IF NOT EXISTS ux_calculo_mv_obra_situacao_id
    ON calculo.mv_obra_situacao (id_obra);
