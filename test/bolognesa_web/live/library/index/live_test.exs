defmodule BolognesaWeb.Library.Index.LiveTest do
  alias BolognesaWeb.LibraryNavigation, as: BolognesaWebLibraryNavigation
  alias Ecto.Changeset
  alias Phoenix.Component
  alias Phoenix.ConnTest
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  alias Bolognesa.Libraries.Application.UseCases.ReconcileLibraryJobs
  alias Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications

  alias BolognesaWeb.Library.Index.Live
  alias BolognesaWeb.Library.Index.Reducer.ConfirmDeleteCoordinator
  alias BolognesaWeb.Library.Index.Reducer.InitializeCoordinator
  alias Phoenix.LiveView.Channel
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Libraries
  alias Bolognesa.Libraries.Application.UseCases.InspectMediaFile
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScanWorker

  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository

  alias Bolognesa.Libraries.Support.SuccessfulMediaProbe
  alias Bolognesa.Repo
  use Oban.Testing, repo: Bolognesa.Repo

  setup do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "ada@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("ada@example.com", "correct horse battery staple")
    root = Application.fetch_env!(:bolognesa, :library_roots) |> hd()
    path = Path.join(root, "web-#{System.unique_integer([:positive])}")
    File.mkdir_p!(path)
    on_exit(fn -> File.rm_rf!(path) end)
    {:ok, actor} = Accounts.fetch_authenticated_user(token)
    %{token: token, path: path, actor: actor}
  end

  test "add form is contextual, can be dismissed and closes only after saving", %{
    conn: conn,
    token: token,
    path: path
  } do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    refute has_element?(view, "#library-form")
    refute has_element?(view, "#libraries-home-link")
    open_library_form(view)
    assert has_element?(view, "#library-create-panel[role=dialog][aria-modal=true]")
    view |> element("#library-create-cancel") |> render_click()
    refute has_element?(view, "#library-form")
    open_library_form(view)
    view |> form("#library-form", library: %{name: "New", path: path}) |> render_submit()
    refute has_element?(view, "#library-form")
    assert has_element?(view, "#library-success")
  end

  test "status refresh removes libraries no longer returned by the server", %{
    conn: conn,
    token: token,
    actor: actor,
    path: path
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Removed", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    assert has_element?(view, "#libraries-#{library.id}")
    Repo.get!(Bolognesa.Infrastructure.Persistence.LibrarySchema, library.id) |> Repo.delete!()
    send(view.pid, {:library_status_changed, library.id})
    render(view)
    await_status_updates(view)
    refute has_element?(view, "#libraries-#{library.id}")
    assert has_element?(view, "#libraries-empty")
  end

  test "closing the creation form preserves a load failure and does not show an empty library", %{
    actor: actor
  } do
    socket = status_socket(actor)
    socket = Component.assign(socket, :current_scope, %{actor: nil})
    socket = InitializeCoordinator.call(socket)
    {:noreply, socket} = Live.handle_event("open_library_form", %{}, socket)
    {:noreply, socket} = Live.handle_event("close_library_form", %{}, socket)
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))
    document = LazyHTML.from_fragment(html)
    assert LazyHTML.query(document, "#library-load-error") |> LazyHTML.to_tree() != []
    assert LazyHTML.query(document, "#libraries-empty") |> LazyHTML.to_tree() == []
  end

  test "refresh errors are independent of scan feedback and clear on recovery", %{actor: actor} do
    alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator
    alias BolognesaWeb.Library.Index.Reducer.StartScan
    socket = status_socket(actor) |> StartScan.call("invalid")
    request = socket.assigns.scan_request_id
    socket = ApplyScanStatusesCoordinator.call(socket, request, {:ok, {:error, :unavailable}})
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))
    document = LazyHTML.from_fragment(html)
    assert LazyHTML.query(document, "#library-scan-feedback") |> LazyHTML.to_tree() != []
    assert LazyHTML.query(document, "#library-scan-refresh-error") |> LazyHTML.to_tree() != []
    socket = ApplyScanStatusesCoordinator.call(socket, request, {:ok, {:ok, []}})
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))
    document = LazyHTML.from_fragment(html)
    assert LazyHTML.query(document, "#library-scan-feedback") |> LazyHTML.to_tree() != []
    assert LazyHTML.query(document, "#library-scan-refresh-error") |> LazyHTML.to_tree() == []
  end

  test "creates a music library and updates its navigation immediately", %{
    conn: conn,
    token: token,
    path: path
  } do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")

    view
    |> open_library_form()
    |> form("#library-form", library: %{name: "Music", path: path, content_type: "music"})
    |> render_submit()

    assert has_element?(view, "#library-list [data-content-type='music']")
    assert has_element?(view, "nav a[id^=nav-library-] .hero-musical-note")
    assert has_element?(view, "nav a[href^='/music?library_id=']", "Music")
  end

  test "creates a series library and rejects an unknown form type", %{
    conn: conn,
    token: token,
    path: path
  } do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")

    render_submit(view, "save", %{
      "library" => %{"name" => "Series", "path" => path, "content_type" => "mixed"}
    })

    refute has_element?(view, "#library-list [data-library-name='Series']")

    view
    |> open_library_form()
    |> form("#library-form", library: %{name: "Series", path: path, content_type: "series"})
    |> render_submit()

    assert has_element?(view, "#library-list [data-library-name='Series']", "Series")
    assert has_element?(view, "nav a[id^=nav-library-] .hero-tv")
    assert has_element?(view, "nav a[id^=nav-library-]", "Series")
    {:ok, reopened, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    assert has_element?(reopened, "#library-list [data-content-type='series']")
  end

  test "administrator adds a source and sees it after reconnecting", %{
    conn: conn,
    token: token,
    path: path
  } do
    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/libraries")
    refute has_element?(view, "#library-form")
    view |> element("#library-add") |> render_click()
    assert has_element?(view, "#library-form")
    assert has_element?(view, "#libraries-empty")

    view
    |> form("#library-form", library: %{name: "Películas", path: path})
    |> render_submit()

    assert has_element?(view, "#library-list [data-library-name='Películas']")
    {:ok, reopened, _} = live(conn, ~p"/libraries")
    assert has_element?(reopened, "#library-list [data-library-name='Películas']")

    {:ok, new_token} = Accounts.start_session("ada@example.com", "correct horse battery staple")
    new_conn = ConnTest.build_conn() |> init_test_session(user_token: new_token)
    {:ok, new_session, _} = live(new_conn, ~p"/libraries")
    assert has_element?(new_session, "#library-list [data-library-name='Películas']")
  end

  test "duplicate source keeps the form and shows feedback", %{
    conn: conn,
    token: token,
    path: path
  } do
    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/libraries")

    view
    |> open_library_form()
    |> form("#library-form", library: %{name: "One", path: path})
    |> render_submit()

    view
    |> open_library_form()
    |> form("#library-form", library: %{name: "Two", path: path})
    |> render_submit()

    assert has_element?(view, "#library-error")
    assert has_element?(view, "#library-list [data-library-name='One']")
  end

  test "anonymous visitors cannot open libraries", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/login"}}} = live(conn, ~p"/libraries")
  end

  for {locale, inaccessible, outside} <- [
        {"en", "exists and is readable", "BOLOGNESA_LIBRARY_ROOTS"},
        {"es", "exista y tenga permisos de lectura", "BOLOGNESA_LIBRARY_ROOTS"}
      ] do
    test "source failures guide correction and preserve input in #{locale}", %{
      conn: conn,
      token: token,
      path: path
    } do
      conn =
        conn
        |> put_req_header("accept-language", unquote(locale))
        |> init_test_session(user_token: token)

      {:ok, view, _} = live(conn, ~p"/libraries")

      for {source, guidance} <- [
            {Path.join(path, "missing"), unquote(inaccessible)},
            {System.tmp_dir!(), unquote(outside)}
          ] do
        view
        |> open_library_form()
        |> form("#library-form", library: %{name: "Fix this source", path: source})
        |> render_submit()

        assert has_element?(view, "#library-create-panel #library-error", guidance)
        assert has_element?(view, "#library-path[value='#{source}']")
        assert has_element?(view, "#library-name[value='Fix this source']")
        refute has_element?(view, "#library-list [data-library-name='Fix this source']")

        assert has_element?(
                 view,
                 "#library-deployment-help[target='_blank'][rel='noopener noreferrer'][href='https://github.com/avillen/bolognesa/blob/main/deploy/compose/README.md#networking-persistence-and-libraries']"
               )
      end
    end
  end

  test "scan is queued durably and remains visible after reconnect", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Scan", path: path, content_type: :movie})

    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/libraries")
    await_status_updates(view)
    view |> element("#library-scan-#{library.id}") |> render_click()
    await_status_updates(view)
    assert has_element?(view, "#library-scan-#{library.id}[disabled]")
    assert has_element?(view, "#library-scan-state-#{library.id}[data-state='queued']")
    assert {:ok, %{latest_scan: scan}} = library_status(actor, library.id)
    assert_enqueued(worker: ScanWorker, args: %{scan_id: scan.id})
    {:ok, reopened, _} = live(conn, ~p"/libraries")
    await_status_updates(reopened)
    assert has_element?(reopened, "#library-scan-state-#{library.id}[data-state='queued']")
  end

  test "manual drain updates discovery through notifications", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    File.write!(Path.join(path, "movie.MKV"), "video")

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Complete", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    view |> element("#library-scan-#{library.id}") |> render_click()
    await_status_updates(view)
    assert %{success: 1, failure: 0} = Oban.drain_queue(queue: :library_scans)
    render(view)
    await_status_updates(view)
    assert has_element?(view, "#library-scan-state-#{library.id}[data-state='completed']")
    assert has_element?(view, "#library-scan-count-#{library.id}", "1 archivo")
    assert has_element?(view, "#library-scan-completed-#{library.id}")
    refute has_element?(view, "#library-scan-#{library.id}[disabled]")
  end

  test "shows inspection counts and requests a confirmed forced scan", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    File.write!(Path.join(path, "movie.mkv"), "video")

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Technical", path: path, content_type: :movie})

    {:ok, first_scan} = Libraries.start_scan(actor, library.id)
    assert %{success: 1, failure: 0} = Oban.drain_queue(queue: :library_scans)

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    assert has_element?(view, "#library-inspection-counts-#{library.id}[data-pending='1']")
    view |> element("#library-reinspect-#{library.id}") |> render_click()

    assert has_element?(
             view,
             "#library-reinspect-confirm-#{library.id}[role=dialog]",
             "Technical"
           )

    view |> element("#library-reinspect-confirm-button-#{library.id}") |> render_click()
    await_status_updates(view)
    assert has_element?(view, "#library-scan-state-#{library.id}[data-state='queued']")
    assert has_element?(view, "#library-reinspect-#{library.id}[disabled]")
    assert {:ok, %{latest_scan: forced}} = library_status(actor, library.id)
    assert forced.id != first_scan.id
    assert forced.force_inspection?

    {:ok, reopened, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(reopened)
    assert has_element?(reopened, "#library-inspection-counts-#{library.id}")
    assert has_element?(reopened, "#library-reinspect-#{library.id}[disabled]")
  end

  test "renames a library and updates its row and navigation", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Old name", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)

    view |> element("#library-rename-#{library.id}") |> render_click()
    assert has_element?(view, "#library-rename-name[value='Old name']")

    view |> form("#library-rename-form", rename: %{name: ""}) |> render_change()
    assert has_element?(view, "#library-rename-form", "no puede estar vacío")

    view |> form("#library-rename-form", rename: %{name: "New name"}) |> render_submit()
    await_status_updates(view)

    refute has_element?(view, "#library-rename-form")
    assert has_element?(view, "#library-list [data-library-name='New name']")
    assert has_element?(view, "#nav-library-#{library.id}", "New name")
    assert has_element?(view, "#library-success", "New name")
  end

  test "deletes a library after confirmation and removes it from the list and navigation", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Doomed", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    assert has_element?(view, "#nav-library-#{library.id}")

    view |> element("#library-delete-#{library.id}") |> render_click()
    dialog = "#library-delete-confirm-#{library.id}[role=dialog]"
    assert has_element?(view, dialog, "Doomed")
    assert has_element?(view, dialog, "historial de visto")
    view |> element("#library-delete-cancel-button-#{library.id}") |> render_click()
    refute has_element?(view, dialog)
    assert has_element?(view, "#libraries-#{library.id}")

    view |> element("#library-delete-#{library.id}") |> render_click()
    view |> element("#library-delete-confirm-button-#{library.id}") |> render_click()

    refute has_element?(view, dialog)
    refute has_element?(view, "#libraries-#{library.id}")
    refute has_element?(view, "#nav-library-#{library.id}")
    assert has_element?(view, "#library-success", "Doomed")
    await_status_updates(view)
    refute has_element?(view, "#libraries-#{library.id}")
    assert {:ok, []} = Libraries.list_libraries(actor)
  end

  test "deletion is refused with the running work named and the library kept", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Busy", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    view |> element("#library-delete-#{library.id}") |> render_click()
    {:ok, _scan} = Libraries.start_scan(actor, library.id)
    view |> element("#library-delete-confirm-button-#{library.id}") |> render_click()

    assert has_element?(view, "#library-scan-feedback", "escaneo en curso")
    assert has_element?(view, "#libraries-#{library.id}")
    assert has_element?(view, "#nav-library-#{library.id}")
  end

  test "refresh and reconnect show grouped technical failure reasons", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    for name <- ["first.mkv", "second.mkv", "third.mkv"] do
      File.write!(Path.join(path, name), "not media")
    end

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Broken", path: path, content_type: :movie})

    {:ok, _} = Libraries.start_scan(actor, library.id)
    assert %{success: 1, failure: 0} = Oban.drain_queue(queue: :library_scans)

    InspectionSchema
    |> Repo.all()
    |> Enum.with_index()
    |> Enum.each(fn {inspection, index} ->
      reason = if index == 2, do: :source_changed, else: :invalid_output

      inspection
      |> InspectionSchema.changeset(%{state: :failed, failure_reason: reason})
      |> Repo.update!()
    end)

    conn = init_test_session(conn, user_token: token)
    {:ok, view, _} = live(conn, ~p"/libraries")
    await_status_updates(view)

    assert has_element?(
             view,
             "#library-inspection-counts-#{library.id}[data-failed='3']",
             "3 análisis técnicos con error"
           )

    assert has_element?(
             view,
             "#library-inspection-failure-#{library.id}-invalid_output",
             "2 · No se pudieron interpretar los datos técnicos"
           )

    assert has_element?(
             view,
             "#library-inspection-failure-#{library.id}-source_changed",
             "1 · El archivo cambió desde el escaneo"
           )

    assert has_element?(
             view,
             "#library-inspection-help-#{library.id}",
             "Esto no confirma un problema de reproducción"
           )

    {:ok, reopened, _} = live(conn, ~p"/libraries")
    await_status_updates(reopened)
    assert has_element?(reopened, "#library-inspection-counts-#{library.id}[data-failed='3']")
    assert has_element?(reopened, "#library-inspection-failure-#{library.id}-invalid_output")
    assert has_element?(reopened, "#library-inspection-failure-#{library.id}-source_changed")
  end

  @tag capture_log: true
  test "incomplete scan explains that discovered files can still be analysed", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    alias Bolognesa.Infrastructure.Persistence.ScanSchema

    File.write!(Path.join(path, "episode.mkv"), "video")

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Incomplete", path: path, content_type: :series})

    {:ok, scan} = Libraries.start_scan(actor, library.id)
    assert %{success: 1} = Oban.drain_queue(queue: :library_scans)

    Repo.get!(ScanSchema, scan.id)
    |> ScanSchema.changeset(%{state: :failed, failure_reason: :entry_unreadable})
    |> Repo.update!()

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    selector = "#library-scan-error-#{library.id}"
    assert has_element?(view, selector, "Inventario incompleto")
    assert has_element?(view, selector, "1 archivo registrado antes del fallo")
    assert has_element?(view, selector, "Comprueba los permisos de lectura")
    assert has_element?(view, selector, "El análisis de los archivos ya registrados continúa")

    Repo.update_all(InspectionSchema, set: [state: :succeeded])
    send(view.pid, {:library_status_changed, library.id})
    render(view)
    await_status_updates(view)
    refute has_element?(view, selector, "El análisis de los archivos ya registrados continúa")
    assert has_element?(view, selector, "Inventario incompleto")
  end

  @tag capture_log: true
  test "failed scan can be retried and leaving the page does not cancel its job", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Retry", path: path, content_type: :movie})

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    view |> element("#library-scan-#{library.id}") |> render_click()
    await_status_updates(view)
    File.rmdir!(path)
    assert %{cancelled: 1} = Oban.drain_queue(queue: :library_scans)
    render(view)
    await_status_updates(view)
    assert has_element?(view, "#library-scan-error-#{library.id}")
    assert has_element?(view, "#library-scan-#{library.id}[aria-label='Reintentar']")
    File.mkdir_p!(path)
    view |> element("#library-scan-#{library.id}") |> render_click()

    assert {:ok, %{latest_scan: %{state: :queued} = scan}} = library_status(actor, library.id)

    await_status_updates(view)
    ref = Process.monitor(view.pid)
    GenServer.stop(view.pid)
    assert_receive {:DOWN, ^ref, :process, _, _}
    assert_enqueued(worker: ScanWorker, args: %{scan_id: scan.id})
  end

  test "a scan requested in another tab updates an already open library screen", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    {:ok, library} =
      Libraries.create_library(actor, %{name: "Shared", path: path, content_type: :movie})

    conn = init_test_session(conn, user_token: token)
    {:ok, first, _} = live(conn, ~p"/libraries")
    {:ok, second, _} = live(conn, ~p"/libraries")
    await_status_updates(first)
    await_status_updates(second)

    first |> element("#library-scan-#{library.id}") |> render_click()
    await_status_updates(first)
    render(second)
    await_status_updates(second)
    assert has_element?(second, "#library-scan-state-#{library.id}[data-state='queued']")
    assert has_element?(second, "#library-scan-#{library.id}[disabled]")
  end

  test "inspection completion updates counts after the scan has finished", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    File.write!(Path.join(path, "movie.mkv"), "video")

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Inspected", path: path, content_type: :movie})

    {:ok, _} = Libraries.start_scan(actor, library.id)
    assert %{success: 1} = Oban.drain_queue(queue: :library_scans)
    inspection = Repo.one!(InspectionSchema)

    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)
    assert has_element?(view, "#library-inspection-counts-#{library.id}[data-pending='1']")

    assert :ok =
             InspectMediaFile.call(
               inspection.media_file_id,
               inspection.token,
               1,
               EctoInspectionRepository,
               SuccessfulMediaProbe,
               LibraryStatusNotifications
             )

    render(view)
    await_status_updates(view)

    assert has_element?(
             view,
             "#library-inspection-counts-#{library.id}[data-succeeded='1'][data-pending='0']"
           )

    refute has_element?(view, "#library-reinspect-#{library.id}[disabled]")
  end

  test "inspection recovery updates failure feedback after the scan has finished", %{
    conn: conn,
    token: token,
    path: path,
    actor: actor
  } do
    File.write!(Path.join(path, "movie.mkv"), "video")

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Recovered", path: path, content_type: :movie})

    {:ok, _} = Libraries.start_scan(actor, library.id)
    assert %{success: 1} = Oban.drain_queue(queue: :library_scans)
    inspection = Repo.one!(InspectionSchema)
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)

    Repo.get!(Oban.Job, inspection.job_id)
    |> Changeset.change(state: "discarded")
    |> Repo.update!()

    assert :ok =
             ReconcileLibraryJobs.call(
               :inspection,
               DateTime.utc_now(),
               EctoInspectionRepository,
               LibraryStatusNotifications
             )

    render(view)
    await_status_updates(view)
    assert has_element?(view, "#library-inspection-counts-#{library.id}[data-failed='1']")
    assert has_element?(view, "#library-inspection-failure-#{library.id}-attempts_exhausted")
  end

  test "the last notification is followed by a read of the final state", %{
    path: path,
    actor: actor
  } do
    alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Current", path: path, content_type: :movie})

    {:ok, scan} = Libraries.start_scan(actor, library.id)
    {:ok, old_status} = library_status(actor, library.id)
    {:ok, counts} = library_counts(actor, library.id)
    socket = status_socket(actor)
    socket = %{socket | transport_pid: self()}
    {:noreply, socket} = Live.handle_info({:library_status_changed, library.id}, socket)
    old_request = socket.assigns.scan_request_id
    {:noreply, socket} = Live.handle_info({:library_status_changed, library.id}, socket)
    {:noreply, socket} = Live.handle_info(:scan_refresh_interval_elapsed, socket)
    assert socket.assigns.scan_request_id == old_request
    assert socket.assigns.scan_refresh_pending?
    socket = ApplyScanStatusesCoordinator.call(socket, make_ref(), {:ok, {:ok, []}})
    assert socket.assigns.scan_refresh_pending?
    assert socket.assigns.scan_loading?

    {:ok, running, _} = EctoScanRepository.begin_attempt(scan.id, 1)
    {:ok, _} = EctoScanRepository.complete(scan.id, running.generation)

    socket =
      ApplyScanStatusesCoordinator.call(
        socket,
        old_request,
        {:ok, {:ok, [{library, old_status, counts}]}}
      )

    new_request = socket.assigns.scan_request_id
    refute new_request == old_request
    assert socket.assigns.scan_loading?
    refute socket.assigns.scan_refresh_pending?

    socket = finish_read(socket, new_request)
    refute socket.assigns.scan_loading?
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))

    assert LazyHTML.query(
             LazyHTML.from_fragment(html),
             "#library-scan-state-#{library.id}[data-state='completed']"
           )
           |> LazyHTML.to_tree() != []
  end

  test "a failed refresh consumes a pending hint without retrying indefinitely", %{actor: actor} do
    alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator
    socket = status_socket(actor)
    socket = %{socket | transport_pid: self()}
    socket = Component.assign(socket, :current_scope, %{actor: nil})
    socket = Component.assign(socket, :scan_loading?, true)
    request = socket.assigns.scan_request_id
    {:noreply, socket} = Live.handle_info({:library_status_changed, 1}, socket)
    socket = ApplyScanStatusesCoordinator.call(socket, request, {:ok, {:error, :unavailable}})
    retry_request = socket.assigns.scan_request_id
    refute retry_request == request

    socket = finish_read(socket, retry_request)
    refute socket.assigns.scan_loading?
    refute socket.assigns.scan_refresh_pending?
    assert socket.assigns.scan_refresh_error == :unavailable
    {:noreply, socket} = Live.handle_info(:scan_refresh_interval_elapsed, socket)
    assert socket.assigns.scan_request_id == retry_request
  end

  test "a burst of notifications gives one immediate and one trailing read", %{actor: actor} do
    socket = %{status_socket(actor) | transport_pid: self()}
    initial_request = socket.assigns.scan_request_id

    socket = notify(socket)
    first_request = socket.assigns.scan_request_id
    refute first_request == initial_request
    assert Process.read_timer(socket.assigns.scan_throttle_timer) in 1..2000

    socket = Enum.reduce(1..5, socket, fn _, socket -> notify(socket) end)
    socket = finish_read(socket, first_request)
    socket = notify(socket)
    assert socket.assigns.scan_request_id == first_request
    refute socket.assigns.scan_loading?

    {:noreply, socket} = Live.handle_info(:scan_refresh_interval_elapsed, socket)
    trailing_request = socket.assigns.scan_request_id
    refute trailing_request == first_request

    socket = finish_read(socket, trailing_request)
    {:noreply, socket} = Live.handle_info(:scan_refresh_interval_elapsed, socket)
    assert socket.assigns.scan_request_id == trailing_request
    refute socket.assigns.scan_loading?
  end

  test "a user action reads immediately while notifications are throttled", %{actor: actor} do
    socket = %{status_socket(actor) | transport_pid: self()}
    socket = notify(socket)
    throttled_request = socket.assigns.scan_request_id
    socket = finish_read(socket, throttled_request)

    {:noreply, socket} = Live.handle_event("scan", %{"library_id" => "invalid"}, socket)

    refute socket.assigns.scan_request_id == throttled_request
    finish_read(socket, socket.assigns.scan_request_id)
  end

  test "deleting a library reads again what a cancelled reload would have shown", %{
    path: path,
    actor: actor
  } do
    {:ok, doomed} =
      Libraries.create_library(actor, %{name: "Gone", path: path, content_type: :movie})

    kept_path = Path.join(path, "kept")
    File.mkdir_p!(kept_path)

    {:ok, kept} =
      Libraries.create_library(actor, %{name: "Kept", path: kept_path, content_type: :movie})

    socket = %{status_socket(actor) | transport_pid: self()}
    {:ok, _scan} = Libraries.start_scan(actor, kept.id)
    socket = socket |> notify() |> notify()
    cancelled_request = socket.assigns.scan_request_id
    # Let the read finish unapplied: killing it mid-query would drop the sandbox connection.
    assert_receive {:phoenix, :async_result,
                    {:start, {_ref, nil, {:scan_statuses, ^cancelled_request}, _result}}}

    socket =
      socket
      |> Component.assign(:delete_target, %{id: doomed.id, name: doomed.name})
      |> ConfirmDeleteCoordinator.call(Integer.to_string(doomed.id))

    socket = finish_read(socket, socket.assigns.scan_request_id)
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))
    document = LazyHTML.from_fragment(html)

    assert LazyHTML.query(document, "#library-scan-state-#{kept.id}[data-state='queued']")
           |> LazyHTML.to_tree() != []

    assert LazyHTML.query(document, "#library-success") |> LazyHTML.to_tree() != []
  end

  test "a failed live subscription is reported as such and the libraries still load", %{
    actor: actor
  } do
    socket =
      %Phoenix.LiveView.Socket{
        endpoint: BolognesaWeb.Endpoint,
        transport_pid: self(),
        private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}},
        assigns: %{__changed__: %{}, flash: %{}}
      }
      |> Component.assign(:current_scope, %{actor: %{actor | role: :member}})
      |> InitializeCoordinator.call()

    load_error =
      Gettext.gettext(
        BolognesaWeb.Gettext,
        "No se pudieron cargar las bibliotecas. Recarga para reintentar."
      )

    assert is_binary(socket.assigns.scan_feedback)
    refute socket.assigns.scan_feedback == load_error
    assert socket.assigns.load_error == nil
  end

  test "invalid and missing library clicks produce feedback without a job", %{
    conn: conn,
    token: token
  } do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), ~p"/libraries")
    await_status_updates(view)

    for id <- ["0", "-1", "1oops", "999999999"] do
      render_click(view, "scan", %{"library_id" => id})
      assert has_element?(view, "#library-scan-feedback")
      await_status_updates(view)
    end

    refute_enqueued(worker: ScanWorker)
  end

  test "stale status replies and update failures preserve rendered rows", %{
    path: path,
    actor: actor
  } do
    alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator
    alias BolognesaWeb.Library.Index.Reducer.InitializeCoordinator
    alias Live

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Retained", path: path, content_type: :movie})

    {:ok, _scan} = Libraries.start_scan(actor, library.id)
    {:ok, status} = library_status(actor, library.id)
    {:ok, counts} = library_counts(actor, library.id)

    socket =
      %Phoenix.LiveView.Socket{
        endpoint: BolognesaWeb.Endpoint,
        private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}},
        assigns: %{__changed__: %{}, flash: %{}}
      }
      |> Component.assign(:current_scope, %{actor: actor})
      |> with_navigation()
      |> InitializeCoordinator.call()

    request_id = socket.assigns.scan_request_id

    socket =
      ApplyScanStatusesCoordinator.call(
        socket,
        request_id,
        {:ok, {:ok, [{library, status, counts}]}}
      )

    socket = ApplyScanStatusesCoordinator.call(socket, make_ref(), {:ok, {:ok, []}})
    socket = ApplyScanStatusesCoordinator.call(socket, request_id, {:ok, {:error, :unavailable}})
    html = render_component(&Live.render/1, Map.put(socket.assigns, :__changed__, nil))
    document = LazyHTML.from_fragment(html)

    assert LazyHTML.query(document, "#library-scan-state-#{library.id}[data-state='queued']")
           |> LazyHTML.to_tree() != []

    assert LazyHTML.query(document, "#library-scan-refresh-error") |> LazyHTML.to_tree() != []

    assert {:ok, %{latest_scan: %{state: :queued}}} = library_status(actor, library.id)
  end

  test "scan reducer delegates authorization and creates no unauthorized job", %{
    path: path,
    actor: actor
  } do
    alias BolognesaWeb.Library.Index.Reducer.InitializeCoordinator
    alias BolognesaWeb.Library.Index.Reducer.StartScan

    {:ok, library} =
      Libraries.create_library(actor, %{name: "Authorized", path: path, content_type: :movie})

    socket =
      %Phoenix.LiveView.Socket{
        endpoint: BolognesaWeb.Endpoint,
        private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}},
        assigns: %{__changed__: %{}, flash: %{}}
      }
      |> Component.assign(:current_scope, %{actor: actor})
      |> with_navigation()
      |> InitializeCoordinator.call()
      |> Component.assign(:current_scope, %{actor: nil})
      |> StartScan.call(Integer.to_string(library.id))

    html =
      render_component(
        &Live.render/1,
        Map.put(socket.assigns, :__changed__, nil)
      )

    assert LazyHTML.from_fragment(html)
           |> LazyHTML.query("#library-scan-feedback")
           |> LazyHTML.to_tree() != []

    refute_enqueued(worker: ScanWorker)
  end

  test "saving a new source invalidates an older status response", %{path: path, actor: actor} do
    alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator
    alias BolognesaWeb.Library.Index.Reducer.InitializeCoordinator
    alias BolognesaWeb.Library.Index.Reducer.SaveCoordinator

    socket =
      %Phoenix.LiveView.Socket{
        endpoint: BolognesaWeb.Endpoint,
        private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}},
        assigns: %{__changed__: %{}, flash: %{}}
      }
      |> Component.assign(:current_scope, %{actor: actor})
      |> with_navigation()
      |> InitializeCoordinator.call()

    old_request = socket.assigns.scan_request_id
    socket = SaveCoordinator.call(socket, %{"name" => "New source", "path" => path})
    refute socket.assigns.scan_request_id == old_request
    socket = ApplyScanStatusesCoordinator.call(socket, old_request, {:ok, {:ok, []}})

    html =
      render_component(
        &Live.render/1,
        Map.put(socket.assigns, :__changed__, nil)
      )

    assert LazyHTML.from_fragment(html)
           |> LazyHTML.query("#library-list [data-library-name='New source']")
           |> LazyHTML.to_tree() != []
  end

  # Waits for the reads and ends the throttle interval, so a deferred read runs now.
  defp await_status_updates(view) do
    LiveViewTest.render_async(view)
    send(view.pid, :scan_refresh_interval_elapsed)
    html = render(view)

    case Channel.async_pids(view.pid) do
      {:ok, []} -> html
      {:ok, [_ | _]} -> await_status_updates(view)
    end
  end

  defp notify(socket) do
    {:noreply, socket} = Live.handle_info({:library_status_changed, 1}, socket)
    socket
  end

  defp finish_read(socket, request) do
    assert_receive {:phoenix, :async_result,
                    {:start, {_ref, nil, {:scan_statuses, ^request}, result}}}

    {:noreply, socket} = Live.handle_async({:scan_statuses, request}, result, socket)
    socket
  end

  defp library_status(actor, library_id) do
    with {:ok, entries} <- Libraries.list_library_statuses(actor) do
      {_library, status, _counts} = find_entry(entries, library_id)
      {:ok, status}
    end
  end

  defp library_counts(actor, library_id) do
    with {:ok, entries} <- Libraries.list_library_statuses(actor) do
      {_library, _status, counts} = find_entry(entries, library_id)
      {:ok, counts}
    end
  end

  defp find_entry(entries, library_id),
    do: Enum.find(entries, fn {library, _status, _counts} -> library.id == library_id end)

  defp status_socket(actor) do
    %Phoenix.LiveView.Socket{
      endpoint: BolognesaWeb.Endpoint,
      private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}},
      assigns: %{__changed__: %{}, flash: %{}}
    }
    |> Component.assign(:current_scope, %{actor: actor})
    |> with_navigation()
    |> InitializeCoordinator.call()
  end

  defp with_navigation(socket) do
    {:cont, socket} =
      BolognesaWebLibraryNavigation.on_mount(:default, %{}, %{}, %{
        socket
        | router: BolognesaWeb.Router
      })

    socket
  end

  defp open_library_form(view) do
    view |> element("#library-add") |> render_click()
    view
  end
end
