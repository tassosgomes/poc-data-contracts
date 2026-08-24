-- Seed determinístico: sete obras cobrindo os cinco estados publicados.

INSERT INTO cadastro.obra (
    id_obra, titulo, situacao_cadastral, atualizado_em, observacao_interna
)
VALUES
    (1001, 'Aquarela do Brasil',       'LIBERADO',                '2026-01-10T09:00:00Z', 'Conferência automática OK'),
    (1002, 'Asa Branca',               'PENDENTE_IDENTIFICACAO',  '2026-01-11T09:15:00Z', 'Aguardando documento do titular'),
    (1003, 'Carinhoso',                'EM_DUPLICIDADE',          '2026-01-12T10:30:00Z', 'Possível obra homônima'),
    (1004, 'Garota de Ipanema',        'BLOQUEADO',               '2026-01-13T11:45:00Z', 'Bloqueio temporário para análise'),
    (1005, 'O Trenzinho do Caipira',   'CANCELADO',               '2026-01-14T12:00:00Z', 'Cancelamento confirmado'),
    (1006, 'Samba de Uma Nota Só',     'LIBERADO',                '2026-01-15T13:20:00Z', 'Conferência automática OK'),
    (1007, 'Trem das Onze',            'PENDENTE_IDENTIFICACAO',  '2026-01-16T14:35:00Z', 'Aguardando documento do titular')
ON CONFLICT (id_obra) DO UPDATE
SET titulo = EXCLUDED.titulo,
    situacao_cadastral = EXCLUDED.situacao_cadastral,
    atualizado_em = EXCLUDED.atualizado_em,
    observacao_interna = EXCLUDED.observacao_interna;

INSERT INTO cadastro.obra_situacao_hist (
    id_obra, situacao_cadastral, atualizado_em, motivo
)
SELECT o.id_obra, o.situacao_cadastral, o.atualizado_em, 'Seed inicial da PoC'
FROM cadastro.obra AS o
WHERE NOT EXISTS (
    SELECT 1
    FROM cadastro.obra_situacao_hist AS h
    WHERE h.id_obra = o.id_obra
      AND h.atualizado_em = o.atualizado_em
);
