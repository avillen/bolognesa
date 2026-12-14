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

  test "maps the absolute stream index and returns the WebVTT", %{root: root, path: path} do
    executable =
      fake(root, """
      [ "$5" = "#{path}" ] && [ "$7" = "0:4" ] && [ "$3" = quiet ] || exit 3
      printf 'WEBVTT\\n\\n00:00:01.000 --> 00:00:02.000\\nHola\\n'
      """)

    assert {:ok, "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHola\n"} =
             extract(root, path, executable: executable)
  end

  test "reports failures, invalid output and files that changed meanwhile", %{
    root: root,
    path: path
  } do
    assert {:error, :unreadable} = extract(root, path, executable: fake(root, "exit 1"))
    assert {:error, :invalid_output} = extract(root, path, executable: fake(root, "printf x"))

    assert {:error, :invalid_output} =
             extract(root, path, executable: fake(root, "printf WEBVTT"), max_bytes: 3)

    assert {:error, :timeout} =
             extract(root, path, executable: fake(root, "sleep 5"), timeout_ms: 50)

    changing = fake(root, "printf changed >> \"$5\"\nprintf WEBVTT")
    assert {:error, :source_changed} = extract(root, path, executable: changing)
  end

  defp extract(root, path, opts) do
    {:ok, stat} = File.stat(path, time: :posix)
    {:ok, modified_at} = DateTime.from_unix(stat.mtime)
    library = %Library{id: 1, name: "Test", path: root, content_type: :movie}

    file = %MediaFile{
      relative_path: Path.basename(path),
      size_bytes: stat.size,
      modified_at: modified_at
    }

    FfmpegSubtitleExtractor.extract(library, file, 4, opts)
  end

  defp fake(root, body) do
    path = Path.join(root, "ffmpeg-#{System.unique_integer([:positive])}")
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o700)
    path
  end
end
