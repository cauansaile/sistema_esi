-- Apenas para o banco NOVO de homologacao apos executar database/schema.sql.
-- Reproduz as permissoes basicas configuradas no projeto de origem.
-- As politicas RLS de database/schema.sql continuam obrigatorias.
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT ON TABLE public.schools, public.memberships TO authenticated;
GRANT SELECT, INSERT ON TABLE
  public.students, public.payments, public.expenses, public.grades
TO authenticated;
