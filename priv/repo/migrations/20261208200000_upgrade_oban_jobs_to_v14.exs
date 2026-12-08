defmodule Bolognesa.Repo.Migrations.UpgradeObanJobsToV14 do
  use Ecto.Migration

  # Oban 2.21+ needs the `suspended` job state (V14); V13 adds pruning indexes.
  def up, do: Oban.Migration.up(version: 14)
  def down, do: Oban.Migration.down(version: 13)
end
