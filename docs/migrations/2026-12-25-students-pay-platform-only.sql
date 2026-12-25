-- Students pay the platform and nobody else, and a teacher must leave a real
-- wallet number because that is how the platform sends him his money.
--
-- Three things, all applied to the live project on 2026-12-25:
--   1. the cancellation copy still told the student that a payment to the
--      teacher was "between you and him";
--   2. group_payment_targets let a booked student read the teacher's frozen
--      wallet number - the source of the card that pointed at the teacher;
--   3. teacher_wallet_methods accepted any string of 6 to 40 characters.

-- 1. The cancellation message points at the platform wallet only.
update platform_settings
   set value = to_jsonb('إلغاء الحجز متاح لك في أي وقت، ويُحرَّر المقعد لغيره. الفلوس بتتحوّل على حساب المنصة بس، ومفيش تحويل لأي حد تاني.'::text)
 where key = 'cancellation_notice_ar';

-- 2. The teacher's payout snapshot is the teacher's business and the admin's.
--    Nothing in the app shows it to a student any more; this makes it
--    unreadable from the client as well.
drop policy if exists payment_targets_select on public.group_payment_targets;
drop policy if exists payment_targets_owner_only on public.group_payment_targets;
create policy payment_targets_owner_only on public.group_payment_targets
  for select to authenticated
  using ((teacher_id = auth.uid()) or app.is_admin());

-- 3. A mobile wallet has to look like an Egyptian mobile wallet. InstaPay and
--    bank transfers keep the existing 6-40 character rule.
alter table public.teacher_wallet_methods
  drop constraint if exists teacher_wallet_methods_egyptian_wallet;
alter table public.teacher_wallet_methods
  add constraint teacher_wallet_methods_egyptian_wallet
  check (
    provider not in ('vodafone_cash', 'etisalat_cash', 'orange_cash', 'we_pay')
    or account_number ~ '^01[0125][0-9]{8}$'
  );
