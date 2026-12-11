defmodule BolognesaWeb.Series.Show.LiveTest do
  alias Bolognesa.Repo
  alias Bolognesa.Series.Domain.ValueObjects.Entry
  alias Bolognesa.Series.Infrastructure.Repositories.EctoWatchedEntriesRepository, as: Repository
  alias Ecto.Changeset
  alias Phoenix.ConnTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias BolognesaWeb.SeriesFixtures

  setup %{conn: conn} do
    ctx = SeriesFixtures.setup(conn)
    on_exit(fn -> File.rm_rf!(ctx.directory) end)
    ctx
  end

  test "renders the protected series show view", ctx do
    assert {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}")
    render_async(view)
    assert has_element?(view, "#series-title", "Serie")

    assert has_element?(
             view,
             "#season-list a[href='/series/seasons/#{ctx.season_id}']",
             "Especiales"
           )
  end

  test "the tab title keeps the section name while the series loads or is missing", ctx do
    assert {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id + 1_000_000}")
    assert page_title(view) == "Series · Bolognesa"
    render_async(view)
    assert page_title(view) == "Series · Bolognesa"
  end

  test "the only series library is marked on a series without a library in the URL", ctx do
    assert {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}")
    assert has_element?(view, "#nav-library-#{ctx.library.id}[aria-current='page']")
  end

  test "rejects anonymous visitors", %{conn: _conn} do
    assert {:error, {:redirect, %{to: "/login"}}} = live(ConnTest.build_conn(), "/series")
  end

  test "malformed page input does not crash the view", ctx do
    assert {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}?page[]=1")
    render_async(view)
  end

  test "a long synopsis starts collapsed below the hero", ctx do
    Repo.get!(Bolognesa.Infrastructure.Persistence.SeriesSchema, ctx.series_id)
    |> Changeset.change(overview: String.duplicate("Series overview. ", 30))
    |> Repo.update!()

    {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}")
    render_async(view)

    assert has_element?(
             view,
             ".series-seasons-body details#series-synopsis:not([open])",
             "Series overview."
           )

    assert has_element?(view, ".media-hero-copy", "1 temporada en tu biblioteca")
  end

  test "offers Start, then Continue, to the regular entries and ignores specials", ctx do
    file = Bolognesa.SeriesFixtures.file(ctx.library.id, "Serie S01E01E02.mp4")
    [first, second] = Bolognesa.SeriesFixtures.identify(file, 1, [1, 2]).episode_ids
    {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}")
    render_async(view)
    assert has_element?(view, "#series-continue[href='/episodes/#{first}?play=1']", "Empezar")

    :ok =
      Repository.mark(
        ctx.actor.id,
        [%Entry{episode_id: first, part_number: nil}],
        DateTime.utc_now()
      )

    {:ok, view, _} = live(ctx.conn, "/series/#{ctx.series_id}")
    render_async(view)

    assert has_element?(
             view,
             "#series-continue[href='/episodes/#{second}?play=1']",
             "Continuar T1·E2"
           )
  end
end
