-- FASE 1: DIAGNOSTICO SOMENTE LEITURA.
-- Execute no SQL Editor (homologacao e producao) e salve os RESULTADOS sem PII.
-- NAO altera dados.

-- 1. Tabelas escolares sem RLS (resultado esperado: zero linhas)
SELECT n.nspname AS schema_nome, c.relname AS tabela
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r','p')
  AND c.relname IN ('schools','memberships','students','payments','expenses','grades')
  AND NOT c.relrowsecurity;

-- 2. Politicas RLS existentes (inspecao das regras)
SELECT tablename, policyname, cmd, roles, qual, with_check
FROM pg_catalog.pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('schools','memberships','students','payments','expenses','grades')
ORDER BY tablename, policyname;

-- 3. Privilegios efetivos (nao substituem RLS)
SELECT t.table_name,
  has_table_privilege('authenticated', 'public.'||t.table_name, 'SELECT') AS pode_ler,
  has_table_privilege('authenticated', 'public.'||t.table_name, 'INSERT') AS pode_inserir,
  has_table_privilege('authenticated', 'public.'||t.table_name, 'UPDATE') AS pode_editar,
  has_table_privilege('authenticated', 'public.'||t.table_name, 'DELETE') AS pode_excluir
FROM information_schema.tables t
WHERE t.table_schema = 'public'
  AND t.table_name IN ('schools','memberships','students','payments','expenses','grades')
ORDER BY t.table_name;

-- 4. Inconsistencias entre filho e aluno (resultado esperado: 0 e 0)
SELECT
  (SELECT count(*) FROM public.payments p
   JOIN public.students s ON s.id = p.student_id
   WHERE p.school_id <> s.school_id) AS pagamentos_outra_escola,
  (SELECT count(*) FROM public.grades g
   JOIN public.students s ON s.id = g.student_id
   WHERE g.school_id <> s.school_id) AS notas_outra_escola;

-- 5. Metricas agregadas por escola, SEM retornar dados pessoais
SELECT sc.id AS school_id,
  (SELECT count(*) FROM public.memberships m WHERE m.school_id = sc.id) AS usuarios,
  (SELECT count(*) FROM public.students s WHERE s.school_id = sc.id) AS alunos
FROM public.schools sc
ORDER BY sc.created_at;

-- 6. Tamanho total do banco (monitoramento)
SELECT pg_size_pretty(pg_database_size(current_database())) AS tamanho_do_banco;
