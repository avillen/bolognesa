defmodule Bolognesa.Repo.Migrations.CreatePlayHistory do
  use Ecto.Migration

  def up do
    # Counts and music activity are derived from the new play tables; earlier totals are not kept.
    drop table(:music_listening_activity)

    for table <- [:movies_watched, :series_watched_entries] do
      alter table(table) do
        remove :play_count
      end
    end

    create table(:music_plays, primary_key: false) do
      add :user_id, references(:accounts_users, on_delete: :delete_all), null: false
      add :track_id, references(:music_tracks, on_delete: :delete_all), null: false
      add :played_at, :utc_datetime_usec, null: false
    end

    create index(:music_plays, [:user_id, :track_id, :played_at])
    create index(:music_plays, [:track_id])

    create table(:movie_plays, primary_key: false) do
      add :user_id, references(:accounts_users, on_delete: :delete_all), null: false
      add :movie_id, references(:movies, on_delete: :delete_all), null: false
      add :played_at, :utc_datetime_usec, null: false
    end

    create index(:movie_plays, [:user_id, :movie_id, :played_at])
    create index(:movie_plays, [:movie_id])

    create table(:series_plays, primary_key: false) do
      add :user_id, references(:accounts_users, on_delete: :delete_all), null: false
      add :episode_id, references(:episodes, on_delete: :delete_all), null: false
      add :part_number, :integer
      add :played_at, :utc_datetime_usec, null: false
    end

    create constraint(:series_plays, :series_plays_part_valid,
             check: "part_number IS NULL OR part_number BETWEEN 1 AND 100"
           )

    create index(:series_plays, [:user_id, :episode_id, :part_number, :played_at])
    create index(:series_plays, [:episode_id])
  end

  def down do
    execute """
    DO $$ BEGIN
      IF EXISTS (SELECT 1 FROM music_plays)
         OR EXISTS (SELECT 1 FROM movie_plays)
         OR EXISTS (SELECT 1 FROM series_plays) THEN
        RAISE EXCEPTION 'Cannot discard play history';
      END IF;
    END $$
    """

    drop table(:series_plays)
    drop table(:movie_plays)
    drop table(:music_plays)

    create table(:music_listening_activity, primary_key: false) do
      add :user_id, references(:accounts_users, on_delete: :delete_all), null: false
      add :track_id, references(:music_tracks, on_delete: :delete_all), null: false
      add :last_played_at, :utc_datetime_usec, null: false
    end

    create unique_index(:music_listening_activity, [:user_id, :track_id])

    for table <- [:music_listening_activity, :movies_watched, :series_watched_entries] do
      alter table(table) do
        add :play_count, :integer, null: false, default: 0
      end

      create constraint(table, :"#{table}_play_count_non_negative", check: "play_count >= 0")
    end
  end
end
