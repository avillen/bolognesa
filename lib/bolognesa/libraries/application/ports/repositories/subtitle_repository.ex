defmodule Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository do
  @moduledoc """
  Extracted subtitle tracks of the current file revision. A track is extracted at most once
  per revision: its WebVTT text or its failure is stored and later attempts are stale.
  """

  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type adapter :: module()
  @type revision :: pos_integer()
  @type stream_index :: non_neg_integer()
  @type outcome :: {:ok, webvtt :: String.t()} | {:error, SubtitleExtractor.failure()}

  @doc """
  Returns the file and its library while the revision is current, its inspection lists the
  index as a text subtitle track, and nothing is stored for it yet; `{:ok, :stale}` otherwise.
  """
  @callback begin_extraction(MediaFile.id(), revision(), stream_index()) ::
              {:ok, MediaFile.t(), Library.t()} | {:ok, :stale} | {:error, :unavailable}
  @doc "Stores the outcome unless the revision is no longer current."
  @callback store_extraction(MediaFile.id(), revision(), stream_index(), outcome()) ::
              :ok | {:ok, :stale} | {:error, :unavailable}
end
