defmodule Bolognesa.Playback.NegotiationTest do
  use ExUnit.Case, async: true
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack
  alias Bolognesa.Playback.Domain.ValueObjects.CapabilityReport
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs

  test "selects the cheapest positively supported transformation with absolute indexes" do
    source = source()
    assert {:ok, candidates} = Negotiation.candidates(source)
    assert length(candidates) <= 6

    for {mode, expected} <- [
          direct: {:original, :original},
          remux: {:copy, :copy},
          audio_conversion: {:copy, :aac},
          video_conversion: {:h264, :copy},
          full_conversion: {:h264, :aac}
        ] do
      candidate = Enum.find(candidates, &(&1.plan.mode == mode))
      assert candidate
      report = report(candidates, candidate.id)
      assert {:ok, observations} = CapabilityReport.new(report, candidates, "generation")
      assert {:ok, plan} = Negotiation.select(source, candidates, observations)
      assert {plan.video_action, plan.audio_action} == expected
      assert plan.video_index == 3
      assert plan.audio_index == 7
      assert plan.revision == 2
    end

    assert {:ok, observations} =
             CapabilityReport.new(report(candidates, :all), candidates, "generation")

    assert {:ok, %{mode: :direct}} = Negotiation.select(source, candidates, observations)
  end

  test "Matroska streams can be copied without inventing missing average bitrates" do
    source = source()
    [video, audio] = source.tracks

    source = %{
      source
      | format: "matroska,webm",
        tracks: [
          %{video | bit_rate: nil},
          %{audio | bit_rate: nil}
        ]
    }

    assert {:ok, candidates} = Negotiation.candidates(source)
    candidate = Enum.find(candidates, &(&1.plan.mode == :remux))
    assert candidate

    {:ok, observations} =
      CapabilityReport.new(report(candidates, candidate.id), candidates, "generation")

    assert {:ok, plan} = Negotiation.select(source, candidates, observations)
    assert plan.video_action == :copy
    assert plan.audio_action == :copy
    assert is_nil(plan.configuration.video.bit_rate)
    assert is_nil(plan.configuration.audio.bit_rate)
  end

  test "High video is copied while surround E-AC-3 becomes AAC instead of re-encoding video" do
    source = source()
    [video, audio] = source.tracks

    source = %{
      source
      | format: "matroska,webm",
        tracks: [
          %{
            video
            | profile: "High",
              level: 40,
              codec_string: "avc1.640028",
              width: 1920,
              height: 960,
              frame_rate: "24000/1001",
              bit_rate: nil
          },
          %{audio | codec: "eac3", codec_string: nil, profile: nil, channels: 6}
        ]
    }

    assert {:ok, candidates} = Negotiation.candidates(source)
    copy = Enum.find(candidates, &(&1.plan.mode == :audio_conversion))
    assert copy.plan.video_action == :copy
    assert copy.plan.configuration.video.codec_string == "avc1.640028"

    refute Enum.any?(candidates, &(&1.plan.mode == :direct))

    {:ok, observations} =
      CapabilityReport.new(report(candidates, copy.id), candidates, "generation")

    assert {:ok, plan} = Negotiation.select(source, candidates, observations)
    assert {plan.video_action, plan.audio_action} == {:copy, :aac}
    assert :ok = Negotiation.validate_plan(source, plan)
  end

  test "Main video with unknown color facts is preserved before converting while AC-3 becomes AAC" do
    source = source()
    [video, audio] = source.tracks

    for {level, codec_string, width, height, rate} <- [
          {31, "avc1.4D401F", 1280, 720, "25/1"},
          {41, "avc1.4D4029", 1920, 1080, "30/1"}
        ] do
      source = %{
        source
        | format: "matroska,webm",
          tracks: [
            %{
              video
              | profile: "Main",
                level: level,
                codec_string: codec_string,
                width: width,
                height: height,
                frame_rate: rate,
                bit_rate: nil,
                color_transfer: nil,
                color_primaries: nil,
                color_space: nil
            },
            %{audio | codec: "ac3", codec_string: nil, profile: nil, sample_rate: 48_000}
          ]
      }

      assert {:ok, [candidate, fallback]} = Negotiation.candidates(source)
      assert candidate.plan.mode == :audio_conversion
      assert fallback.plan.mode == :full_conversion
      assert candidate.plan.video_action == :copy
      assert candidate.plan.audio_action == :aac
      assert candidate.plan.configuration.video.codec_string == codec_string
      assert candidate.plan.configuration.video.bit_rate == nil
      assert candidate.plan.configuration.audio.codec_string == "mp4a.40.2"

      issued = [candidate, fallback]

      {:ok, observations} =
        CapabilityReport.new(report(issued, :all), issued, "generation")

      assert {:ok, plan} = Negotiation.select(source, issued, observations)
      assert plan.mode == :audio_conversion
      assert :ok = Negotiation.validate_plan(source, plan)

      {:ok, rejected} = CapabilityReport.new(report(issued, nil), issued, "generation")
      refute match?({:ok, _}, Negotiation.select(source, issued, rejected))
    end
  end

  test "absent color facts on 8-bit 4:2:0 H.264 imply SDR and allow every delivery" do
    source = source()
    [video, audio] = source.tracks

    for changed <- [
          %{video | color_transfer: nil},
          %{video | color_primaries: nil},
          %{video | color_space: nil},
          %{video | color_transfer: nil, color_primaries: nil, color_space: nil}
        ] do
      assert {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})

      assert Enum.map(candidates, & &1.plan.mode) ==
               [:direct, :remux, :audio_conversion, :video_conversion, :full_conversion]
    end
  end

  test "absent color facts never establish encoding for other high bit depth or modern codecs" do
    source = source()
    [video, audio] = source.tracks
    untagged = %{video | color_transfer: nil, color_primaries: nil, color_space: nil}

    for changed <- [
          %{untagged | pixel_format: "yuv420p10le", bit_depth: 10, profile: "High 10"},
          %{untagged | codec: "vp9", codec_string: nil, profile: "Profile 0"},
          %{untagged | profile: nil}
        ] do
      result = Negotiation.candidates(%{source | tracks: [changed, audio]})
      modes = with {:ok, candidates} <- result, do: Enum.map(candidates, & &1.plan.mode)
      refute is_list(modes) and Enum.any?(modes, &(&1 in [:video_conversion, :full_conversion]))
    end
  end

  test "the output announced to the browser is the output FFmpeg is told to produce" do
    assert {:ok, candidates} = Negotiation.candidates(source())
    plan = Enum.find(candidates, &(&1.plan.mode == :full_conversion)).plan
    %{video: video, audio: audio} = plan.configuration

    pairs =
      plan
      |> FfmpegArgs.for("/movies/input.mkv", "/tmp/session", 0, threads: 2)
      |> Enum.chunk_every(2, 1, :discard)

    assert ["-vf", "scale=#{video.width}:#{video.height}:flags=fast_bilinear"] in pairs
    assert ["-r", Float.to_string(video.frame_rate)] in pairs
    assert ["-maxrate:v", "#{div(video.bit_rate, 1_000_000)}M"] in pairs
    assert ["-b:a", "#{div(audio.bit_rate, 1_000)}k"] in pairs
    assert ["-ar", Integer.to_string(audio.sample_rate)] in pairs
    assert ["-ac", Integer.to_string(audio.channels)] in pairs
  end

  test "untagged HEVC Main 10 is encoded to 8-bit H.264 with AAC audio" do
    source = untagged_hevc_main10_source()

    assert {:ok, [full] = issued} = Negotiation.candidates(source)
    assert full.plan.mode == :full_conversion
    assert {full.plan.video_action, full.plan.audio_action} == {:h264, :aac}
    assert full.plan.configuration.video.codec_string == "avc1.42C029"

    {:ok, observations} = CapabilityReport.new(report(issued, full.id), issued, "generation")
    assert {:ok, %{mode: :full_conversion}} = Negotiation.select(source, issued, observations)
  end

  test "HEVC Main 10 with declared HDR color facts is not encoded" do
    source = untagged_hevc_main10_source()
    [video, audio, subtitle] = source.tracks

    for changed <- [
          %{video | color_transfer: "smpte2084"},
          %{video | color_transfer: "arib-std-b67"},
          %{video | color_primaries: "bt2020"},
          %{video | color_space: "bt2020nc"}
        ] do
      assert {:error, :metadata_required} =
               Negotiation.candidates(%{source | tracks: [changed, audio, subtitle]})
    end
  end

  test "untagged 8-bit HEVC Main is encoded, but declared HDR facts are not" do
    [video, audio, subtitle] = untagged_hevc_main10_source().tracks
    main = %{video | profile: "Main", pixel_format: "yuv420p", bit_depth: 8}
    tracks = fn video -> %Source{revision: 1, format: "mp4", tracks: [video, audio, subtitle]} end

    assert {:ok, candidates} = Negotiation.candidates(tracks.(main))
    assert :full_conversion in Enum.map(candidates, & &1.plan.mode)

    for changed <- [%{main | color_transfer: "smpte2084"}, %{main | color_primaries: "bt2020"}] do
      assert {:error, :metadata_required} = Negotiation.candidates(tracks.(changed))
    end
  end

  test "HEVC 1080p50 level 4.1 is copied for the real episode, with a full-conversion fallback" do
    source = %Source{
      revision: 1,
      format: "matroska,webm",
      tracks: [
        %TechnicalTrack{
          kind: :video,
          index: 0,
          codec: "hevc",
          codec_string: "hvc1.1.6.L123.B0",
          profile: "Main",
          level: 123,
          width: 1920,
          height: 1080,
          frame_rate: "50/1",
          pixel_format: "yuv420p",
          bit_depth: 8,
          attached_picture?: false,
          default?: true
        },
        %TechnicalTrack{
          kind: :audio,
          index: 1,
          codec: "aac",
          codec_string: "mp4a.40.2",
          profile: "LC",
          channels: 2,
          sample_rate: 44_100,
          default?: true
        }
      ]
    }

    assert {:ok, [_direct, remux | _] = issued} = Negotiation.candidates(source)
    full = List.last(issued)

    assert Enum.map(issued, & &1.plan.mode) ==
             [:direct, :remux, :audio_conversion, :video_conversion, :full_conversion]

    assert {remux.plan.mode, remux.plan.audio_action} == {:remux, :copy}
    assert remux.plan.configuration.container == :fmp4
    assert remux.plan.configuration.video.frame_rate == 50.0
    assert full.plan.mode == :full_conversion
    assert full.plan.configuration.video.frame_rate == 25.0

    {:ok, positive} = CapabilityReport.new(report(issued, remux.id), issued, "generation")
    assert {:ok, %{mode: :remux}} = Negotiation.select(source, issued, positive)

    {:ok, negative} = CapabilityReport.new(report(issued, full.id), issued, "generation")

    assert {:ok, %{mode: :full_conversion}} = Negotiation.select(source, issued, negative)
  end

  test "4K HDR10 and HLG HEVC is copied while E-AC-3 5.1 becomes AAC, and is never encoded" do
    [video, audio] = uhd_hdr_source().tracks

    for transfer <- ["smpte2084", "arib-std-b67"] do
      source = %{uhd_hdr_source() | tracks: [%{video | color_transfer: transfer}, audio]}

      assert {:ok, issued} = Negotiation.candidates(source)
      assert [copied] = Enum.reject(issued, &(&1.plan.mode == :direct))
      assert copied.plan.mode == :audio_conversion
      assert {copied.plan.video_action, copied.plan.audio_action} == {:copy, :aac}
      assert copied.plan.configuration.container == :fmp4
      assert copied.plan.configuration.video.codec_string == "hvc1.2.4.L150.B0"
      assert copied.plan.configuration.video.width == 3840
      assert copied.plan.configuration.video.height == 1740

      {:ok, positive} = CapabilityReport.new(report(issued, copied.id), issued, "generation")
      assert {:ok, %{mode: :audio_conversion}} = Negotiation.select(source, issued, positive)

      {:ok, negative} = CapabilityReport.new(report(issued, nil), issued, "generation")
      assert {:error, :unsupported_conversion} = Negotiation.select(source, issued, negative)

      compatible = Map.put(report(issued, :all), "preference", "compatible")
      {:ok, observations} = CapabilityReport.new(compatible, issued, "generation")

      assert {:error, :unsupported_conversion} = Negotiation.select(source, issued, observations)
    end
  end

  test "HEVC copy stops at level 5.1, 3840x2160 and fully declared Main 10 HDR" do
    source = uhd_hdr_source()
    [video, audio] = source.tracks

    limit = %{video | level: 153, width: 3840, height: 2160}

    assert {:ok, [%{plan: %{video_action: :copy}}]} =
             Negotiation.candidates(%{source | tracks: [limit, audio]})

    for changed <- [
          %{video | level: 156},
          %{video | width: 3842},
          %{video | height: 2162},
          %{video | color_transfer: nil},
          %{video | color_primaries: nil},
          %{video | color_space: nil},
          %{video | color_transfer: "bt709"},
          %{video | profile: "Main", pixel_format: "yuv420p", bit_depth: 8}
        ] do
      # E-AC-3 rules out the original and HDR is never encoded, so nothing is left.
      assert {:error, :metadata_required} =
               Negotiation.candidates(%{source | tracks: [changed, audio]})
    end
  end

  test "AV1 HDR10 is copied into fMP4 while AC-3 5.1 becomes AAC, and is never encoded" do
    source = uhd_hdr_av1_source()

    assert {:ok, issued} = Negotiation.candidates(source)
    assert [copied] = Enum.reject(issued, &(&1.plan.mode == :direct))

    assert {copied.id, copied.plan.mode, copied.plan.video_action, copied.plan.audio_action} ==
             {"c2", :audio_conversion, :copy, :aac}

    assert copied.plan.configuration.container == :fmp4
    assert copied.plan.configuration.mime == "video/mp4"
    assert copied.plan.configuration.video.codec_string == "av01.0.12M.10"

    {:ok, positive} = CapabilityReport.new(report(issued, copied.id), issued, "generation")
    assert {:ok, %{mode: :audio_conversion}} = Negotiation.select(source, issued, positive)

    {:ok, negative} = CapabilityReport.new(report(issued, nil), issued, "generation")
    assert {:error, :unsupported_conversion} = Negotiation.select(source, issued, negative)
  end

  test "SDR AV1 is copied in 8 and 10 bits, with MP3 converted to AAC" do
    [video, audio] = uhd_hdr_av1_source().tracks
    sdr = %{video | color_transfer: "bt709", color_primaries: "bt709", color_space: "bt709"}
    eight_bit = %{sdr | codec_string: "av01.0.00M.08", level: 0, pixel_format: "yuv420p"}
    mp3 = %{audio | codec: "mp3", channels: 2}

    for changed <- [sdr, %{eight_bit | bit_depth: 8}] do
      source = %{uhd_hdr_av1_source() | tracks: [changed, mp3]}
      assert {:ok, candidates} = Negotiation.candidates(source)

      assert [%{plan: %{audio_action: :aac, configuration: %{container: :fmp4}}}] =
               Enum.filter(candidates, &(&1.plan.mode == :audio_conversion))
    end
  end

  test "AV1 copy stops at level 5.1, 3840x2160, 8 Mbps and fully declared 10-bit HDR" do
    source = uhd_hdr_av1_source()
    [video, audio] = source.tracks

    limit = %{video | level: 13, width: 3840, height: 2160, bit_rate: 8_000_000}

    assert {:ok, [%{plan: %{video_action: :copy}}]} =
             Negotiation.candidates(%{source | tracks: [limit, audio]})

    for changed <- [
          %{video | level: 14},
          %{video | width: 3842},
          %{video | height: 2162},
          %{video | bit_rate: 8_000_001},
          %{video | color_transfer: nil},
          %{video | color_primaries: nil},
          %{video | color_space: nil},
          %{video | profile: "High"},
          %{video | pixel_format: "yuv420p", bit_depth: 8}
        ] do
      assert {:error, :metadata_required} =
               Negotiation.candidates(%{source | tracks: [changed, audio]})
    end

    # An inspection made before AV1 identifiers existed has no codec string.
    assert {:error, :metadata_required} =
             Negotiation.candidates(%{source | tracks: [%{video | codec_string: nil}, audio]})
  end

  test "H.264 is not copied with HDR facts or above 1080p" do
    source = source()
    [video, audio] = source.tracks
    hdr = %{color_transfer: "smpte2084", color_primaries: "bt2020", color_space: "bt2020nc"}

    for changed <- [Map.merge(video, hdr), %{video | width: 3840, height: 2160}] do
      {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      refute Enum.any?(candidates, &(&1.plan.video_action == :copy))
    end
  end

  test "untagged Xvid AVI with MP3 is converted instead of requiring metadata" do
    source = %Source{
      revision: 1,
      format: "avi",
      tracks: [
        %TechnicalTrack{
          kind: :video,
          index: 0,
          codec: "mpeg4",
          profile: "Simple Profile",
          level: 3,
          width: 720,
          height: 404,
          frame_rate: "24/1",
          bit_rate: 1_999_458,
          pixel_format: "yuv420p",
          bit_depth: 8,
          attached_picture?: false,
          default?: false
        },
        %TechnicalTrack{
          kind: :audio,
          index: 1,
          codec: "mp3",
          channels: 2,
          sample_rate: 44_100,
          bit_rate: 128_000,
          default?: false
        }
      ]
    }

    assert {:ok, [copied_audio, candidate] = issued} = Negotiation.candidates(source)
    assert copied_audio.plan.mode == :video_conversion
    assert {copied_audio.plan.video_action, copied_audio.plan.audio_action} == {:h264, :copy}
    assert copied_audio.plan.configuration.audio.codec_string == "mp4a.40.34"
    assert candidate.plan.mode == :full_conversion
    assert {candidate.plan.video_action, candidate.plan.audio_action} == {:h264, :aac}
    assert candidate.plan.configuration.video.width == 720
    assert candidate.plan.configuration.video.height == 404

    {:ok, observations} =
      CapabilityReport.new(report(issued, candidate.id), issued, "generation")

    assert {:ok, %{mode: :full_conversion}} = Negotiation.select(source, issued, observations)

    assert {:error, :metadata_required} =
             Negotiation.candidates(%{
               source
               | tracks: [%{hd(source.tracks) | bit_depth: 10, pixel_format: "yuv420p10le"}]
             })
  end

  test "explicit unsupported color facts still prevent copying" do
    source = source()
    [video, audio] = source.tracks

    for changed <- [
          %{video | color_transfer: "arib-std-b67"},
          %{video | color_primaries: "bt2020", color_transfer: nil},
          %{video | color_space: "bt2020nc", color_transfer: nil}
        ] do
      assert {:ok, [candidate]} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      assert candidate.plan.mode == :direct
    end
  end

  test "compatible preference selects the verified full conversion envelope" do
    source = source()
    {:ok, candidates} = Negotiation.candidates(source)
    report = Map.put(report(candidates, :all), "preference", "compatible")
    {:ok, observations} = CapabilityReport.new(report, candidates, "generation")
    assert {:ok, plan} = Negotiation.select(source, candidates, observations)
    assert plan.mode == :full_conversion
    assert plan.configuration.video.codec_string == "avc1.42C029"
    assert plan.configuration.video.width == 1920
    assert plan.configuration.video.height == 1080
    assert plan.configuration.video.frame_rate == 30.0
    assert plan.configuration.video.bit_rate == 8_000_000
    assert plan.configuration.audio.codec_string == "mp4a.40.2"
    assert plan.configuration.audio.sample_rate == 48_000
    assert plan.configuration.audio.channels == 2
    assert plan.configuration.audio.bit_rate == 128_000
  end

  test "silent sources omit all audio actions and do not upscale" do
    source = source()
    [video, _audio] = source.tracks
    source = %{source | tracks: [%{video | width: 320, height: 180, frame_rate: "24/1"}]}
    {:ok, candidates} = Negotiation.candidates(source)
    assert Enum.all?(candidates, &is_nil(&1.plan.audio_index))
    full = Enum.find(candidates, &(&1.plan.video_action == :h264))
    assert full.plan.audio_action == :absent
    assert full.plan.configuration.audio == nil
    assert full.plan.configuration.video.width == 320
    assert full.plan.configuration.video.height == 180
    assert full.plan.configuration.video.frame_rate == 24.0
  end

  test "direct delivery requires unambiguous default tracks and excludes attached pictures" do
    source = source()
    [video, audio] = source.tracks
    alternate = %{audio | index: 9, default?: true}

    source = %{
      source
      | tracks: [
          alternate,
          %{audio | default?: false},
          video,
          %{video | index: 0, attached_picture?: true}
        ]
    }

    {:ok, candidates} = Negotiation.candidates(source)
    refute Enum.any?(candidates, &(&1.plan.mode == :direct))
    assert Enum.all?(candidates, &(&1.plan.video_index == 3 and &1.plan.audio_index == 9))
  end

  test "the requested audio track replaces the default one through selection and validation" do
    source = source()
    [video, audio] = source.tracks
    dts = %{audio | index: 8, codec: "dts", codec_string: nil, default?: false}
    source = %{source | tracks: [video, audio, dts]}

    assert {:ok, default} = Negotiation.candidates(source)
    assert Enum.all?(default, &(&1.plan.audio_index == 7))
    assert {:ok, ^default} = Negotiation.candidates(source, 4)
    no_default = [video, %{audio | default?: false}, dts]
    assert {:ok, ^default} = Negotiation.candidates(%{source | tracks: no_default})

    assert {:ok, issued} = Negotiation.candidates(source, 8)
    assert Enum.all?(issued, &(&1.plan.audio_index == 8))
    full = Enum.find(issued, &(&1.plan.mode == :full_conversion))
    {:ok, observations} = CapabilityReport.new(report(issued, full.id), issued, "generation")

    assert {:ok, %{audio_index: 8, audio_action: :aac} = plan} =
             Negotiation.select(source, issued, observations)

    assert :ok = Negotiation.validate_plan(source, plan)
    assert {:error, :unsupported} = Negotiation.validate_plan(source, %{plan | audio_index: 4})
  end

  test "HDR can be probed directly but never produces an SDR conversion candidate" do
    source = source()
    [video, audio] = source.tracks
    source = %{source | tracks: [%{video | color_transfer: "smpte2084"}, audio]}
    assert {:ok, [candidate]} = Negotiation.candidates(source)
    assert candidate.plan.mode == :direct

    {:ok, observations} =
      CapabilityReport.new(report([candidate], nil), [candidate], "generation")

    assert {:error, :unsupported_conversion} =
             Negotiation.select(source, [candidate], observations)
  end

  test "unknown profile or stream indexes never establish safe transformation" do
    source = source()
    [video, audio] = source.tracks

    for altered <- [%{video | profile: nil}, %{video | bit_depth: nil}] do
      source = %{source | tracks: [altered, audio]}
      assert {:ok, [candidate]} = Negotiation.candidates(source)
      assert candidate.plan.mode == :direct
      {:ok, report} = CapabilityReport.new(report([candidate], nil), [candidate], "generation")
      assert {:error, :metadata_required} = Negotiation.select(source, [candidate], report)
    end

    assert {:error, :metadata_required} =
             Negotiation.candidates(%{source | tracks: [%{video | index: nil}]})
  end

  test "HEVC is copied into fMP4 as hvc1 while multichannel AAC becomes AAC" do
    source = source()
    [video, audio] = source.tracks
    hevc = %{video | codec: "hevc", codec_string: "hev1.1.6.L93.B0", profile: "Main"}
    source = %{source | tracks: [hevc, %{audio | channels: 6}]}

    {:ok, candidates} = Negotiation.candidates(source)
    assert Enum.map(candidates, & &1.plan.mode) == [:direct, :audio_conversion, :full_conversion]
    [direct, copied, full] = candidates
    assert direct.plan.configuration.video.codec_string == "hev1.1.6.L93.B0"
    assert copied.plan.configuration.container == :fmp4
    assert copied.plan.configuration.mime == "video/mp4"
    assert copied.plan.configuration.video.codec_string == "hvc1.1.6.L93.B0"
    assert full.plan.configuration.container == :mpegts

    # MP3 is only copied in MPEG-TS; profiles outside Main/Main 10 are never copied.
    mp3 = %{audio | codec: "mp3", codec_string: nil, profile: nil}
    {:ok, candidates} = Negotiation.candidates(%{source | tracks: [hevc, mp3]})

    assert Enum.map(candidates, & &1.plan.mode) == [
             :audio_conversion,
             :video_conversion,
             :full_conversion
           ]

    assert [%{plan: %{configuration: %{container: :mpegts}}}] =
             Enum.filter(candidates, &(&1.plan.audio_action == :copy))

    for changed <- [%{hevc | profile: "Main 4:4:4"}, %{hevc | pixel_format: "yuv420p10le"}] do
      {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      refute Enum.any?(candidates, &(&1.plan.video_action == :copy))
    end
  end

  test "browsers that decode HEVC get the copy; others get the full conversion" do
    source = untagged_hevc_main10_source()
    [video, audio, subtitle] = source.tracks
    source = %{source | tracks: [%{video | codec_string: "hvc1.2.4.L120.90"}, audio, subtitle]}

    assert {:ok, [copied, full] = issued} = Negotiation.candidates(source)

    assert {copied.plan.mode, copied.plan.video_action, copied.plan.audio_action} ==
             {:audio_conversion, :copy, :aac}

    assert copied.plan.configuration.container == :fmp4
    assert copied.plan.configuration.video.codec_string == "hvc1.2.4.L120.90"
    assert copied.plan.configuration.audio.codec_string == "mp4a.40.2"
    assert full.plan.mode == :full_conversion

    {:ok, positive} = CapabilityReport.new(report(issued, :all), issued, "generation")
    assert {:ok, %{mode: :audio_conversion}} = Negotiation.select(source, issued, positive)

    {:ok, negative} = CapabilityReport.new(report(issued, full.id), issued, "generation")
    assert {:ok, %{mode: :full_conversion}} = Negotiation.select(source, issued, negative)
  end

  test "missing reports remain unknown and never silently choose direct or conversion" do
    source = source()
    {:ok, candidates} = Negotiation.candidates(source)

    {:ok, report} =
      CapabilityReport.new(
        %{"version" => 1, "generation" => "generation", "preference" => "auto", "results" => []},
        candidates,
        "generation"
      )

    assert {:error, :detection_unknown} = Negotiation.select(source, candidates, report)
  end

  test "closed report contract rejects forged, duplicated or oversized payloads" do
    {:ok, candidates} = Negotiation.candidates(source())
    good = report(candidates, :all)
    result = hd(good["results"])

    bad_results = [
      Map.put(result, "candidate_id", "unissued"),
      Map.put(result, "transport", "file:///tmp/x"),
      Map.put(result, "support", "probably"),
      Map.put(result, "smooth", true),
      Map.put(result, "power_efficient", "supported"),
      Map.put(result, "codec", "h264"),
      Map.put(result, "candidate_id", String.duplicate("a", 65))
    ]

    invalid =
      [
        Map.put(good, "version", 2),
        Map.put(good, "extra", "x"),
        Map.put(good, "generation", "stale"),
        Map.put(good, "preference", "fast"),
        Map.put(good, "results", [result, result]),
        Map.put(good, "results", List.duplicate(result, 7)),
        Map.put(good, "generation", String.duplicate("a", 8193))
      ] ++ Enum.map(bad_results, &Map.put(good, "results", [&1]))

    for report <- invalid do
      assert {:error, :invalid_report} = CapabilityReport.new(report, candidates, "generation")
    end

    original = Enum.find(candidates, &(&1.plan.mode == :direct))
    contradictory = %{result | "candidate_id" => original.id, "transport" => "hls_js"}

    assert {:error, :invalid_report} =
             CapabilityReport.new(
               Map.put(good, "results", [contradictory]),
               candidates,
               "generation"
             )
  end

  test "unchanged source bindings and chosen transport are retained in the plan" do
    source = source()
    {:ok, candidates} = Negotiation.candidates(source)
    remux = Enum.find(candidates, &(&1.plan.mode == :remux))
    raw = report(candidates, remux.id)

    results =
      Enum.map(
        raw["results"],
        &Map.put(&1, "transport", if(&1["transport"] == "file", do: "file", else: "native_hls"))
      )

    {:ok, observations} =
      CapabilityReport.new(%{raw | "results" => results}, candidates, "generation")

    assert {:ok, %{mode: :remux, transport: :native_hls}} =
             Negotiation.select(source, candidates, observations)

    assert {:error, :source_changed} =
             Negotiation.select(%{source | revision: 3}, candidates, observations)

    # Nothing was issued for the current source, as before audio selection.
    assert {:error, :source_changed} = Negotiation.select(source, [], observations)
  end

  test "client rejection cannot widen the output envelope to unsupported profiles or rates" do
    source = source()
    [video, audio] = source.tracks

    for changed <- [
          %{video | profile: "High 4:2:2", codec_string: "avc1.7A0029"},
          %{video | level: 50},
          %{video | width: 3840, height: 2160},
          %{video | frame_rate: "60/1"},
          %{video | bit_depth: 10, pixel_format: "yuv420p10le"}
        ] do
      {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      refute Enum.any?(candidates, &(&1.plan.video_action == :copy))
    end

    {:ok, candidates} = Negotiation.candidates(source)
    {:ok, observations} = CapabilityReport.new(report(candidates, nil), candidates, "generation")
    assert {:error, :unsupported} = Negotiation.select(source, candidates, observations)
    compatible = Map.put(report(candidates, "c0"), "preference", "compatible")
    {:ok, observations} = CapabilityReport.new(compatible, candidates, "generation")
    assert {:error, :unsupported} = Negotiation.select(source, candidates, observations)
  end

  test "unknown earlier video dispositions do not silently select a later video" do
    source = source()
    [video, audio] = source.tracks
    unknown = %{video | index: 0, attached_picture?: nil}

    assert {:error, :metadata_required} =
             Negotiation.candidates(%{source | tracks: [unknown, video, audio]})
  end

  test "unmapped subtitle facts do not prevent a controlled video and audio output" do
    source = source()
    subtitle = %TechnicalTrack{kind: :subtitle, index: nil, codec: "subrip"}
    {:ok, candidates} = Negotiation.candidates(%{source | tracks: [subtitle | source.tracks]})
    refute Enum.any?(candidates, &(&1.plan.mode == :direct))
    assert Enum.any?(candidates, &(&1.plan.mode == :remux))
  end

  test "declared non-SDR color facts are unsupported instead of missing" do
    source = source()
    [video, audio] = source.tracks

    for changed <- [
          %{video | color_primaries: "bt2020"},
          %{video | color_space: "bt2020nc"},
          %{video | color_space: "gbr"},
          %{video | color_transfer: "smpte2084"}
        ] do
      source = %{source | tracks: [changed, audio]}
      assert {:ok, [candidate]} = Negotiation.candidates(source)
      assert candidate.plan.mode == :direct
      {:ok, rejected} = CapabilityReport.new(report([candidate], nil), [candidate], "generation")

      assert {:error, :unsupported_conversion} =
               Negotiation.select(source, [candidate], rejected)
    end
  end

  test "undetectable browsers are reported before missing technical facts" do
    source = source()
    [video, audio] = source.tracks
    source = %{source | tracks: [%{video | profile: nil}, audio]}
    assert {:ok, [candidate]} = Negotiation.candidates(source)

    {:ok, unknown} =
      CapabilityReport.new(report([candidate], :unknown), [candidate], "generation")

    assert {:error, :detection_unknown} = Negotiation.select(source, [candidate], unknown)
  end

  test "ffprobe names for SD gamma transfers are SDR for copy and encoding" do
    source = source()
    [video, audio] = source.tracks

    for transfer <- ["bt470bg", "bt470m"] do
      changed = %{video | color_transfer: transfer, color_primaries: "bt470bg"}
      assert {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      modes = Enum.map(candidates, & &1.plan.mode)
      assert :remux in modes
      assert :full_conversion in modes
    end
  end

  test "high frame rates are encoded at an even integer divisor" do
    source = source()
    [video, audio] = source.tracks

    for {rate, expected} <- [
          {"50/1", 25.0},
          {"60000/1001", 60_000 / 1001 / 2},
          {"120/1", 30.0},
          {"48/1", 24.0},
          {"30000/1001", 30_000 / 1001},
          {"24/1", 24.0}
        ] do
      changed = %{video | frame_rate: rate}
      assert {:ok, candidates} = Negotiation.candidates(%{source | tracks: [changed, audio]})
      full = Enum.find(candidates, &(&1.plan.mode == :full_conversion))
      assert_in_delta full.plan.configuration.video.frame_rate, expected, 0.0001
    end
  end

  test "automatic preference skips candidates the browser predicts will stutter" do
    source = source()
    {:ok, candidates} = Negotiation.candidates(source)
    raw = report(candidates, :all)

    stutter = fn raw, ids ->
      Map.update!(raw, "results", fn results ->
        Enum.map(results, &if(&1["candidate_id"] in ids, do: %{&1 | "smooth" => "no"}, else: &1))
      end)
    end

    {:ok, observations} =
      CapabilityReport.new(stutter.(raw, ["c0", "c1"]), candidates, "generation")

    assert {:ok, %{mode: :audio_conversion}} =
             Negotiation.select(source, candidates, observations)

    all_ids = Enum.map(candidates, & &1.id)
    {:ok, observations} = CapabilityReport.new(stutter.(raw, all_ids), candidates, "generation")
    assert {:ok, %{mode: :direct}} = Negotiation.select(source, candidates, observations)
  end

  test "browser-verified HE-AAC and stereo MP3 are copied while other audio becomes AAC" do
    source = source()
    [video, audio] = source.tracks

    for {changed, copied?, codec_string} <- [
          {%{audio | profile: "HE-AAC"}, true, "mp4a.40.2"},
          {%{audio | profile: "HE-AACv2", codec_string: nil}, false, nil},
          {%{audio | codec: "mp3", codec_string: nil, profile: nil}, true, "mp4a.40.34"},
          {%{audio | codec: "mp3", codec_string: nil, profile: nil, sample_rate: 22_050}, false,
           nil},
          {%{audio | codec: "mp3", codec_string: nil, profile: nil, channels: 6}, false, nil},
          {%{audio | codec: "ac3", codec_string: nil, profile: nil}, false, nil}
        ] do
      assert {:ok, candidates} = Negotiation.candidates(%{source | tracks: [video, changed]})
      remux = Enum.find(candidates, &(&1.plan.mode == :remux))
      assert Enum.any?(candidates, &(&1.plan.mode == :full_conversion))

      if copied? do
        assert remux.plan.audio_action == :copy
        assert remux.plan.configuration.audio.codec_string == codec_string
      else
        refute remux
      end
    end
  end

  test "sources without a playable video track report no video" do
    source = source()
    [video, audio] = source.tracks
    assert {:error, :no_video} = Negotiation.candidates(%{source | tracks: [audio]})

    assert {:error, :no_video} =
             Negotiation.candidates(%{
               source
               | tracks: [%{video | attached_picture?: true}, audio]
             })
  end

  test "direct delivery only trusts container names reported by ffprobe" do
    source = source()
    assert {:ok, [%{plan: %{mode: :direct}} | _]} = Negotiation.candidates(source)

    for format <- ["mp4", "mov", "webm", "avi"] do
      assert {:ok, candidates} = Negotiation.candidates(%{source | format: format})
      refute Enum.any?(candidates, &(&1.plan.mode == :direct))
    end

    assert {:ok, [%{plan: %{mode: :direct, configuration: %{container: :matroska}}} | _]} =
             Negotiation.candidates(%{source | format: "matroska,webm"})
  end

  defp untagged_hevc_main10_source do
    %Source{
      revision: 1,
      format: "matroska,webm",
      tracks: [
        %TechnicalTrack{
          kind: :video,
          index: 0,
          codec: "hevc",
          profile: "Main 10",
          level: 120,
          width: 1920,
          height: 800,
          frame_rate: "24000/1001",
          pixel_format: "yuv420p10le",
          bit_depth: 10,
          attached_picture?: false,
          default?: true
        },
        %TechnicalTrack{
          kind: :audio,
          index: 1,
          codec: "ac3",
          channels: 6,
          sample_rate: 48_000,
          default?: true
        },
        %TechnicalTrack{kind: :subtitle, index: 2, codec: "subrip", default?: false}
      ]
    }
  end

  defp uhd_hdr_source do
    %Source{
      revision: 1,
      format: "matroska,webm",
      tracks: [
        %TechnicalTrack{
          kind: :video,
          index: 0,
          codec: "hevc",
          codec_string: "hvc1.2.4.L150.B0",
          profile: "Main 10",
          level: 150,
          width: 3840,
          height: 1740,
          frame_rate: "24000/1001",
          pixel_format: "yuv420p10le",
          bit_depth: 10,
          color_transfer: "smpte2084",
          color_primaries: "bt2020",
          color_space: "bt2020nc",
          attached_picture?: false,
          default?: true
        },
        %TechnicalTrack{
          kind: :audio,
          index: 1,
          codec: "eac3",
          channels: 6,
          sample_rate: 48_000,
          default?: true
        }
      ]
    }
  end

  defp uhd_hdr_av1_source do
    source = uhd_hdr_source()
    [video, audio] = source.tracks

    av1 = %{
      video
      | codec: "av1",
        codec_string: "av01.0.12M.10",
        profile: "Main",
        level: 12,
        height: 1600
    }

    %{source | tracks: [av1, %{audio | codec: "ac3"}]}
  end

  defp source do
    %Source{
      revision: 2,
      format: "mov,mp4,m4a,3gp,3g2,mj2",
      tracks: [
        %TechnicalTrack{
          kind: :video,
          index: 3,
          codec: "h264",
          codec_string: "avc1.42C029",
          profile: "Constrained Baseline",
          level: 41,
          width: 1920,
          height: 1080,
          frame_rate: "30/1",
          bit_rate: 8_000_000,
          pixel_format: "yuv420p",
          bit_depth: 8,
          color_transfer: "bt709",
          color_primaries: "bt709",
          color_space: "bt709",
          attached_picture?: false,
          default?: true
        },
        %TechnicalTrack{
          kind: :audio,
          index: 7,
          codec: "aac",
          codec_string: "mp4a.40.2",
          profile: "LC",
          channels: 2,
          sample_rate: 48_000,
          bit_rate: 128_000,
          default?: true
        }
      ]
    }
  end

  defp report(candidates, supported) do
    %{
      "version" => 1,
      "generation" => "generation",
      "preference" => "auto",
      "results" =>
        Enum.map(candidates, fn candidate ->
          %{
            "candidate_id" => candidate.id,
            "transport" => if(candidate.plan.mode == :direct, do: "file", else: "hls_js"),
            "support" =>
              cond do
                supported == :unknown -> "unknown"
                supported == :all or supported == candidate.id -> "supported"
                true -> "unsupported"
              end,
            "smooth" => "unknown"
          }
        end)
    }
  end
end
