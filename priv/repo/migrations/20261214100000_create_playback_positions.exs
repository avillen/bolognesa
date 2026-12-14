defmodule Bolognesa.Repo.Migrations.CreatePlaybackPositions do
  use Ecto.Migration

  def up do
    create table(:playback_positions, primary_key: false) do
      add :user_id, references(:accounts_users, on_delete: :delete_all),
        null: false,
        primary_key: true

      add :media_file_id, references(:media_files, on_delete: :delete_all),
        null: false,
        primary_key: true

      add :position_ms, :integer, null: false
      add :updated_at, :utc_datetime_usec, null: false
    end

    create constraint(:playback_positions, :playback_positions_position_non_negative,
             check: "position_ms >= 0"
           )

    create index(:playback_positions, [:media_file_id])
  end

  def down do
    execute """
    DO $$ BEGIN
      IF EXISTS (SELECT 1 FROM playback_positions) THEN
        RAISE EXCEPTION 'Cannot discard playback positions';
      END IF;
    END $$
    """

    drop table(:playback_positions)
  end
end
