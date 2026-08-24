'use strict';

const SOURCE = 'execucao.mv_obra_situacao';

class ExecucaoRepository {
  constructor(pool) {
    this.pool = pool;
  }

  async listRois() {
    // The only cadastral relation in this query is the consumer-owned MV.
    // `r.*` keeps the API compatible with the deliberately small local rol
    // table while adding the contract columns from the local projection.
    const result = await this.pool.query(`
      SELECT r.*, s.titulo AS obra_titulo, s.situacao_cadastral, s.atualizado_em
      FROM execucao.rol AS r
      INNER JOIN execucao.mv_obra_situacao AS s ON s.id_obra = r.id_obra
      ORDER BY r.id_obra
    `);
    return result.rows;
  }

  async refreshSituacao() {
    await this.pool.query('REFRESH MATERIALIZED VIEW execucao.mv_obra_situacao');
  }
}

module.exports = { ExecucaoRepository, SOURCE };
