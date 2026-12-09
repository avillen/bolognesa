defmodule Bolognesa.Playback.Application.Ports.Services.DeliveryExecutor do
  @moduledoc "Validate physical delivery, start an authorized plan and reach its session."
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan

  @type adapter :: module()
  @type error ::
          :source_inaccessible
          | :source_changed
          | :unsafe_entry
          | :unreadable
          | :unavailable
          | :busy
          | :tool_unavailable
          | :unsafe_root
          | :storage_unavailable
          | :unsupported
  @type result :: {:ok, :direct} | {:ok, :transcode, TranscodeSession.t()} | {:error, error()}
  @callback validate(Source.t()) :: :ok | {:error, error()}
  @callback lookup_session(session_id :: String.t()) ::
              {:ok, TranscodeSession.t()} | {:error, :not_found}
  @callback stop_session(session_id :: String.t(), TranscodeSession.stop_reason()) :: :ok
  @callback prepare(
              actor_id :: pos_integer(),
              ContentRef.t(),
              file_id :: pos_integer(),
              Source.t(),
              DeliveryPlan.t(),
              non_neg_integer(),
              TranscodeSession.replace_reason()
            ) :: result()
end
