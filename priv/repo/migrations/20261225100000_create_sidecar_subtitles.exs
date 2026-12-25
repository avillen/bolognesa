defmodule Bolognesa.Repo.Migrations.CreateSidecarSubtitles do
  use Ecto.Migration

  def change do
    create table(:sidecar_subtitles) do
      add :media_file_id, references(:media_files, on_delete: :delete_all), null: false
      add :file_name, :binary, null: false
      add :size_bytes, :bigint, null: false
      add :modified_at, :utc_datetime_usec, null: false
      add :language, :string
      add :forced, :boolean, null: false, default: false
      add :webvtt, :text
      add :failure_reason, :string
    end

    create unique_index(:sidecar_subtitles, [:media_file_id, :file_name])

    create constraint(:sidecar_subtitles, :sidecar_subtitles_one_outcome,
             check: "webvtt IS NULL OR failure_reason IS NULL"
           )
  end
end
