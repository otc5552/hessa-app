-- The owner console's التحويلات and البلاغات tabs answered "مالكش صلاحية للعملية
-- دي" for an admin account, while the tab beside them worked.
--
-- That message is the app's reading of Postgres 42501, insufficient_privilege,
-- which is a table GRANT missing, not a row policy refusing. The row policies on
-- both tables are right and already use app.is_admin(); the authenticated role
-- simply has no SELECT on them, so the query is rejected before any policy is
-- consulted. RLS would have returned zero rows quietly instead.
--
-- Granting SELECT is safe: the policies still decide which rows an admin, a
-- student or a teacher may see, and they already restrict student_transfers to
-- the student or an admin, and lesson_reports to the reporter, the subject or an
-- admin.

grant select on public.student_transfers to authenticated;
grant select on public.lesson_reports to authenticated;

notify pgrst, 'reload schema';
