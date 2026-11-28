-- ROLLBACK OPERACIONAL: interrompe novos logs caso o trigger apresente problemas.
-- NAO apaga eventos registrados nem altera as politicas RLS.
-- Executar SOMENTE mediante avaliacao, e registrar a causa e a data.
BEGIN;
DROP TRIGGER IF EXISTS esi_audit_students ON public.students;
DROP TRIGGER IF EXISTS esi_audit_payments ON public.payments;
DROP TRIGGER IF EXISTS esi_audit_expenses ON public.expenses;
DROP TRIGGER IF EXISTS esi_audit_grades ON public.grades;
COMMIT;
