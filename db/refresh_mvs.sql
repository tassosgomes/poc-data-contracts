-- Atualiza as cópias locais dos consumidores.
-- Execute como superuser ou como os donos das respectivas MVs.

REFRESH MATERIALIZED VIEW execucao.mv_obra_situacao;
REFRESH MATERIALIZED VIEW calculo.mv_obra_situacao;
