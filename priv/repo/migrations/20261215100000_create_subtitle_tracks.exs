defmodule Bolognesa.Repo.Migrations.CreateSubtitleTracks do
  use Ecto.Migration

  def change do
    create table(:subtitle_tracks, primary_key: false) do
      add :media_file_id, references(:media_files, on_delete: :delete_all),
        null: false,
        primary_key: true

      add :observed_revision, :integer, null: false, primary_key: true
      add :stream_index, :integer, null: false, primary_key: true
      add :webvtt, :text
      add :failure_reason, :string
      add :inserted_at, :utc_datetime_usec, null: false
    end

    create constraint(:subtitle_tracks, :subtitle_tracks_revision_positive,
             check: "observed_revision > 0"
           )

    create constraint(:subtitle_tracks, :subtitle_tracks_stream_index_non_negative,
             check: "stream_index >= 0"
           )

    create constraint(:subtitle_tracks, :subtitle_tracks_one_outcome,
             check: "(webvtt IS NULL) <> (failure_reason IS NULL)"
           )
  end
end
