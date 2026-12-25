defmodule BolognesaWeb.Library.Index.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  on_mount {BolognesaWeb.UserAuth, :ensure_admin}

  alias BolognesaWeb.Library.Index.Components.Confirmation
  alias BolognesaWeb.Library.Index.Components.LibraryForm
  alias BolognesaWeb.Library.Index.Components.LibraryList
  alias BolognesaWeb.Library.Index.Components.RenameForm
  alias BolognesaWeb.Library.Index.Reducer.ApplyScanStatusesCoordinator
  alias BolognesaWeb.Library.Index.Reducer.ConfirmDeleteCoordinator
  alias BolognesaWeb.Library.Index.Reducer.ConfirmReinspectCoordinator
  alias BolognesaWeb.Library.Index.Reducer.FetchScanStatuses
  alias BolognesaWeb.Library.Index.Reducer.InitializeCoordinator
  alias BolognesaWeb.Library.Index.Reducer.PrepareRename
  alias BolognesaWeb.Library.Index.Reducer.PrepareTarget
  alias BolognesaWeb.Library.Index.Reducer.RefreshScanStatusesCoordinator
  alias BolognesaWeb.Library.Index.Reducer.RenameCoordinator
  alias BolognesaWeb.Library.Index.Reducer.SaveCoordinator
  alias BolognesaWeb.Library.Index.Reducer.StartScan
  alias BolognesaWeb.Library.Index.Reducer.Validate
  alias BolognesaWeb.Library.Index.Reducer.ValidateRename

  @impl true
  def mount(_params, _session, socket), do: {:ok, InitializeCoordinator.call(socket)}

  @impl true
  def handle_event("open_library_form", _params, socket),
    do: {:noreply, assign(socket, :show_library_form?, true)}

  def handle_event("close_library_form", _params, socket),
    do: {:noreply, socket |> assign(:show_library_form?, false) |> assign(:form_error, nil)}

  def handle_event("validate", %{"library" => params}, socket),
    do: {:noreply, Validate.call(socket, params)}

  def handle_event("save", %{"library" => params}, socket),
    do: {:noreply, SaveCoordinator.call(socket, params)}

  def handle_event("scan", %{"library_id" => id}, socket),
    do: {:noreply, socket |> StartScan.call(id) |> FetchScanStatuses.call()}

  def handle_event("prepare_reinspect", %{"library_id" => id}, socket),
    do: {:noreply, PrepareTarget.call(socket, :reinspect_target, id)}

  def handle_event("cancel_reinspect", _params, socket),
    do: {:noreply, assign(socket, :reinspect_target, nil)}

  def handle_event("confirm_reinspect", %{"library_id" => id}, socket),
    do: {:noreply, ConfirmReinspectCoordinator.call(socket, id)}

  def handle_event("prepare_delete", %{"library_id" => id}, socket),
    do: {:noreply, PrepareTarget.call(socket, :delete_target, id)}

  def handle_event("cancel_delete", _params, socket),
    do: {:noreply, assign(socket, :delete_target, nil)}

  def handle_event("confirm_delete", %{"library_id" => id}, socket),
    do: {:noreply, ConfirmDeleteCoordinator.call(socket, id)}

  def handle_event("prepare_rename", %{"library_id" => id}, socket),
    do: {:noreply, socket |> PrepareTarget.call(:rename_target, id) |> PrepareRename.call()}

  def handle_event("cancel_rename", _params, socket),
    do: {:noreply, assign(socket, :rename_target, nil)}

  def handle_event("validate_rename", %{"rename" => params}, socket),
    do: {:noreply, ValidateRename.call(socket, params)}

  def handle_event("rename", %{"rename" => params}, socket),
    do: {:noreply, RenameCoordinator.call(socket, params)}

  @impl true
  def handle_info({:library_status_changed, _library_id}, socket) do
    socket = assign(socket, :scan_refresh_pending?, true)
    {:noreply, RefreshScanStatusesCoordinator.call(socket)}
  end

  def handle_info(:scan_refresh_interval_elapsed, socket) do
    socket = assign(socket, :scan_throttle_timer, nil)
    {:noreply, RefreshScanStatusesCoordinator.call(socket)}
  end

  @impl true
  def handle_async({:scan_statuses, request_id}, result, socket),
    do: {:noreply, ApplyScanStatusesCoordinator.call(socket, request_id, result)}
end
