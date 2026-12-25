defmodule BolognesaWeb.Series.Review.LiveTest do
  alias Bolognesa.Repo
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Series.Infrastructure.Repositories.EctoIdentificationRepository, as: Repository
  alias Bolognesa.SeriesFixtures, as: MediaFixtures
  alias Bolognesa.SeriesIdentificationFixtures
  alias Bolognesa.Test.DelayedSearchSeriesProvider
  alias Bolognesa.Test.SyntheticSeriesProvider
  alias BolognesaWeb.SeriesFixtures
  alias Ecto.Changeset
  alias Ecto.UUID

  setup %{conn: conn} do
    ctx = SeriesFixtures.setup(conn)
    old = Application.get_env(:bolognesa, :series_provider_adapter)
    Application.put_env(:bolognesa, :series_provider_adapter, SyntheticSeriesProvider)

    on_exit(fn ->
      if old,
        do: Application.put_env(:bolognesa, :series_provider_adapter, old),
        else: Application.delete_env(:bolognesa, :series_provider_adapter)

      File.rm_rf!(ctx.directory)
    end)

    ctx
  end

  test "searches a series selects a season and corrects the whole set", ctx do
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{ctx.media_file.id}")
    render_async(view)
    # The file already has episodes, so the search runs on its own with them filled in.
    render_async(view)
    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    assert has_element?(view, "#series-candidate-201[aria-pressed=true]")
    assert has_element?(view, "#series-correction-form button", "Guardar")
    refute has_element?(view, "#series-correction-form button", "siguiente")

    view
    |> form("#series-correction-form", selection: %{episode_numbers: ["2"]})
    |> render_submit()

    render_async(view)
    assert has_element?(view, "#flash-info", "guardada")
    assert has_element?(view, "#series-file-correction")
    assert {:ok, %{episode_ids: [id]}} = Repository.get(ctx.media_file.id)
    assert id == List.last(ctx.episode_ids)
    render_submit(view, "correct", %{"selection" => %{"episode_numbers" => [""]}})
    assert has_element?(view, "#series-review-feedback", "Selecciona")
  end

  test "invalid retry id gives feedback", ctx do
    {:ok, view, _} = live(ctx.conn, "/series/review")
    render_async(view)
    render_click(view, "retry", %{"file_id" => "bad"})
    assert has_element?(view, "#flash-error", "No se pudo")
  end

  test "retrying another file reports it outside the open panel", ctx do
    other = queued(ctx, "Serie S01E01.mkv")
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{ctx.media_file.id}")
    render_async(view)

    view |> element("#series-review-#{other.id} button", "Reintentar") |> render_click()

    assert has_element?(view, "#flash-info", "solicitada")
    refute has_element?(view, "#series-file-correction", "solicitada")
  end

  test "after saving in place, choosing again fills in what was just saved", ctx do
    file = MediaFixtures.file(ctx.library.id, "Serie S01E01.mkv")
    MediaFixtures.identify(file, 1, [1])
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{file.id}")
    render_async(view)
    render_async(view)
    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    view |> form("#series-season-form", season: %{number: "2"}) |> render_change()
    render_async(view)

    view
    |> form("#series-correction-form", selection: %{episode_numbers: ["2"]})
    |> render_submit()

    # The correction, then the reload of the file that stays open.
    render_async(view)
    render_async(view)

    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    assert has_element?(view, "#series-season-form input[value='2']")
    assert has_element?(view, "#series-episode-selection input[value='2'][checked]")
    refute has_element?(view, "#series-episode-selection input[value='1'][checked]")
  end

  test "a new search cancels the unfinished previous search", ctx do
    Application.put_env(:bolognesa, :series_search_test_owner, self())
    Application.put_env(:bolognesa, :series_provider_adapter, DelayedSearchSeriesProvider)
    on_exit(fn -> Application.delete_env(:bolognesa, :series_search_test_owner) end)
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{ctx.media_file.id}")
    render_async(view)
    render_async(view)
    view |> form("#series-search", search: %{query: "Slow"}) |> render_change()
    assert_receive {:search_started, pid}
    monitor = Process.monitor(pid)
    view |> form("#series-search", search: %{query: "Sin coincidencia"}) |> render_change()
    assert_receive {:DOWN, ^monitor, :process, ^pid, _}
    render_async(view)
    assert has_element?(view, "#series-review-feedback", "No se encontraron")
    refute has_element?(view, "#series-candidate-201")
  end

  test "opens a queued file, saves it and moves on until nothing is left", ctx do
    first = queued(ctx, "Serie S01E01.mkv")
    second = queued(ctx, "Serie S01E05.mkv")
    {:ok, view, _} = live(ctx.conn, "/series/review")
    render_async(view)
    assert has_element?(view, "#series-review-total", "2")

    view |> element("#series-review-#{first.id} a") |> render_click()
    render_async(view)
    render_async(view)
    assert has_element?(view, "#series-review-#{first.id}[aria-current=true]")
    save(view)

    assert_patch(view, "/series/review?file_id=#{second.id}&page=1")
    # The next file loads and then searches.
    render_async(view)
    render_async(view)
    assert has_element?(view, "#flash-info", "guardada")
    assert has_element?(view, "#series-correction-heading-#{second.id}[phx-mounted]")
    # Nothing of the previous file is left behind.
    refute has_element?(view, "#series-correction-form")
    assert {:ok, %{episode_ids: [_]}} = Repository.get(first.id)

    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    # The suggested episode does not exist in the season, so it is reported and unchecked.
    assert has_element?(view, "#series-missing-episodes", "5")
    refute has_element?(view, "#series-episode-selection input[checked]")

    view |> element("button", "Marcar sin identificar") |> render_click()
    render_async(view)
    render_async(view)
    assert_patch(view, "/series/review?page=1")
    render_async(view)
    assert has_element?(view, "#series-review-empty")
    refute has_element?(view, "#series-file-correction")
  end

  test "another season than the suggested one starts unchecked", ctx do
    file = queued(ctx, "Serie S01E02.mkv")
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{file.id}")
    render_async(view)
    render_async(view)
    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    assert has_element?(view, "#series-episode-selection input[value='2'][checked]")
    view |> form("#series-season-form", season: %{number: "2"}) |> render_change()
    render_async(view)
    refute has_element?(view, "#series-episode-selection input[checked]")
  end

  test "an unavailable file is explained and offers no actions", ctx do
    ctx.media_file |> Changeset.change(availability: :missing) |> Repo.update!()
    {:ok, view, _} = live(ctx.conn, "/series/review?file_id=#{ctx.media_file.id}")
    render_async(view)
    assert has_element?(view, "#series-file-unavailable")
    refute has_element?(view, "#series-search")
    refute has_element?(view, "#series-file-correction button")
  end

  # Saves the suggested selection of the open file with the first candidate.
  defp save(view) do
    view |> element("#series-candidate-201") |> render_click()
    render_async(view)
    view |> form("#series-correction-form") |> render_submit()
    # The correction, then the reload that picks the next file.
    render_async(view)
    render_async(view)
  end

  defp queued(ctx, name) do
    file = MediaFixtures.file(ctx.library.id, name)

    SeriesIdentificationFixtures.insert_decision!(
      %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :unmatched,
        needs_review: true,
        failure_reason: "no_match"
      },
      []
    )

    file
  end
end
