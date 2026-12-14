defmodule Bolognesa.Playback.Domain.Services.SubtitleTiming do
  @moduledoc """
  Moves WebVTT cues from file time to the time of an HLS session that starts `offset_ms` into
  the file, since the browser plays each session from zero. Cues that end before it are dropped.
  """

  @timestamp "((?:\\d+:)?\\d{2}:\\d{2}\\.\\d{3})"
  @timing Regex.compile!("^#{@timestamp} --> #{@timestamp}(.*)$")

  @spec shift(String.t(), non_neg_integer()) :: String.t()
  def shift(webvtt, 0), do: webvtt

  def shift(webvtt, offset_ms) when is_integer(offset_ms) and offset_ms > 0 do
    webvtt
    |> String.replace("\r\n", "\n")
    |> String.split(~r/\n{2,}/)
    |> Enum.flat_map(&shift_block(&1, offset_ms))
    |> Enum.join("\n\n")
  end

  # Header, NOTE and STYLE blocks have no timing line and stay as they are.
  defp shift_block(block, offset_ms) do
    lines = String.split(block, "\n")

    with {identifier, [timing | text]} <- Enum.split_while(lines, &(not timing?(&1))),
         [_, start, stop, settings] <- Regex.run(@timing, timing) do
      start_ms = milliseconds(start) - offset_ms
      shifted(identifier, text, start_ms, milliseconds(stop) - offset_ms, settings)
    else
      _ -> [block]
    end
  end

  defp shifted(_identifier, _text, _start_ms, stop_ms, _settings) when stop_ms <= 0, do: []

  defp shifted(identifier, text, start_ms, stop_ms, settings) do
    timing = "#{timestamp(max(start_ms, 0))} --> #{timestamp(stop_ms)}#{settings}"
    [Enum.join(identifier ++ [timing | text], "\n")]
  end

  defp timing?(line), do: String.contains?(line, "-->")

  defp milliseconds(timestamp) do
    [seconds, millis] = String.split(timestamp, ".")

    seconds =
      seconds
      |> String.split(":")
      |> Enum.reduce(0, &(&2 * 60 + String.to_integer(&1)))

    seconds * 1_000 + String.to_integer(millis)
  end

  defp timestamp(ms) do
    clock =
      Enum.map_join(
        [div(ms, 3_600_000), rem(div(ms, 60_000), 60), rem(div(ms, 1_000), 60)],
        ":",
        &pad(&1, 2)
      )

    "#{clock}.#{pad(rem(ms, 1_000), 3)}"
  end

  defp pad(number, width), do: number |> Integer.to_string() |> String.pad_leading(width, "0")
end
