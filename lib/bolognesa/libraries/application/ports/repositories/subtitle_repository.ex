defmodule Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository do
  @moduledoc """
  Extracted subtitle tracks of the current file revision. A track is extracted at most once
  per revision: its WebVTT text or its failure is stored and later attempts skip it.
  """

  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type adapter :: module()
  @type revision :: pos_integer()
  @type stream_index :: SubtitleExtractor.stream_index()
  @type outcome :: {:ok, webvtt :: String.t()} | {:error, SubtitleExtractor.failure()}

  @doc """
  Returns the file, its library and the indexes of its text subtitle tracks with nothing
  stored yet while the revision is current; `{:ok, :stale}` when there are none.
  """
  @callback begin_extraction(MediaFile.id(), revision()) ::
              {:ok, MediaFile.t(), Library.t(), [stream_index(), ...]}
              | {:ok, :stale}
              | {:error, :unavailable}
  @doc "Stores one outcome per track unless the revision is no longer current."
  @callback store_extraction(MediaFile.id(), revision(), %{stream_index() => outcome()}) ::
              :ok | {:ok, :stale} | {:error, :unavailable}
end
