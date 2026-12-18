-- FASE 2 - DIAGNOSTICO SOMENTE DE LEITURA
-- Execute somente em homologacao ANTES de levar o SQL a producao.
-- Execute cada SELECT separadamente para ver o resultado no SQL Editor.

-- 1. Verificar cargos e situacao por escola, sem dados de alunos.
SELECT s.name AS escola,m.role,m.active,count(*) AS usuarios
FROM public.memberships m JOIN public.schools s ON s.id=m.school_id
GROUP BY s.name,m.role,m.active ORDER BY s.name,m.role;

-- 2. RLS deve estar ligada nas SETE tabelas.
SELECT c.relname AS tabela_sem_rls FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public' AND c.relkind='r'
AND c.relname IN ('schools','memberships','students','payments','expenses','grades','teacher_classrooms')
AND NOT c.relrowsecurity;
-- Esperado: nenhuma linha.

-- 3. Policies. NAO pode existir students_access/payments_access/... FOR ALL.
SELECT tablename,policyname,cmd,roles,qual,with_check
FROM pg_catalog.pg_policies
WHERE schemaname='public' AND tablename IN ('students','payments','expenses','grades','memberships','teacher_classrooms')
ORDER BY tablename,policyname;

-- 4. UPDATE/DELETE direto devem estar NEGADOS a authenticated.
SELECT t.table_name,
  has_table_privilege('authenticated','public.'||t.table_name,'SELECT') AS pode_ler,
  has_table_privilege('authenticated','public.'||t.table_name,'INSERT') AS pode_inserir,
  has_table_privilege('authenticated','public.'||t.table_name,'UPDATE') AS pode_editar,
  has_table_privilege('authenticated','public.'||t.table_name,'DELETE') AS pode_excluir
FROM information_schema.tables t
WHERE t.table_schema='public' AND t.table_name IN ('students','payments','expenses','grades','memberships','teacher_classrooms')
ORDER BY t.table_name;
-- Esperado: UPDATE/DELETE FALSE em todas; memberships e teacher_classrooms apenas SELECT.

-- 5. Acesso aos RPCs verificado no catálogo (funções definer exigem atenção).
SELECT p.proname AS funcao,has_function_privilege('anon',p.oid,'EXECUTE') AS anon_executa,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS autenticado_executa
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname LIKE 'esi_%'
ORDER BY p.proname;
-- Esperado: apenas esi_invite_preview pode ter anon_executa TRUE.

-- 6. Verifique se a migracao foi registrada (se Fase 1 auditoria estiver instalada).
SELECT version,applied_at FROM app_private.schema_change_log ORDER BY applied_at DESC;
