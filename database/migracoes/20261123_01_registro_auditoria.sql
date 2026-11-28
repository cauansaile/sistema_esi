-- ESI FASE 1 - MIGRACAO ADITIVA E VERSIONADA
-- Testar em HOMOLOGACAO antes de qualquer uso em producao.
-- Nao reexecuta schema.sql, nao apaga dados e nao altera as politicas RLS atuais.
-- Executar no SQL Editor como administrador de banco (postgres).
BEGIN;

CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated;

-- Log minimizado: guarda IDs, acao e data, sem armazenar nomes, notas nem contatos.
CREATE TABLE IF NOT EXISTS app_private.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  actor_id uuid NULL,
  school_id uuid NOT NULL,
  entity_name text NOT NULL,
  entity_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('INSERT', 'UPDATE', 'DELETE'))
);
ALTER TABLE app_private.audit_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE app_private.audit_events FROM PUBLIC, anon, authenticated;
CREATE INDEX IF NOT EXISTS idx_esi_audit_school_date
  ON app_private.audit_events(school_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_esi_memberships_user
  ON public.memberships(user_id);

CREATE OR REPLACE FUNCTION app_private.record_audit_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_school uuid;
  v_record uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_school := OLD.school_id;
    v_record := OLD.id;
  ELSE
    v_school := NEW.school_id;
    v_record := NEW.id;
  END IF;
  INSERT INTO app_private.audit_events(actor_id, school_id, entity_name, entity_id, action)
  VALUES (auth.uid(), v_school, TG_TABLE_NAME, v_record, TG_OP);
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.record_audit_event() FROM PUBLIC, anon, authenticated;

-- DO NOT ALTER ou desativar RLS das tabelas escolares.
DROP TRIGGER IF EXISTS esi_audit_students ON public.students;
CREATE TRIGGER esi_audit_students
  AFTER INSERT OR UPDATE OR DELETE ON public.students
  FOR EACH ROW EXECUTE FUNCTION app_private.record_audit_event();

DROP TRIGGER IF EXISTS esi_audit_payments ON public.payments;
CREATE TRIGGER esi_audit_payments
  AFTER INSERT OR UPDATE OR DELETE ON public.payments
  FOR EACH ROW EXECUTE FUNCTION app_private.record_audit_event();

DROP TRIGGER IF EXISTS esi_audit_expenses ON public.expenses;
CREATE TRIGGER esi_audit_expenses
  AFTER INSERT OR UPDATE OR DELETE ON public.expenses
  FOR EACH ROW EXECUTE FUNCTION app_private.record_audit_event();

DROP TRIGGER IF EXISTS esi_audit_grades ON public.grades;
CREATE TRIGGER esi_audit_grades
  AFTER INSERT OR UPDATE OR DELETE ON public.grades
  FOR EACH ROW EXECUTE FUNCTION app_private.record_audit_event();

-- Registro de execucao manual para controle na fase de transicao.
CREATE TABLE IF NOT EXISTS app_private.schema_change_log (
  version text PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE app_private.schema_change_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE app_private.schema_change_log FROM PUBLIC, anon, authenticated;
INSERT INTO app_private.schema_change_log(version)
VALUES ('20261123_01_registro_auditoria')
ON CONFLICT (version) DO NOTHING;

COMMIT;
