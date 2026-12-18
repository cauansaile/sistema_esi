-- TESTES REAIS DE RLS (SOMENTE HOMOLOGACAO).
-- Substituir UUIDs pelos dados REAIS dos usuarios de teste e da escola B.
-- INSIRA um aluno ficticio em CADA escola via Preview ANTES deste teste.
-- Execute blocos separadamente; ROLLBACK restaura papel ao final.
-- Se o SQL Editor informar erro de role, utilize contas e Preview em navegadores diferentes;
-- nunca execute estes blocos em producao.

-- [A] Simule o usuario da ESCOLA A tentando acessar alunos da ESCOLA B.
BEGIN;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub','UUID_USUARIO_A',true);
SELECT count(*) AS alunos_escola_b_visiveis_por_a
FROM public.students WHERE school_id='UUID_ESCOLA_B'::uuid;
ROLLBACK;
-- Esperado: 0, ENQUANTO um admin de banco ve ao menos 1 na Escola B.

-- [B] Prove que A tem acesso aos proprios alunos.
BEGIN;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub','UUID_USUARIO_A',true);
SELECT count(*) AS alunos_escola_a_visiveis_por_a
FROM public.students WHERE school_id='UUID_ESCOLA_A'::uuid;
ROLLBACK;
-- Esperado: >= 1, se cadastrou aluno ficticio na escola A.

-- [C] Professor: acesso direto a tabela de alunos DEVE retornar zero;
-- a consulta de nomes deve passar pela RPC minimizada esi_student_directory.
BEGIN;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub','UUID_USUARIO_PROFESSOR',true);
SELECT count(*) AS alunos_diretos FROM public.students;
SELECT * FROM public.esi_student_directory('UUID_ESCOLA_DO_PROFESSOR'::uuid);
ROLLBACK;
-- Esperado: alunos_diretos=0; RPC mostra SOMENTE nome, id, turma atribuida.

-- [D] Financeiro: notas NAO devem ser visiveis.
BEGIN;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub','UUID_USUARIO_FINANCEIRO',true);
SELECT count(*) AS notas_visiveis FROM public.grades;
ROLLBACK;
-- Esperado: 0, mesmo se existirem notas cadastradas.
