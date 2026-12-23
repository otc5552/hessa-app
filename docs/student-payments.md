# Student pays the platform

This is the **student → platform** flow. It is deliberately separate from the
teacher's flow (`teacher_topups` + `review_topup`, which is a teacher buying
platform credit) and from `student_payments`, which records a student paying a
teacher directly. Three different things, three different tables.

## The flow

1. The student is shown the platform's receiving account: **the single row in
   `platform_receiving_accounts`** (provider, account number, holder,
   instructions). It is never a settings key and never hardcoded — there is no
   Vodafone Cash number in `platform_settings`; that table holds prices and
   limits only.
2. The student transfers, then submits: the amount, the number the money came
   from, and a screenshot of the confirmation message. That is a row in
   `student_transfers` with `status = 'submitted'`, written by the student
   under the insert-own policy.
3. The owner sees it in the console and approves or rejects.
4. **Approving calls `review_student_transfer`**, which calls
   `reserve_seat(group_id, student_id)`. The seat is what unlocks the group,
   and it is the same function the app already uses to book, so capacity, the
   payment-target snapshot and the booking number behave exactly as before.
5. The owner settles with the teacher separately. Nothing in this flow moves
   money to a teacher.

## The two rules that are decisions, not accidents

- **A mismatched screenshot is rejected, never adjusted.** The owner compares
  the sender number in the screenshot with the number the student typed, and
  the amount with the group's price. If they do not match, the decision is
  reject with a reason. There is no partial credit and no "corrected" amount:
  a ledger that can be edited by hand is a ledger nobody can trust.
- **A rejection does not release the seat.** The student keeps their place and
  can submit a new proof. Concretely: the seat is only created by
  `reserve_seat` on approval, so a rejected submission never had a seat to
  release — and nothing else can take "their" place because the group's
  capacity is only spent when a booking exists. If the group fills up while
  they are resubmitting, the approval fails loudly with `group_full` and the
  owner sees why; the transfer stays `submitted` rather than silently
  approved without a seat.

## What is not built yet

- The student screen that submits a transfer.
- The owner queue that lists and reviews them.
- The screenshot upload itself (private bucket + signed link, the same pattern
  as the receipts bucket).

The database side is in place and applied; the app side is next. Until it is
built, nothing writes to `student_transfers` and no behaviour has changed for
students: they still book through `reserve_seat` as they do today.

## The student screen and the owner queue

`lib/features/student/pay_group_screen.dart` (route `/pay/:groupId`) replaces
the old one-tap booking. The student sees the platform's receiving account read
from `platform_receiving_accounts`, enters the amount and the sending number,
and uploads the transfer screenshot to the `receipts` bucket under
`<their uid>/transfer-<ts>.<ext>` — the same first-folder-is-your-uid shape the
teacher receipt upload uses, because that is what the bucket's write policy
checks. The row goes into `student_transfers` with status `submitted`. The
button on the group screen now opens this screen instead of calling
`reserve_seat`; nothing in the student app books a seat any more.

The screen shows the latest transfer for that group: under review, approved, or
rejected with the owner's reason plus "your place is still held, send another
one". A rejected transfer can be resubmitted; the seat is not released by a
rejection and not created by a submission.

`lib/features/owner/owner_transfers.dart` is the owner's queue, a tab in the
owner console between the approvals and the groups. It lists transfers filtered
by status, shows the student, the group, the amount, the sending number and the
screenshot (signed URL, 10 minutes), and offers اعتماد / رفض. Approve confirms
first and calls `review_student_transfer(approve)`, which runs
`reserve_seat` — so a group that filled up in the meantime fails the approval
and the transfer stays pending instead of silently confirming nothing. Reject
requires a reason and writes it to `decision_reason`.
