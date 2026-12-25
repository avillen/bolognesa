defmodule Bolognesa.Series.Domain.ValueObjects.EpisodeHint do
  @moduledoc "Derives series and a bounded episode selection from a relative filename."

  alias Bolognesa.Series.Domain.ValueObjects.EpisodePart
  alias Bolognesa.Series.Domain.ValueObjects.TitleHint

  @marker ~r/(?<![a-z0-9])(?:s\d+e\d+|\d+x\d+)/iu
  @parts ~r/\A(?:s(?<season>\d+)e|(?<alternate>\d+)x)(?<episodes>\d+(?:(?:e|x)\d+|-(?:e)?\d+)*)(?<remainder>.*)\z/iu
  # Video resolutions and audio-channels-plus-codec names look like `season x episode` markers.
  # No `u` flag: names that are not valid UTF-8 must pass through.
  @noise ~r/(?<!\d)(?:\d{3,4}x\d{3,4}|\d\.\dx26[45])(?!\d)/i
  @folder ~r/\A(?:season[ ._-]*|temporada[ ._-]*|s)(\d+)\z/iu

  @type t :: %__MODULE__{
          title: String.t(),
          year: integer() | nil,
          season_number: non_neg_integer(),
          episode_numbers: [pos_integer()],
          part_number: pos_integer() | nil
        }
  @type error :: :unusable_name | :ambiguous_name | :invalid_episode_numbers | :too_many_episodes

  defstruct [:title, :year, :season_number, :episode_numbers, :part_number]

  @spec from_path(binary()) :: {:ok, t()} | {:error, error()}
  def from_path(path) when is_binary(path) do
    if String.valid?(path) and byte_size(path) <= 4096 and Path.type(path) == :relative,
      do: parse(path),
      else: {:error, :unusable_name}
  end

  def from_path(_), do: {:error, :unusable_name}

  defp parse(path) do
    stem = path |> Path.basename() |> Path.rootname() |> strip_noise()

    with {:ok, offset} <- marker(stem),
         prefix = binary_part(stem, 0, offset),
         suffix = binary_part(stem, offset, byte_size(stem) - offset),
         {:ok, season, numbers} <- parse_parts(suffix),
         {:ok, part} <- EpisodePart.from_path(path),
         :ok <- valid_part_selection(part, numbers),
         :ok <- check_folder(path, season),
         {:ok, title} <- title_hint(prefix, path) do
      {:ok,
       %__MODULE__{
         title: title.title,
         year: title.year,
         season_number: season,
         episode_numbers: numbers,
         part_number: part
       }}
    end
  end

  @doc "Removes video resolutions and codec names that read as episode markers."
  @spec strip_noise(binary()) :: binary()
  def strip_noise(name), do: String.replace(name, @noise, "")

  defp valid_part_selection(nil, _), do: :ok
  defp valid_part_selection(_, [_]), do: :ok
  defp valid_part_selection(_, _), do: {:error, :ambiguous_name}

  defp marker(stem) do
    case Regex.scan(@marker, stem, return: :index) do
      [[{offset, _}]] -> {:ok, offset}
      [] -> {:error, :unusable_name}
      _ -> {:error, :ambiguous_name}
    end
  end

  defp parse_parts(suffix) do
    case Regex.named_captures(@parts, suffix) do
      %{
        "season" => season,
        "alternate" => alternate,
        "episodes" => episodes,
        "remainder" => remainder
      } ->
        parsed_selection(season, alternate, episodes, remainder)

      _ ->
        {:error, :unusable_name}
    end
  end

  defp parsed_selection(season, alternate, episodes, remainder) do
    season_number = season |> season_text(alternate) |> String.to_integer()

    with :ok <- valid_remainder(remainder),
         {:ok, numbers} <- episode_numbers(episodes),
         do: {:ok, season_number, numbers}
  end

  defp season_text("", alternate), do: alternate
  defp season_text(season, _alternate), do: season

  defp valid_remainder(""), do: :ok

  defp valid_remainder(remainder) do
    if Regex.match?(~r/\A(?:[\s._\[]|-(?![exs\d]))/iu, remainder),
      do: :ok,
      else: {:error, :ambiguous_name}
  end

  defp episode_numbers(text) do
    cond do
      Regex.match?(~r/\A\d+\z/, text) ->
        validate_numbers([String.to_integer(text)])

      Regex.match?(~r/\A\d+-(?:e)?\d+\z/iu, text) ->
        expand_range(text)

      Regex.match?(~r/\A\d+(?:e\d+)+\z/iu, text) or Regex.match?(~r/\A\d+(?:x\d+)+\z/iu, text) ->
        text |> String.split(~r/[ex]/iu) |> Enum.map(&String.to_integer/1) |> validate_numbers()

      true ->
        {:error, :invalid_episode_numbers}
    end
  end

  defp expand_range(text) do
    [first, last] = Regex.scan(~r/\d+/, text) |> Enum.map(fn [n] -> String.to_integer(n) end)

    cond do
      first <= 0 or last < first -> {:error, :invalid_episode_numbers}
      last - first + 1 > 100 -> {:error, :too_many_episodes}
      true -> {:ok, Enum.to_list(first..last)}
    end
  end

  defp validate_numbers(numbers) do
    cond do
      length(numbers) > 100 ->
        {:error, :too_many_episodes}

      Enum.any?(numbers, &(&1 <= 0)) or Enum.uniq(numbers) != numbers ->
        {:error, :invalid_episode_numbers}

      true ->
        {:ok, numbers}
    end
  end

  defp check_folder(path, season) do
    case folder_number(Path.basename(Path.dirname(path))) do
      nil -> :ok
      ^season -> :ok
      _ -> {:error, :ambiguous_name}
    end
  end

  @doc "Whether `folder` names a season, such as `Season 1` or `Specials`."
  @spec season_folder?(binary()) :: boolean()
  def season_folder?(folder), do: folder_number(folder) != nil

  defp folder_number(folder) do
    case Regex.run(@folder, folder) do
      [_, number] -> String.to_integer(number)
      _ -> special_number(folder)
    end
  end

  defp special_number(folder),
    do: if(String.downcase(folder) in ["especiales", "specials"], do: 0, else: nil)

  defp title_hint(prefix, path) do
    cleaned = String.trim(prefix)

    if Regex.match?(~r/\A[\s._-]*\z/u, prefix),
      do: folder_title(path),
      else: TitleHint.from_title(cleaned)
  end

  @doc "Title of the series folder holding `path`, skipping a season folder."
  @spec folder_title(binary()) :: TitleHint.result()
  def folder_title(path) do
    parent = Path.dirname(path)
    folder = Path.basename(parent)
    directory = if is_nil(folder_number(folder)), do: parent, else: Path.dirname(parent)

    case Path.basename(directory) do
      "." -> {:error, :unusable_name}
      title -> TitleHint.from_title(title)
    end
  end
end
