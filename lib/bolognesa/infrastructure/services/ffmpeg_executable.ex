defmodule Bolognesa.Infrastructure.Services.FfmpegExecutable do
  @moduledoc "Locates the configured FFmpeg executable shared by transcoding and subtitle extraction."

  @spec find() :: {:ok, Path.t()} | {:error, :tool_unavailable}
  def find do
    case System.find_executable(Application.get_env(:bolognesa, :ffmpeg_executable) || "ffmpeg") do
      nil -> {:error, :tool_unavailable}
      executable -> {:ok, executable}
    end
  end
end
