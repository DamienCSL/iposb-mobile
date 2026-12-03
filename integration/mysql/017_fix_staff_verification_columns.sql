-- 017 — Finish staff verification columns + heal stuck approvals
-- Apply on bbbexpress if Staff Verification "Approve" does not unlock app login.
-- Ignore "Duplicate column name" on re-run.

ALTER TABLE t_mobile_user
  ADD COLUMN verified_at DATETIME NULL
  COMMENT 'When staff account was approved or rejected';

ALTER TABLE t_mobile_user
  ADD COLUMN verified_by VARCHAR(80) NULL
  COMMENT 'FMS admin who verified the staff account';

ALTER TABLE t_mobile_user
  ADD COLUMN verification_note VARCHAR(255) NULL
  COMMENT 'Optional reject reason shown on app login';

-- Heal accounts that were marked active but left pending (partial Approve).
UPDATE t_mobile_user
SET verification_status = 'approved',
    verified_at = COALESCE(verified_at, NOW())
WHERE role IN ('driver', 'dispatcher')
  AND is_active = 1
  AND LOWER(COALESCE(verification_status, '')) IN ('', 'pending');
