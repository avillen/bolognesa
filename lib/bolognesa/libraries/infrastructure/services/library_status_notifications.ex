defmodule Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications do
  @moduledoc "Best-effort hints for authorized clients to re-read persisted library status."
  @behaviour Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier

  alias Bolognesa.Infrastructure.Observability.Events

  alias Bolognesa.Infrastructure.Services.PubSubNotifications
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @topic "libraries:statuses"
  @type options :: PubSubNotifications.options()

  @spec subscribe(options()) :: :ok | {:error, :unavailable}
  def subscribe(opts \\ []), do: PubSubNotifications.subscribe(@topic, opts)

  @doc "Subscribes the caller to the end of one file's inspection."
  @spec subscribe_inspection(MediaFile.id(), options()) :: :ok | {:error, :unavailable}
  def subscribe_inspection(file_id, opts \\ []),
    do: PubSubNotifications.subscribe(inspection_topic(file_id), opts)

  @impl true
  def notify(library_id), do: notify(library_id, [])

  @spec notify(Library.id(), options()) :: :ok
  def notify(library_id, opts),
    do:
      deliver(@topic, {:library_status_changed, library_id}, %{library_id: library_id}, opts)

  @impl true
  def notify_inspection(file_id, outcome), do: notify_inspection(file_id, outcome, [])

  @spec notify_inspection(MediaFile.id(), LibraryStatusNotifier.inspection_outcome(), options()) ::
          :ok
  def notify_inspection(file_id, outcome, opts),
    do:
      deliver(
        inspection_topic(file_id),
        {:inspection_finished, file_id, outcome},
        %{file_id: file_id},
        opts
      )

  defp inspection_topic(file_id), do: "libraries:inspections:#{file_id}"

  defp deliver(topic, message, metadata, opts) do
    case PubSubNotifications.broadcast(topic, message, opts) do
      :ok -> :ok
      {:error, _reason} -> unavailable(metadata)
    end
  end

  defp unavailable(metadata) do
    Events.emit(
      :libraries,
      :notification,
      :degraded,
      Map.put(metadata, :reason, :notification_unavailable)
    )

    :ok
  end
end
