defmodule Bolognesa.Playback.Domain.ReadModels.TranscodeSession do
  @moduledoc "Private metadata for one on-demand conversion."

  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan

  @stop_reasons [
    :operator_stop,
    :version_selected,
    :seek,
    :ended,
    :client_error,
    :preparation_timeout,
    :source_invalidated,
    :liveview_terminated
  ]
  @internal_close_reasons [
    :session_replaced,
    :logout,
    :owner_terminated,
    :idle_timeout,
    :storage_limit,
    :ffmpeg_failed,
    :process_missing,
    :shutdown
  ]

  @typedoc "Why a caller asks to end a session; `stop_reasons/0` lists the same values."
  @type stop_reason ::
          :operator_stop
          | :version_selected
          | :seek
          | :ended
          | :client_error
          | :preparation_timeout
          | :source_invalidated
          | :liveview_terminated
  @typedoc "Why a new delivery replaces the actor's running session."
  @type replace_reason :: stop_reason() | :session_replaced
  @typedoc "Every reason a session can close, including those the server decides itself."
  @type close_reason ::
          stop_reason()
          | :session_replaced
          | :logout
          | :owner_terminated
          | :idle_timeout
          | :storage_limit
          | :ffmpeg_failed
          | :process_missing
          | :shutdown
  @type t :: %__MODULE__{
          id: String.t(),
          actor_id: pos_integer(),
          content_ref: ContentRef.t(),
          file_id: pos_integer(),
          revision: pos_integer(),
          offset_ms: non_neg_integer(),
          duration_ms: non_neg_integer() | nil,
          directory: String.t(),
          plan: DeliveryPlan.t(),
          status: :running | :finished
        }

  defstruct [
    :id,
    :actor_id,
    :content_ref,
    :file_id,
    :revision,
    :offset_ms,
    :duration_ms,
    :directory,
    :plan,
    status: :running
  ]

  @doc "Reasons a caller may give when stopping a session."
  @spec stop_reasons() :: [stop_reason()]
  def stop_reasons, do: @stop_reasons

  @doc "Every closure reason that telemetry can report."
  @spec close_reasons() :: [close_reason()]
  def close_reasons, do: @stop_reasons ++ @internal_close_reasons
end
