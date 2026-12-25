defmodule Bolognesa.Libraries.Domain.Policies.SubtitleExtraction do
  @moduledoc "Rules for extracting the subtitles of a file revision or a sidecar."

  @doc "Attempts before a transient failure is stored."
  @spec max_attempts() :: pos_integer()
  def max_attempts, do: 3

  @doc "Failures that another attempt may solve, with the file as it is."
  @spec transient_failures() :: [:timeout | :tool_unavailable | :source_inaccessible, ...]
  def transient_failures, do: [:timeout, :tool_unavailable, :source_inaccessible]
end
