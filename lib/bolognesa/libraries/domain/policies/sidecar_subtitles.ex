defmodule Bolognesa.Libraries.Domain.Policies.SidecarSubtitles do
  @moduledoc """
  Naming rules of the subtitle files next to a video: `<base>.srt`, `<base>.<language>.srt` and
  `<base>.<language>.forced.srt`, or the same with `.vtt`, where `<base>` is the video's name
  without its extension. Only the base is case-sensitive.
  """

  @extensions [".srt", ".vtt"]

  @type sidecar :: %{name: binary(), language: String.t() | nil, forced?: boolean()}

  @doc "Whether a file name has a sidecar's extension."
  @spec sidecar?(binary()) :: boolean()
  def sidecar?(name), do: String.downcase(Path.extname(name), :ascii) in @extensions

  @doc """
  Groups the sidecars among a folder's file names by the base of the video they belong to, the
  longest that fits. Names outside the convention, or without a video, are left out.
  """
  @spec by_video_base(names :: [binary()], video_names :: [binary()]) :: %{
          binary() => [sidecar()]
        }
  def by_video_base(names, video_names) do
    bases = MapSet.new(video_names, &Path.rootname/1)

    names
    |> Enum.filter(&sidecar?/1)
    |> Enum.flat_map(&match(&1, bases))
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp match(name, bases) do
    stem = Path.rootname(name)
    {inner, last} = split_suffix(stem)
    {outer, previous} = split_suffix(inner)

    cond do
      stem in bases ->
        [{stem, %{name: name, language: nil, forced?: false}}]

      inner in bases and language?(last) ->
        [{inner, %{name: name, language: last, forced?: false}}]

      outer in bases and last == "forced" and language?(previous) ->
        [{outer, %{name: name, language: previous, forced?: true}}]

      true ->
        []
    end
  end

  defp split_suffix(name) do
    suffix = name |> Path.extname() |> String.trim_leading(".") |> String.downcase(:ascii)
    {Path.rootname(name), suffix}
  end

  # A code such as es, spa, pt-BR, zh-Hans or es-419, already in lower case.
  defp language?(text), do: text =~ ~r/\A[a-z]{2,3}(-([a-z]{2}|[a-z]{4}|[0-9]{3}))?\z/
end
