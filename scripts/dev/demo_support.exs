# Helpers shared by the demo seeds and the README capture seed. Changing the WAV
# bytes here changes the README captures, so keep the sample format fixed.
defmodule DemoSupport do
  @moduledoc false

  def require_demo_database! do
    unless Mix.env() == :dev and
             String.starts_with?(System.fetch_env!("BOLOGNESA_DB_NAME"), "bolognesa_demo_") do
      raise "Demo data requires a dedicated demo database"
    end
  end

  # Ten seconds of 16 kHz mono sine wave at `frequency` hertz.
  def write_sine_wav!(path, frequency) do
    File.mkdir_p!(Path.dirname(path))
    sample_rate = 16_000

    pcm =
      for frame <- 0..(sample_rate * 10 - 1), into: <<>> do
        sample = round(:math.sin(2 * :math.pi() * frequency * frame / sample_rate) * 1600)
        <<sample::little-signed-16>>
      end

    File.write!(
      path,
      <<"RIFF", 36 + byte_size(pcm)::little-32, "WAVEfmt ", 16::little-32, 1::little-16,
        1::little-16, sample_rate::little-32, sample_rate * 2::little-32, 2::little-16,
        16::little-16, "data", byte_size(pcm)::little-32, pcm::binary>>
    )
  end
end
