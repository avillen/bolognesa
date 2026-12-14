defmodule Bolognesa.Libraries.FfmpegSubtitleExtractorTest do
  use ExUnit.Case, async: false

  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor

  setup do
    root = Path.join(System.tmp_dir!(), "subtitles-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    previous = Application.get_env(:bolognesa, :library_roots)
    Application.put_env(:bolognesa, :library_roots, [root])
    {:ok, canonical_root} = LocalSourcePath.canonical_directory(root)

    on_exit(fn ->
      Application.put_env(:bolognesa, :library_roots, previous)
      File.rm_rf!(root)
    end)

    path = Path.join(canonical_root, "-my film.mkv")
    File.write!(path, "video")
    %{root: canonical_root, path: path}
  end

  test "converts every track in one run, each from its own output", %{root: root, path: path} do
    # Writes the output after each "-map 0:<index>"; track 5 gets something that is not WebVTT.
    # Runs are logged outside the library, whose directory must not change meanwhile.
    runs = Path.join(System.tmp_dir!(), "ffmpeg-runs-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm(runs) end)

    executable =
      fake(root, """
      [ "$3" = quiet ] && [ "$5" = "#{path}" ] || exit 3
      printf '%s\\n' "$*" >> "#{runs}"
      map=
      for arg in "$@"; do
        case "$prev" in -map) map="${arg#0:}" ;; esac
        case "$arg" in *.vtt) if [ "$map" = 5 ]; then printf x > "$arg"; else printf 'WEBVTT\\n\\n%s\\n' "$map" > "$arg"; fi ;; esac
        prev="$arg"
      done
      """)

    assert {:ok, tracks} = extract(root, path, [2, 4, 5], executable: executable)

    assert tracks == %{
             2 => {:ok, "WEBVTT\n\n2\n"},
             4 => {:ok, "WEBVTT\n\n4\n"},
             5 => {:error, :invalid_output}
           }

    assert length(String.split(File.read!(runs), "\n", trim: true)) == 1

    assert {:ok, %{2 => {:error, :invalid_output}}} =
             extract(root, path, [2], executable: executable, max_track_bytes: 3)
  end

  test "reports failures and files that changed meanwhile", %{root: root, path: path} do
    assert {:error, :unreadable} = extract(root, path, [2], executable: fake(root, "exit 1"))

    assert {:error, :timeout} =
             extract(root, path, [2], executable: fake(root, "sleep 5"), timeout_ms: 50)

    changing = fake(root, "printf changed >> \"$5\"")
    assert {:error, :source_changed} = extract(root, path, [2], executable: changing)
  end

  defp extract(root, path, stream_indexes, opts) do
    {:ok, stat} = File.stat(path, time: :posix)
    {:ok, modified_at} = DateTime.from_unix(stat.mtime)
    library = %Library{id: 1, name: "Test", path: root, content_type: :movie}

    file = %MediaFile{
      relative_path: Path.basename(path),
      size_bytes: stat.size,
      modified_at: modified_at
    }

    FfmpegSubtitleExtractor.extract(library, file, stream_indexes, opts)
  end

  defp fake(root, body) do
    path = Path.join(root, "ffmpeg-#{System.unique_integer([:positive])}")
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o700)
    path
  end
end
