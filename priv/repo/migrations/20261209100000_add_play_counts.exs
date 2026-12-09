defmodule Bolognesa.Repo.Migrations.AddPlayCounts do
  use Ecto.Migration

  @tables [:music_listening_activity, :movies_watched, :series_watched_entries]

  def up do
    for table <- @tables do
      alter table(table) do
        add :play_count, :integer, null: false, default: 0
      end

      create constraint(table, :"#{table}_play_count_non_negative", check: "play_count >= 0")
    end

    # Music rows are always observed playbacks; watched marks cannot be told apart, so they stay at 0.
    execute "UPDATE music_listening_activity SET play_count = 1"
  end

  def down do
    execute """
    DO $$ BEGIN
      IF EXISTS (SELECT 1 FROM movies_watched WHERE play_count > 0)
         OR EXISTS (SELECT 1 FROM series_watched_entries WHERE play_count > 0)
         OR EXISTS (SELECT 1 FROM music_listening_activity WHERE play_count > 1) THEN
        RAISE EXCEPTION 'Cannot discard play counts';
      END IF;
    END $$
    """

    for table <- @tables do
      drop constraint(table, :"#{table}_play_count_non_negative")

      alter table(table) do
        remove :play_count
      end
    end
  end
end
