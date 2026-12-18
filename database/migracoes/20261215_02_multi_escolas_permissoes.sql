-- SISTEMA ESI — FASE 2 (PILOTO): MULTI-ESCOLAS, RBAC E CONVITES
-- APLICAR PRIMEIRO EM HOMOLOGACAO; NAO REEXECUTAR database/schema.sql EM PRODUCAO.
-- Execucao como administrador do banco pelo SQL Editor. Requer schema Fase 1.
-- ATENCAO: altera policies e privilegios; valide testes ANTES de qualquer producao.
BEGIN;

-- Migra papeis antigos sem modificar os alunos ou dados financeiros.
ALTER TABLE public.memberships DROP CONSTRAINT IF EXISTS memberships_role_check;
UPDATE public.memberships SET role='director' WHERE role='admin';
UPDATE public.memberships SET role='secretary' WHERE role='staff';
ALTER TABLE public.memberships ADD CONSTRAINT memberships_role_check
  CHECK (role IN ('director','secretary','teacher','finance'));
ALTER TABLE public.memberships ADD COLUMN IF NOT EXISTS active boolean NOT NULL DEFAULT true;
CREATE INDEX IF NOT EXISTS idx_esi_memberships_active ON public.memberships(school_id, active);

-- Turmas sob responsabilidade dos professores: nao usa dados pessoais.
CREATE TABLE IF NOT EXISTS public.teacher_classrooms (
  school_id uuid NOT NULL,
  user_id uuid NOT NULL,
  classroom text NOT NULL CHECK (length(btrim(classroom)) BETWEEN 1 AND 80),
  PRIMARY KEY (school_id, user_id, classroom),
  FOREIGN KEY (school_id, user_id) REFERENCES public.memberships(school_id, user_id) ON DELETE CASCADE
);
ALTER TABLE public.teacher_classrooms ENABLE ROW LEVEL SECURITY;

-- Cadastro livre NAO deve ser habilitado em producao antes do gateway de cobranca.
CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated;
CREATE TABLE IF NOT EXISTS app_private.feature_flags (
  flag text PRIMARY KEY,
  enabled boolean NOT NULL DEFAULT false
);
REVOKE ALL ON app_private.feature_flags FROM PUBLIC, anon, authenticated;
ALTER TABLE app_private.feature_flags ENABLE ROW LEVEL SECURITY;
INSERT INTO app_private.feature_flags(flag, enabled) VALUES ('school_self_signup', false)
ON CONFLICT (flag) DO NOTHING;

CREATE TABLE IF NOT EXISTS app_private.school_invitations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
  email text NOT NULL,
  role text NOT NULL CHECK (role IN ('director','secretary','teacher','finance')),
  token_hash text NOT NULL UNIQUE,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  redeemed_at timestamptz,
  redeemed_by uuid REFERENCES auth.users(id),
  revoked_at timestamptz,
  CHECK (expires_at > created_at)
);
CREATE INDEX IF NOT EXISTS idx_esi_invites_school ON app_private.school_invitations(school_id, created_at DESC);
ALTER TABLE app_private.school_invitations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON app_private.school_invitations FROM PUBLIC, anon, authenticated;

-- Funcao utilizada pelas policies, sempre verifica membership ATIVA.
CREATE OR REPLACE FUNCTION public.is_school_member(p_school uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.memberships m
    WHERE m.school_id = p_school AND m.user_id = (SELECT auth.uid()) AND m.active
  );
$$;
REVOKE ALL ON FUNCTION public.is_school_member(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_school_member(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.has_school_role(p_school uuid, p_roles text[])
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.memberships m
    WHERE m.school_id = p_school
      AND m.user_id = (SELECT auth.uid())
      AND m.active AND m.role = ANY(p_roles)
  );
$$;
REVOKE ALL ON FUNCTION public.has_school_role(uuid,text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.has_school_role(uuid,text[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.is_teacher_of_student(p_school uuid, p_student uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.students s
    JOIN public.teacher_classrooms tc ON tc.school_id=s.school_id
      AND lower(btrim(tc.classroom))=lower(btrim(s.classroom))
    JOIN public.memberships m ON m.school_id=tc.school_id AND m.user_id=tc.user_id
    WHERE s.id=p_student AND s.school_id=p_school
      AND tc.user_id=(SELECT auth.uid())
      AND m.active AND m.role='teacher'
  );
$$;
REVOKE ALL ON FUNCTION public.is_teacher_of_student(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_teacher_of_student(uuid,uuid) TO authenticated;

-- A verificacao de escola do aluno deve funcionar tambem para o financeiro e
-- professores que NAO recebem SELECT direto sobre estudantes com contatos.
-- SECURITY DEFINER aqui executa SOMENTE a comparacao de school_id, sem expor dados.
CREATE OR REPLACE FUNCTION public.check_student_school()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.students s
      WHERE s.id=NEW.student_id AND s.school_id=NEW.school_id) THEN
    RAISE EXCEPTION 'Aluno nao pertence a escola';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.check_student_school() FROM PUBLIC, anon, authenticated;

-- Elimina as policies amplas da Fase 1 e estabelece policies por operacao/cargo.
DROP POLICY IF EXISTS students_access ON public.students;
DROP POLICY IF EXISTS payments_access ON public.payments;
DROP POLICY IF EXISTS expenses_access ON public.expenses;
DROP POLICY IF EXISTS grades_access ON public.grades;
DROP POLICY IF EXISTS memberships_read ON public.memberships;
DROP POLICY IF EXISTS schools_read ON public.schools;
DROP POLICY IF EXISTS teacher_classrooms_read ON public.teacher_classrooms;

CREATE POLICY schools_read ON public.schools FOR SELECT TO authenticated
  USING (public.is_school_member(id));
CREATE POLICY memberships_read ON public.memberships FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()) AND active);
CREATE POLICY teacher_classrooms_read ON public.teacher_classrooms FOR SELECT TO authenticated
  USING ((user_id = (SELECT auth.uid()) AND public.has_school_role(school_id, ARRAY['teacher']))
      OR public.has_school_role(school_id, ARRAY['director']));
CREATE POLICY students_read ON public.students FOR SELECT TO authenticated
  USING (public.has_school_role(school_id, ARRAY['director','secretary']));
CREATE POLICY students_insert ON public.students FOR INSERT TO authenticated
  WITH CHECK (public.has_school_role(school_id, ARRAY['director','secretary']));
CREATE POLICY grades_read ON public.grades FOR SELECT TO authenticated
  USING (public.has_school_role(school_id, ARRAY['director','secretary'])
    OR public.is_teacher_of_student(school_id, student_id));
CREATE POLICY grades_insert ON public.grades FOR INSERT TO authenticated
  WITH CHECK (public.has_school_role(school_id, ARRAY['director'])
    OR public.is_teacher_of_student(school_id, student_id));
CREATE POLICY payments_read ON public.payments FOR SELECT TO authenticated
  USING (public.has_school_role(school_id, ARRAY['director','finance']));
CREATE POLICY payments_insert ON public.payments FOR INSERT TO authenticated
  WITH CHECK (public.has_school_role(school_id, ARRAY['director','finance']));
CREATE POLICY expenses_read ON public.expenses FOR SELECT TO authenticated
  USING (public.has_school_role(school_id, ARRAY['director','finance']));
CREATE POLICY expenses_insert ON public.expenses FOR INSERT TO authenticated
  WITH CHECK (public.has_school_role(school_id, ARRAY['director','finance']));

-- Minimiza privilegios de tabela: SEM UPDATE/DELETE na API nessa entrega.
REVOKE ALL ON public.schools, public.memberships, public.students,
  public.payments, public.expenses, public.grades, public.teacher_classrooms
  FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT ON public.schools, public.memberships, public.teacher_classrooms TO authenticated;
GRANT SELECT, INSERT ON public.students, public.payments, public.expenses, public.grades TO authenticated;

-- Lista de alunos limitada a id/nome/turma, inclusive para professor e financeiro.
-- A tabela students (com contatos) NAO e exposta ao professor/financeiro.
CREATE OR REPLACE FUNCTION public.esi_student_directory(p_school uuid)
RETURNS TABLE(id uuid, name text, classroom text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.is_school_member(p_school) THEN
    RAISE EXCEPTION 'Acesso negado a esta escola' USING ERRCODE='42501';
  END IF;
  RETURN QUERY
  SELECT s.id,s.name,s.classroom FROM public.students s
  WHERE s.school_id=p_school AND (
    public.has_school_role(p_school,ARRAY['director','secretary','finance'])
    OR public.is_teacher_of_student(p_school,s.id)
  ) ORDER BY s.name;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_student_directory(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_student_directory(uuid) TO authenticated;

-- Administracao de equipe (sem conceder SELECT direto em auth.users).
CREATE OR REPLACE FUNCTION public.esi_team_list(p_school uuid)
RETURNS TABLE(user_id uuid, email text, role text, active boolean, classrooms text[])
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) THEN
    RAISE EXCEPTION 'Somente a direcao pode consultar a equipe' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT m.user_id,u.email::text,m.role,m.active,
    ARRAY(SELECT tc.classroom FROM public.teacher_classrooms tc
      WHERE tc.school_id=m.school_id AND tc.user_id=m.user_id ORDER BY tc.classroom)
  FROM public.memberships m JOIN auth.users u ON u.id=m.user_id
  WHERE m.school_id=p_school ORDER BY u.email;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_team_list(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_team_list(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.esi_team_set_role(p_school uuid,p_user uuid,p_role text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_previous text;
BEGIN
  IF NOT public.has_school_role(p_school, ARRAY['director']) OR p_user=(SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Operacao nao permitida' USING ERRCODE='42501';
  END IF;
  IF p_role NOT IN ('director','secretary','teacher','finance') THEN
    RAISE EXCEPTION 'Cargo invalido';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_school::text));
  SELECT role INTO v_previous FROM public.memberships
   WHERE school_id=p_school AND user_id=p_user AND active FOR UPDATE;
  IF v_previous IS NULL THEN RAISE EXCEPTION 'Membro nao encontrado'; END IF;
  IF v_previous='director' AND p_role<>'director' AND
    (SELECT count(*) FROM public.memberships WHERE school_id=p_school AND role='director' AND active)<=1
  THEN RAISE EXCEPTION 'Nao e permitido remover o ultimo diretor'; END IF;
  UPDATE public.memberships SET role=p_role WHERE school_id=p_school AND user_id=p_user;
  IF p_role<>'teacher' THEN
    DELETE FROM public.teacher_classrooms WHERE school_id=p_school AND user_id=p_user;
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_team_set_role(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_team_set_role(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.esi_team_set_active(p_school uuid,p_user uuid,p_active boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_previous text;
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) OR p_user=(SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Operacao nao permitida' USING ERRCODE='42501';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_school::text));
  SELECT role INTO v_previous FROM public.memberships
   WHERE school_id=p_school AND user_id=p_user FOR UPDATE;
  IF v_previous IS NULL THEN RAISE EXCEPTION 'Membro nao encontrado'; END IF;
  IF v_previous='director' AND NOT p_active AND
    (SELECT count(*) FROM public.memberships WHERE school_id=p_school AND role='director' AND active)<=1
  THEN RAISE EXCEPTION 'Nao e permitido suspender o ultimo diretor'; END IF;
  UPDATE public.memberships SET active=p_active WHERE school_id=p_school AND user_id=p_user;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_team_set_active(uuid,uuid,boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_team_set_active(uuid,uuid,boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.esi_team_set_classrooms(p_school uuid,p_user uuid,p_classes text[])
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_role text;
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) THEN
    RAISE EXCEPTION 'Operacao nao permitida' USING ERRCODE='42501';
  END IF;
  SELECT role INTO v_role FROM public.memberships
   WHERE school_id=p_school AND user_id=p_user AND active FOR UPDATE;
  IF v_role IS DISTINCT FROM 'teacher' THEN RAISE EXCEPTION 'O membro precisa ser professor ativo'; END IF;
  IF cardinality(p_classes)>30 OR EXISTS (
    SELECT 1 FROM unnest(p_classes) AS t(c) WHERE length(btrim(c)) NOT BETWEEN 1 AND 80
  ) THEN RAISE EXCEPTION 'Turmas invalidas'; END IF;
  DELETE FROM public.teacher_classrooms WHERE school_id=p_school AND user_id=p_user;
  INSERT INTO public.teacher_classrooms(school_id,user_id,classroom)
    SELECT p_school,p_user,btrim(c) FROM unnest(coalesce(p_classes,ARRAY[]::text[])) AS t(c)
    GROUP BY btrim(c);
END;
$$;
REVOKE ALL ON FUNCTION public.esi_team_set_classrooms(uuid,uuid,text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_team_set_classrooms(uuid,uuid,text[]) TO authenticated;

-- Convites: token aleatorio revelado somente na criacao, armazenado como hash SHA-256.
CREATE OR REPLACE FUNCTION public.esi_invite_create(p_school uuid,p_email text,p_role text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_token text; v_email text:=lower(btrim(p_email));
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) THEN
    RAISE EXCEPTION 'Somente a direcao pode convidar' USING ERRCODE='42501';
  END IF;
  IF p_role NOT IN ('director','secretary','teacher','finance') OR
    v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' OR length(v_email)>254
  THEN RAISE EXCEPTION 'Email ou cargo invalido'; END IF;
  IF (SELECT count(*) FROM app_private.school_invitations
      WHERE school_id=p_school AND created_by=(SELECT auth.uid())
      AND created_at>now()-interval '24 hours')>=20
  THEN RAISE EXCEPTION 'Limite de convites por dia atingido'; END IF;
  v_token:=replace(pg_catalog.gen_random_uuid()::text,'-','') || replace(pg_catalog.gen_random_uuid()::text,'-','');
  INSERT INTO app_private.school_invitations(school_id,email,role,token_hash,created_by,expires_at)
  VALUES (p_school,v_email,p_role,pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_token,'UTF8')),'hex'),
    (SELECT auth.uid()),now()+interval '7 days');
  RETURN v_token;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_invite_create(uuid,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_invite_create(uuid,text,text) TO authenticated;

-- Informacoes publicas minimas sobre convite valido; token opaco e aleatorio.
CREATE OR REPLACE FUNCTION public.esi_invite_preview(p_token text)
RETURNS TABLE(school_name text, role text, masked_email text, expires_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF length(coalesce(p_token,''))<>64 THEN RETURN; END IF;
  RETURN QUERY SELECT s.name,i.role,
    left(i.email,1)||'***@'||split_part(i.email,'@',2),i.expires_at
  FROM app_private.school_invitations i JOIN public.schools s ON s.id=i.school_id
  WHERE i.token_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_token,'UTF8')),'hex')
    AND i.expires_at>now() AND i.revoked_at IS NULL AND i.redeemed_at IS NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_invite_preview(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_invite_preview(text) TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.esi_invite_accept(p_token text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_inv app_private.school_invitations%ROWTYPE; v_uid uuid:=(SELECT auth.uid()); v_email text; v_confirmed timestamptz;
BEGIN
  IF v_uid IS NULL OR length(coalesce(p_token,''))<>64 THEN
    RAISE EXCEPTION 'Convite invalido ou usuario nao autenticado' USING ERRCODE='42501';
  END IF;
  SELECT u.email, u.email_confirmed_at INTO v_email,v_confirmed FROM auth.users u WHERE u.id=v_uid;
  IF v_email IS NULL OR v_confirmed IS NULL THEN
    RAISE EXCEPTION 'Confirme seu e-mail antes de aceitar o convite' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_inv FROM app_private.school_invitations i
    WHERE i.token_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_token,'UTF8')),'hex')
    FOR UPDATE;
  IF NOT FOUND OR v_inv.revoked_at IS NOT NULL OR v_inv.redeemed_at IS NOT NULL OR v_inv.expires_at<=now() THEN
    RAISE EXCEPTION 'Convite expirado, utilizado ou revogado' USING ERRCODE='42501';
  END IF;
  IF lower(v_email)<>v_inv.email THEN
    RAISE EXCEPTION 'Entre com o e-mail para o qual o convite foi enviado' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.memberships(school_id,user_id,role,active)
    VALUES(v_inv.school_id,v_uid,v_inv.role,true)
    ON CONFLICT (school_id,user_id) DO NOTHING;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Usuario ja possui vinculo; consulte a direcao' USING ERRCODE='42501';
  END IF;
  -- Um convite NAO pode reativar usuarios suspensos nem trocar cargos existentes.
  UPDATE app_private.school_invitations SET redeemed_at=now(),redeemed_by=v_uid WHERE id=v_inv.id;
  RETURN v_inv.school_id;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_invite_accept(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_invite_accept(text) TO authenticated;

-- Convites pendentes podem ser listados/revogados apenas pela direcao.
CREATE OR REPLACE FUNCTION public.esi_invite_list(p_school uuid)
RETURNS TABLE(id uuid,email text,role text,created_at timestamptz,expires_at timestamptz,status text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) THEN
    RAISE EXCEPTION 'Operacao nao permitida' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT i.id,i.email,i.role,i.created_at,i.expires_at,
    CASE WHEN i.revoked_at IS NOT NULL THEN 'revogado'
      WHEN i.redeemed_at IS NOT NULL THEN 'utilizado'
      WHEN i.expires_at <= now() THEN 'expirado' ELSE 'pendente' END
  FROM app_private.school_invitations i WHERE i.school_id=p_school
  ORDER BY i.created_at DESC LIMIT 100;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_invite_list(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_invite_list(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.esi_invite_revoke(p_school uuid,p_invitation uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.has_school_role(p_school,ARRAY['director']) THEN
    RAISE EXCEPTION 'Operacao nao permitida' USING ERRCODE='42501';
  END IF;
  UPDATE app_private.school_invitations SET revoked_at=now()
  WHERE id=p_invitation AND school_id=p_school AND redeemed_at IS NULL AND revoked_at IS NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_invite_revoke(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_invite_revoke(uuid,uuid) TO authenticated;

-- Cadastro automatico so e permitido quando operador ativar o piloto.
CREATE OR REPLACE FUNCTION public.esi_school_create(p_name text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id uuid; v_uid uuid:=(SELECT auth.uid());
BEGIN
  IF v_uid IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=v_uid AND email_confirmed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'Confirme o e-mail antes do cadastro' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM app_private.feature_flags WHERE flag='school_self_signup' AND enabled) THEN
    RAISE EXCEPTION 'Cadastro de escolas indisponivel neste ambiente' USING ERRCODE='42501';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(v_uid::text));
  IF EXISTS (SELECT 1 FROM public.memberships WHERE user_id=v_uid) THEN
    RAISE EXCEPTION 'Usuario ja possui vinculo com uma escola' USING ERRCODE='42501';
  END IF;
  IF length(btrim(coalesce(p_name,''))) NOT BETWEEN 3 AND 120 THEN
    RAISE EXCEPTION 'Nome da escola deve ter de 3 a 120 caracteres';
  END IF;
  INSERT INTO public.schools(name) VALUES(btrim(p_name)) RETURNING id INTO v_id;
  INSERT INTO public.memberships(school_id,user_id,role,active)
  VALUES(v_id,v_uid,'director',true);
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.esi_school_create(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.esi_school_create(text) TO authenticated;

-- Permissao especifica para novas funcoes; sem grant ao anon exceto preview de convite.
CREATE TABLE IF NOT EXISTS app_private.schema_change_log (
  version text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO app_private.schema_change_log(version)
VALUES ('20261215_02_multi_escolas_permissoes') ON CONFLICT (version) DO NOTHING;
COMMIT;
