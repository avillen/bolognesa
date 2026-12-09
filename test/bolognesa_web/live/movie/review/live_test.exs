defmodule BolognesaWeb.Movie.Review.LiveTest do
  defmodule BlockingMovieProvider do
    @moduledoc false
    @behaviour Bolognesa.Movies.Application.Ports.Providers.MovieProvider

    @impl true
    def search(_query, _year), do: {:ok, []}

    @impl true
    def details(_id) do
      send(Application.fetch_env!(:bolognesa, :blocking_movie_owner), {:details, self()})

      receive do
        :continue -> {:error, :provider_unavailable}
      end
    end
  end

  alias Ecto.UUID
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.MovieIdentificationFixtures
  alias Bolognesa.Repo

  test "review queue shows correction controls", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "review@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("review@example.com", "correct horse battery staple")
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/movies/review")
    render_async(view)
    assert has_element?(view, "#review-list")
    assert has_element?(view, "#correction-form")
  end

  test "administrator can mark a pending file unidentified", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "decision@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("decision@example.com", "correct horse battery staple")

    library =
      Repo.insert!(
        LibrarySchema.changeset(%LibrarySchema{}, %{name: "Review", path: "/ui-review"})
      )

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "Film.mkv",
          size_bytes: 1,
          modified_at: DateTime.utc_now(),
          last_seen_generation: UUID.generate()
        })
      )

    Repo.insert!(
      MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :pending
      })
    )

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/movies/review")
    render_async(view)
    assert has_element?(view, "#review-select-#{file.id}")
    view |> element("#review-select-#{file.id}") |> render_click()
    view |> element("#correction-unidentified") |> render_click()
    render_async(view)
    assert has_element?(view, "#review-feedback", "Corrección guardada")
    assert has_element?(view, "#review-select-#{file.id}")

    assert %{state: :manual_unidentified, origin: :manual} =
             Repo.get_by!(MovieIdentificationSchema, media_file_id: file.id)
  end

  test "missing TMDb token has an actionable review state", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "missing-token@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} =
      Accounts.start_session("missing-token@example.com", "correct horse battery staple")

    library =
      Repo.insert!(
        LibrarySchema.changeset(%LibrarySchema{}, %{name: "No token", path: "/no-token"})
      )

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "Film.mkv",
          size_bytes: 1,
          modified_at: DateTime.utc_now(),
          last_seen_generation: UUID.generate()
        })
      )

    Repo.insert!(
      MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :failed,
        failure_reason: "not_configured"
      })
    )

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/movies/review")
    render_async(view)
    assert has_element?(view, "#review-failure-#{file.id}", "TMDb sin configurar")
    view |> element("#review-select-#{file.id}") |> render_click()
    view |> form("#correction-form", correction: %{query: "Film"}) |> render_change()
    render_async(view)
    assert has_element?(view, "#review-feedback", "TMDb sin configurar")
  end

  test "switching files clears the previous candidate choice", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "switch@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("switch@example.com", "correct horse battery staple")

    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Switch", path: "/switch"}))

    ids =
      for name <- ["A.mkv", "B.mkv"] do
        file =
          Repo.insert!(
            MediaFileSchema.changeset(%MediaFileSchema{}, %{
              library_id: library.id,
              relative_path: name,
              size_bytes: 1,
              modified_at: DateTime.utc_now(),
              last_seen_generation: UUID.generate()
            })
          )

        Repo.insert!(
          MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
            media_file_id: file.id,
            observed_revision: 1,
            token: UUID.generate(),
            state: :pending
          })
        )

        file.id
      end

    [a_id, b_id] = ids
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/movies/review")
    render_async(view)
    view |> element("#review-select-#{a_id}") |> render_click()
    render_click(view, "choose_candidate", %{"tmdb_id" => "123"})
    assert has_element?(view, "#correction-tmdb-id[value='123']")
    view |> element("#review-select-#{b_id}") |> render_click()
    assert has_element?(view, "#correction-tmdb-id[value='']")
  end

  test "a file opened from its movie shows its name and current movie", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "opened@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("opened@example.com", "correct horse battery staple")

    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Opened", path: "/opened"}))

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "carpeta/Confirmada.mkv",
          size_bytes: 1,
          modified_at: DateTime.utc_now(),
          last_seen_generation: UUID.generate()
        })
      )

    movie =
      Repo.insert!(
        MovieSchema.changeset(%MovieSchema{}, %{
          provider: :tmdb,
          provider_id: 77,
          title: "Película actual"
        })
      )

    MovieIdentificationFixtures.insert_decision!(
      %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :automatic,
        origin: :automatic
      },
      movie.id
    )

    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/movies/review?#{%{file_id: file.id}}")
    render_async(view)

    refute has_element?(view, "#review-select-#{file.id}")
    assert has_element?(view, "#correction-file", "Confirmada.mkv")
    assert has_element?(view, "#correction-current-movie", "Película actual")

    {:ok, view, _} = live(conn, ~p"/movies/review?#{%{file_id: file.id + 1_000}}")
    render_async(view)
    assert has_element?(view, "#review-feedback", "Archivo inválido")
    refute has_element?(view, "#correction-file")
  end

  test "a patch while saving keeps the correction and shows its result", %{conn: conn} do
    previous = Application.get_env(:bolognesa, :movie_provider_adapter)
    Application.put_env(:bolognesa, :movie_provider_adapter, BlockingMovieProvider)
    Application.put_env(:bolognesa, :blocking_movie_owner, self())

    on_exit(fn ->
      Application.delete_env(:bolognesa, :blocking_movie_owner)

      if previous,
        do: Application.put_env(:bolognesa, :movie_provider_adapter, previous),
        else: Application.delete_env(:bolognesa, :movie_provider_adapter)
    end)

    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "patch-saving@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} =
      Accounts.start_session("patch-saving@example.com", "correct horse battery staple")

    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Saving", path: "/saving"}))

    [saving_id, other_id] =
      for name <- ["Saving.mkv", "Other.mkv"] do
        file =
          Repo.insert!(
            MediaFileSchema.changeset(%MediaFileSchema{}, %{
              library_id: library.id,
              relative_path: name,
              size_bytes: 1,
              modified_at: DateTime.utc_now(),
              last_seen_generation: UUID.generate()
            })
          )

        Repo.insert!(
          MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
            media_file_id: file.id,
            observed_revision: 1,
            token: UUID.generate(),
            state: :pending
          })
        )

        file.id
      end

    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/movies/review?#{%{file_id: saving_id}}")
    render_async(view)

    view |> form("#correction-choice-form", correction: %{tmdb_id: "5"}) |> render_submit()
    assert_receive {:details, provider}
    assert has_element?(view, "#correction-saving")

    render_patch(view, ~p"/movies/review?#{%{file_id: other_id}}")
    assert has_element?(view, "#correction-saving")
    assert has_element?(view, "#correction-file", "Saving.mkv")

    send(provider, :continue)
    render_async(view)
    assert has_element?(view, "#review-feedback", "No se pudo guardar la corrección")
  end
end
