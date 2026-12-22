# frozen_string_literal: true

# Moves the free trial back to the account: hosted billing now charges per
# location, so there is one trial per account. Backfills from the latest
# device trial (or account creation + 30 days) so nobody loses trial time.
# Cloud-only billing reads this; harmless for the self-hosted ha-addon.
class AddTrialEndsOnToAccounts < ActiveRecord::Migration[8.1]
  def up
    add_column :accounts, :trial_ends_on, :date

    execute(<<~SQL)
      UPDATE accounts a SET trial_ends_on = sub.latest
      FROM (
        SELECT l.account_id, MAX(d.trial_ends_on) AS latest
        FROM devices d
        JOIN locations l ON l.id = d.location_id
        WHERE d.trial_ends_on IS NOT NULL
        GROUP BY l.account_id
      ) sub
      WHERE a.id = sub.account_id
    SQL

    execute(<<~SQL)
      UPDATE accounts SET trial_ends_on = created_at::date + 30
      WHERE trial_ends_on IS NULL
    SQL
  end

  def down
    remove_column :accounts, :trial_ends_on
  end
end
