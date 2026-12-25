defmodule BolognesaWeb.Movie.Review.LiveTest do
  alias Bolognesa.Movies.Domain.ValueObjects.MovieCandidate
  alias Bolognesa.Movies.Domain.ValueObjects.ProviderMovie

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

  defmodule ResultsMovieProvider do
    @moduledoc false
    @behaviour Bolognesa.Movies.Application.Ports.Providers.MovieProvider

    @impl true
    def search(_query, _year),
      do:
        {:ok,
         [
           %MovieCandidate{provider_id: 1, title: "Primera"},
           %MovieCandidate{provider_id: 2, title: "Segunda"}
         ]}

    @impl true
    def details(id), do: {:ok, %ProviderMovie{provider_id: id, title: "Elegida"}}
  end

  alias Ecto.Changeset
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
    assert has_element?(view, "#review-empty")
    refute has_element?(view, "#correction-form")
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

    {:ok, view, _} =
      live(init_test_session(conn, user_token: token), ~p"/movies/review?queue=other")

    render_async(view)
    assert has_element?(view, "#review-select-#{file.id}")
    view |> element("#review-select-#{file.id}") |> render_click()
    render_async(view)
    render_async(view)
    view |> element("#correction-unidentified") |> render_click()
    render_async(view)
    assert has_element?(view, "#flash-info", "Identificación guardada")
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
    # Loading the file starts the search on its own.
    render_async(view)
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

    {:ok, view, _} =
      live(init_test_session(conn, user_token: token), ~p"/movies/review?queue=other")

    render_async(view)
    view |> element("#review-select-#{a_id}") |> render_click()
    render_async(view)
    view |> form("#correction-choice-form", correction: %{tmdb_id: "123"}) |> render_change()
    assert has_element?(view, "#correction-choice", "123")
    assert has_element?(view, "#correction-tmdb-id[value='123']")
    view |> element("#review-select-#{b_id}") |> render_click()
    render_async(view)
    assert has_element?(view, "#correction-tmdb-id[value='']")
    refute has_element?(view, "#correction-choice")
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
    assert has_element?(view, "#correction-submit", "Guardar")
    refute has_element?(view, "#correction-submit", "siguiente")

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
    render_async(view)

    view |> form("#correction-choice-form", correction: %{tmdb_id: "5"}) |> render_submit()
    assert_receive {:details, provider}
    assert has_element?(view, "#correction-submit", "Guardando…")

    render_patch(view, ~p"/movies/review?#{%{file_id: other_id}}")
    assert has_element?(view, "#correction-submit", "Guardando…")
    assert has_element?(view, "#correction-file", "Saving.mkv")

    send(provider, :continue)
    render_async(view)
    assert has_element?(view, "#review-feedback", "No se pudo guardar la corrección")
  end

  test "chooses a poster, saves, moves on and empties the queue", %{conn: conn} do
    conn = admin_with_provider(conn)
    [first, second] = queued(["Film.mkv", "Other.mkv"])
    {:ok, view, _} = live(conn, ~p"/movies/review")
    render_async(view)
    assert has_element?(view, "#review-total", "2")

    view |> element("#review-select-#{first.id}") |> render_click()
    settle(view)
    assert has_element?(view, "#review-#{first.id}[aria-current=true]")
    refute has_element?(view, "#correction-candidates [aria-pressed=true]")
    assert has_element?(view, "#correction-submit[disabled]")

    # The latest action wins between a poster and a typed ID.
    view |> element("#candidate-1") |> render_click()
    assert has_element?(view, "#candidate-1[aria-pressed=true]")
    view |> form("#correction-choice-form", correction: %{tmdb_id: "9"}) |> render_change()
    refute has_element?(view, "#correction-candidates [aria-pressed=true]")
    assert has_element?(view, "#correction-choice", "9")
    view |> element("#candidate-2") |> render_click()
    assert has_element?(view, "#correction-choice", "Segunda")
    assert has_element?(view, "#correction-tmdb-id[value='']")

    view |> element("#correction-submit", "Guardar y siguiente") |> render_click()
    # The correction, then the reload that picks the next file.
    render_async(view)
    render_async(view)
    assert_patch(view, "/movies/review?file_id=#{second.id}&page=1")
    settle(view)
    assert has_element?(view, "#flash-info", "guardada")
    assert has_element?(view, "#correction-heading-#{second.id}[phx-mounted]")
    refute has_element?(view, "#correction-choice")

    assert %{state: :manual} =
             Repo.get_by!(MovieIdentificationSchema, media_file_id: first.id)

    view |> element("#correction-unidentified") |> render_click()
    render_async(view)
    render_async(view)
    assert_patch(view, "/movies/review?page=1")
    render_async(view)
    assert has_element?(view, "#review-empty")
    refute has_element?(view, "#correction-file")
  end

  test "retrying another file reports it outside the open panel", %{conn: conn} do
    conn = admin_with_provider(conn)
    [open, other] = queued(["Film.mkv", "Other.mkv"])
    {:ok, view, _} = live(conn, ~p"/movies/review?#{%{file_id: open.id}}")
    settle(view)

    view |> element("#review-retry-#{other.id}") |> render_click()

    assert has_element?(view, "#flash-info", "solicitada")
    refute has_element?(view, "#correction-file", "solicitada")
  end

  test "an unavailable file is explained and offers no actions", %{conn: conn} do
    conn = admin_with_provider(conn)
    [file] = queued(["Gone.mkv"])
    file |> Changeset.change(availability: :missing) |> Repo.update!()
    {:ok, view, _} = live(conn, ~p"/movies/review?#{%{file_id: file.id}}")
    settle(view)
    assert has_element?(view, "#correction-unavailable")
    refute has_element?(view, "#correction-form")
    refute has_element?(view, "#correction-file button")
  end

  # The list and the file load first; then the file's title is searched.
  defp settle(view) do
    render_async(view)
    render_async(view)
  end

  defp admin_with_provider(conn) do
    previous = Application.get_env(:bolognesa, :movie_provider_adapter)
    Application.put_env(:bolognesa, :movie_provider_adapter, ResultsMovieProvider)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:bolognesa, :movie_provider_adapter, previous),
        else: Application.delete_env(:bolognesa, :movie_provider_adapter)
    end)

    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "inbox@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("inbox@example.com", "correct horse battery staple")
    init_test_session(conn, user_token: token)
  end

  defp queued(names) do
    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Inbox", path: "/inbox"}))

    for name <- names do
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

      MovieIdentificationFixtures.insert_decision!(
        %{
          media_file_id: file.id,
          observed_revision: 1,
          token: UUID.generate(),
          state: :unmatched,
          needs_review: true
        },
        nil
      )

      file
    end
  end
end
