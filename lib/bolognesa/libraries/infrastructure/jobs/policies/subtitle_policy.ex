defmodule Bolognesa.Libraries.Infrastructure.Jobs.Policies.SubtitlePolicy do
  @moduledoc "Execution budgets for subtitle extraction."

  alias Bolognesa.Libraries.Domain.Policies.SubtitleExtraction

  @spec max_attempts() :: pos_integer()
  def max_attempts, do: SubtitleExtraction.max_attempts()

  # Above the extractor's 10-minute command timeout, below Oban Lifeline's 15-minute rescue.
  @spec timeout_ms() :: pos_integer()
  def timeout_ms, do: 660_000
end
