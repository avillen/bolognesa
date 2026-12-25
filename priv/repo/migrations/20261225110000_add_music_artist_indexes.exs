defmodule Bolognesa.Repo.Migrations.AddMusicArtistIndexes do
  use Ecto.Migration

  def change do
    create index(:music_tracks, [:artist_id])
    create index(:music_albums, [:artist_id])
  end
end
