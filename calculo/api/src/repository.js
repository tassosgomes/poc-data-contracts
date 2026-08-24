'use strict';

const SOURCE = 'calculo.mv_obra_situacao';

class CalculoRepository {
  constructor(pool) {
    this.pool = pool;
  }

  async listDistribuicoes() {
    // Cálculo joins its own distribution data to its own materialized view.
    // There is intentionally no reference to the Cadastro schema here.
    const result = await this.pool.query(`
      SELECT d.*, s.titulo AS obra_titulo, s.situacao_cadastral, s.atualizado_em,
        CASE
          WHEN s.situacao_cadastral = 'LIBERADO' THEN 'repassado'
          ELSE 'retido'
        END AS decisao
      FROM calculo.distribuicao AS d
      INNER JOIN calculo.mv_obra_situacao AS s ON s.id_obra = d.id_obra
      ORDER BY d.id_obra
    `);
    return result.rows;
  }

  async refreshSituacao() {
    await this.pool.query('REFRESH MATERIALIZED VIEW calculo.mv_obra_situacao');
  }
}

module.exports = { CalculoRepository, SOURCE };
