defmodule Bolognesa.Playback.Domain.ValueObjects.OutputProfile do
  @moduledoc """
  The fixed H.264 and AAC output of a converted delivery. Negotiation announces it to the
  browser probe and FFmpeg is told to produce it, so both read these values from one place.
  """
  alias Bolognesa.Playback.Domain.ValueObjects.MediaConfiguration

  @max_width 1920
  @max_height 1080
  @max_frame_rate 30
  @video_bit_rate 8_000_000
  # Constrained Baseline (66, constraint set 0xC0) at level 4.1 (41 = 0x29).
  @video_codec_string "avc1.42C029"
  @x264_profile "baseline"
  @x264_level "4.1"

  @audio %{codec_string: "mp4a.40.2", sample_rate: 48_000, channels: 2, bit_rate: 128_000}

  @spec max_width() :: pos_integer()
  def max_width, do: @max_width

  @spec max_height() :: pos_integer()
  def max_height, do: @max_height

  @spec max_frame_rate() :: pos_integer()
  def max_frame_rate, do: @max_frame_rate

  @spec video_bit_rate() :: pos_integer()
  def video_bit_rate, do: @video_bit_rate

  @spec video_codec_string() :: String.t()
  def video_codec_string, do: @video_codec_string

  @spec x264_profile() :: String.t()
  def x264_profile, do: @x264_profile

  @spec x264_level() :: String.t()
  def x264_level, do: @x264_level

  @spec audio() :: MediaConfiguration.audio()
  def audio, do: @audio
end
