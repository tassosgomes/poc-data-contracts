'use strict';

const SOURCE = 'cadastro.obra';

class CadastroRepository {
  constructor(pool) {
    this.pool = pool;
  }

  async listObras() {
    const result = await this.pool.query(`
      SELECT id_obra, titulo, situacao_cadastral, atualizado_em
      FROM cadastro.obra
      ORDER BY id_obra
    `);
    return result.rows;
  }

  async findObraSituacao(idObra) {
    const result = await this.pool.query(`
      SELECT id_obra, titulo, situacao_cadastral, atualizado_em
      FROM cadastro.obra
      WHERE id_obra = $1
    `, [idObra]);
    return result.rows;
  }
}

module.exports = { CadastroRepository, SOURCE };
