defmodule Bolognesa.Libraries.FfmpegSidecarExtractorTest do
  use ExUnit.Case, async: false

  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Domain.Policies.SubtitleExtraction
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSidecarExtractor

  @cue "1\n00:00:01,000 --> 00:00:02,000\n¿Qué? “sí” 5 €\n"

  setup do
    root = Path.join(System.tmp_dir!(), "sidecars-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    previous = Application.get_env(:bolognesa, :library_roots)
    Application.put_env(:bolognesa, :library_roots, [root])
    {:ok, canonical_root} = LocalSourcePath.canonical_directory(root)

    on_exit(fn ->
      Application.put_env(:bolognesa, :library_roots, previous)
      File.rm_rf!(root)
    end)

    # Fails unless the format is forced; otherwise the output is the header and the input.
    executable = Path.join(canonical_root, "ffmpeg")

    File.write!(executable, """
    #!/bin/sh
    [ "$4" = -f ] && [ "$6" = -i ] || exit 3
    for output in "$@"; do :; done
    { printf 'WEBVTT %s\\n\\n' "$5"; cat "$7"; } > "$output"
    """)

    File.chmod!(executable, 0o700)
    %{root: canonical_root, executable: executable}
  end

  test "reads UTF-8, UTF-16 with its mark and Windows-1252 as the same text", context do
    windows_1252 =
      @cue
      |> String.replace("¿Qué? “sí” 5 €", "TEXT")
      |> String.replace("TEXT", <<0xBF, "Qu", 0xE9, "? ", 0x93, "s", 0xED, 0x94, " 5 ", 0x80>>)

    encoded = [
      @cue,
      "\uFEFF" <> @cue,
      utf16(@cue, :little),
      utf16(@cue, :big),
      windows_1252
    ]

    for bytes <- encoded do
      assert extract(context, "film.es.srt", bytes) ==
               {:ok, %{0 => {:ok, "WEBVTT srt\n\n" <> @cue}}}
    end
  end

  test "forces the format of the extension", context do
    assert {:ok, %{0 => {:ok, "WEBVTT webvtt\n" <> _}}} = extract(context, "film.VTT", @cue)
  end

  test "rejects content without cues, binary content and files over the limit", context do
    too_large = @cue <> String.duplicate("a", 2_097_152)

    for bytes <- ["", "<html></html>", @cue <> <<0>>, utf16(@cue, :little) <> "x", too_large] do
      assert extract(context, "film.srt", bytes) == {:error, :invalid_output}
    end
  end

  test "only a sidecar without permission fails for good when files cannot be used", context do
    for {reason, expected} <- [
          eacces: :unreadable,
          eio: :source_inaccessible,
          estale: :source_inaccessible
        ] do
      read = fn _path, _max_bytes -> {:error, reason} end
      assert extract(context, "film.srt", @cue, read: read) == {:error, expected}
    end

    full = fn _path, _text -> {:error, :enospc} end
    assert extract(context, "film.srt", @cue, write: full) == {:error, :tool_unavailable}
    assert :tool_unavailable in SubtitleExtraction.transient_failures()
    assert :source_inaccessible in SubtitleExtraction.transient_failures()
  end

  test "reports a sidecar that no longer matches the scan", context do
    File.write!(Path.join(context.root, "film.srt"), @cue)
    file = %MediaFile{relative_path: "film.srt", size_bytes: 1, modified_at: DateTime.utc_now()}

    assert FfmpegSidecarExtractor.extract(library(context), file, [0]) ==
             {:error, :source_changed}
  end

  defp utf16(text, endianness) do
    encoding = {:utf16, endianness}
    :unicode.encoding_to_bom(encoding) <> :unicode.characters_to_binary(text, :utf8, encoding)
  end

  defp extract(context, name, bytes, opts \\ []) do
    path = Path.join(context.root, name)
    File.write!(path, bytes)
    stat = File.stat!(path, time: :posix)

    file = %MediaFile{
      relative_path: name,
      size_bytes: stat.size,
      modified_at: DateTime.from_unix!(stat.mtime)
    }

    opts = [executable: context.executable] ++ opts
    FfmpegSidecarExtractor.extract(library(context), file, [0], opts)
  end

  defp library(context),
    do: %Library{id: 1, name: "Test", path: context.root, content_type: :movie}
end
