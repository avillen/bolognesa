defmodule Bolognesa.Playback.StartVideoPlaybackTest do
  alias Bolognesa.MovieIdentificationFixtures
  alias Ecto.Changeset
  alias Ecto.UUID
  use Bolognesa.DataCase, async: false

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Playback
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Infrastructure.Repositories.EctoPlaybackRepository

  test "authorizes only a currently linked available version" do
    actor = %AuthenticatedUser{id: 1, role: :admin}
    movie = movie(100)
    other = movie(101)

    library =
      Repo.insert!(
        LibrarySchema.changeset(%LibrarySchema{}, %{name: "Playback", path: "/playback"})
      )

    file = file(library.id, "film.mp4", :available)
    missing = file(library.id, "missing.mp4", :missing)
    identification = identify(file.id, movie.id)
    identify(missing.id, movie.id)

    assert {:ok, %{path: "/playback", relative_path: "film.mp4", size_bytes: 8} = source} =
             Playback.start_video(actor, {:movie, movie.id}, file.id)

    assert source.__struct__ == Source

    assert {:ok, ^source} =
             Playback.start_video(%{actor | role: :member}, {:movie, movie.id}, file.id)

    assert {:error, :forbidden} = Playback.start_video(nil, {:movie, movie.id}, file.id)
    assert {:error, :not_found} = Playback.start_video(actor, {:movie, other.id}, file.id)
    assert :not_found = EctoPlaybackRepository.fetch_video_source({:movie, other.id}, file.id)
    assert {:error, :missing} = Playback.start_video(actor, {:movie, movie.id}, missing.id)
    assert {:error, :not_found} = Playback.start_video(actor, {:movie, movie.id}, 0)

    identification
    |> MovieIdentificationSchema.changeset(%{
      state: :manual,
      origin: :manual
    })
    |> Repo.update!()

    Repo.update_all(
      from(r in MovieIdentificationSchema,
        where: r.id == ^identification.id
      ),
      set: [movie_id: other.id]
    )

    assert {:error, :not_found} = Playback.start_video(actor, {:movie, movie.id}, file.id)

    assert {:ok, %{relative_path: "film.mp4"}} =
             Playback.start_video(actor, {:movie, other.id}, file.id)
  end

  test "uses only a successful inspection for the current file revision" do
    actor = %AuthenticatedUser{id: 1, role: :admin}
    movie = movie(102)

    library =
      Repo.insert!(
        LibrarySchema.changeset(
          %LibrarySchema{},
          %{name: "Inspected playback", path: "/playback"}
        )
      )

    file = file(library.id, "film.avi", :available)
    identify(file.id, movie.id)

    inspection =
      Repo.insert!(
        InspectionSchema.changeset(%InspectionSchema{}, %{
          media_file_id: file.id,
          token: UUID.generate(),
          observed_revision: file.revision,
          state: :succeeded,
          format: "avi",
          duration_ms: 60_000,
          tracks: %{
            "items" => [
              %{
                "kind" => "video",
                "codec" => "mpeg4",
                "codec_string" => nil,
                "index" => 3,
                "profile" => "Simple Profile",
                "frame_rate" => "24/1",
                "color_transfer" => "bt709"
              },
              %{"kind" => "audio", "codec" => "ac3"}
            ]
          }
        })
      )

    assert {:ok, source} = Playback.start_video(actor, {:movie, movie.id}, file.id)
    assert Map.get(hd(source.tracks), :index) == 3
    assert Map.get(hd(source.tracks), :profile) == "Simple Profile"
    assert Map.get(hd(source.tracks), :frame_rate) == "24/1"
    assert Map.get(hd(source.tracks), :color_transfer) == "bt709"

    assert {:error, :metadata_required} = Negotiation.candidates(source)

    inspection
    |> InspectionSchema.changeset(%{state: :failed})
    |> Repo.update!()

    assert {:ok, %{duration_ms: nil, tracks: []}} =
             Playback.start_video(actor, {:movie, movie.id}, file.id)
  end

  test "preparing an accepted plan reauthorizes and checks revision, mappings and physical source" do
    actor = %AuthenticatedUser{id: 1, role: :admin}
    movie = movie(103)

    directory =
      Path.join(
        hd(Application.fetch_env!(:bolognesa, :library_roots)),
        "negotiated-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(directory)
    on_exit(fn -> File.rm_rf!(directory) end)
    {:ok, root} = LocalSourcePath.canonical_directory(directory)
    path = Path.join(root, "film.mp4")
    File.write!(path, "abcdefgh")
    {:ok, stat} = File.stat(path, time: :posix)

    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Negotiated", path: root}))

    file =
      file(library.id, "film.mp4", :available)
      |> Changeset.change(modified_at: DateTime.from_unix!(stat.mtime * 1_000_000, :microsecond))
      |> Repo.update!()

    identify(file.id, movie.id)

    Repo.insert!(
      InspectionSchema.changeset(%InspectionSchema{}, %{
        media_file_id: file.id,
        token: UUID.generate(),
        observed_revision: 1,
        state: :succeeded,
        format: "mov,mp4,m4a,3gp,3g2,mj2",
        duration_ms: 60_000,
        tracks: %{
          "items" => [
            %{
              "kind" => "video",
              "codec" => "h264",
              "codec_string" => "avc1.42C029",
              "index" => 0,
              "default?" => true,
              "attached_picture?" => false
            }
          ]
        }
      })
    )

    {:ok, source} = Playback.start_video(actor, {:movie, movie.id}, file.id)
    {:ok, [candidate]} = Negotiation.candidates(source)
    plan = %{candidate.plan | transport: :file}
    assert {:ok, :direct} = Playback.prepare_video(actor, {:movie, movie.id}, file.id, plan)

    assert {:ok, :direct} =
             Playback.prepare_video(actor, {:movie, movie.id}, file.id, plan, 60_000)

    for offset <- [-1, 60_001] do
      assert {:error, :invalid_offset} =
               Playback.prepare_video(actor, {:movie, movie.id}, file.id, plan, offset)
    end

    assert {:error, :forbidden} = Playback.prepare_video(nil, {:movie, movie.id}, file.id, plan)
    assert {:error, :not_found} = Playback.prepare_video(actor, {:movie, 0}, file.id, plan)

    assert {:error, :unsupported} =
             Playback.prepare_video(actor, {:movie, movie.id}, file.id, %{plan | video_index: 9})

    File.write!(path, "changed physical source")

    assert {:error, :source_changed} =
             Playback.prepare_video(actor, {:movie, movie.id}, file.id, plan)

    Repo.update!(Changeset.change(file, revision: 2))

    assert {:error, :source_changed} =
             Playback.prepare_video(actor, {:movie, movie.id}, file.id, plan)
  end

  defp movie(provider_id) do
    Repo.insert!(
      movie_changeset(%{
        provider: :tmdb,
        provider_id: provider_id,
        title: "Movie"
      })
    )
  end

  defp file(library_id, relative_path, availability) do
    Repo.insert!(
      MediaFileSchema.changeset(%MediaFileSchema{}, %{
        library_id: library_id,
        relative_path: relative_path,
        size_bytes: 8,
        modified_at: DateTime.utc_now(),
        availability: availability,
        last_seen_generation: UUID.generate()
      })
    )
  end

  defp identify(file_id, movie_id) do
    MovieIdentificationFixtures.insert_decision!(
      %{
        media_file_id: file_id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :automatic,
        origin: :automatic
      },
      movie_id
    )
  end

  defp movie_changeset(attrs),
    do: MovieSchema.changeset(%MovieSchema{}, Map.put_new(attrs, :provider, :tmdb))
end
