-- TESTE DE HOMOLOGACAO; NAO EXECUTE EM PRODUCAO.
-- Exige DOIS usuarios Auth e DUAS escolas com vinculos separados.
-- SUBSTITUA os UUIDs nas tres linhas destacadas.
-- O SQL Editor normalmente usa privilegios admin; SET LOCAL ROLE simula
-- um usuario authenticated e permite testar a politica RLS de leitura.
-- Toda a sessao fica em transacao e ROLLBACK ao final.

BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'UUID_DO_USUARIO_DA_ESCOLA_A', true);

-- Substitua UUID_DA_ESCOLA_B em todos os blocos seguintes.
-- TODOS OS RESULTADOS DEVEM SER ZERO.
SELECT 'students' AS tabela, count(*) AS linhas_de_outra_escola
FROM public.students WHERE school_id = 'UUID_DA_ESCOLA_B'
UNION ALL
SELECT 'payments', count(*) FROM public.payments WHERE school_id = 'UUID_DA_ESCOLA_B'
UNION ALL
SELECT 'expenses', count(*) FROM public.expenses WHERE school_id = 'UUID_DA_ESCOLA_B'
UNION ALL
SELECT 'grades', count(*) FROM public.grades WHERE school_id = 'UUID_DA_ESCOLA_B';

ROLLBACK;

-- ATENCAO: este roteiro so testa SELECT. INSERT/UPDATE/DELETE e autorizacao
-- por funcao exigem testes adicionais na Fase 2. Nao equivale a certificacao.
