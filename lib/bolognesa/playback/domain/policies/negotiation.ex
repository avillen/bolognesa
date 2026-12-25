defmodule Bolognesa.Playback.Domain.Policies.Negotiation do
  @moduledoc "Choose the least expensive positively tested, source-safe delivery."
  alias Bolognesa.Playback.Domain.Policies.CopyPolicy
  alias Bolognesa.Playback.Domain.Policies.SdrPolicy
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack

  alias Bolognesa.Playback.Domain.ValueObjects.CapabilityReport
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Domain.ValueObjects.MediaConfiguration
  alias Bolognesa.Playback.Domain.ValueObjects.OutputProfile
  alias Bolognesa.Playback.Domain.ValueObjects.PlaybackCandidate

  @type error ::
          :metadata_required
          | :no_video
          | :unsupported_conversion
          | :unsupported
          | :detection_unknown
          | :source_changed

  @mp3_codec_string "mp4a.40.34"
  @max_output_frame_rate OutputProfile.max_frame_rate()
  # Codecs that are only copied into fMP4 HLS segments.
  @fmp4_codecs ~w(hevc av1)

  @doc """
  Builds the candidates for one audio track: the requested index when it names an
  audio track, otherwise the default-flagged track, otherwise the first by index.
  """
  @spec candidates(Source.t(), non_neg_integer() | nil) ::
          {:ok, [PlaybackCandidate.t()]} | {:error, :metadata_required | :no_video}
  def candidates(source, audio_index \\ nil) do
    with {:ok, _video, candidates} <- build(source, audio_index), do: {:ok, candidates}
  end

  @spec select(Source.t(), [PlaybackCandidate.t()], CapabilityReport.t()) ::
          {:ok, DeliveryPlan.t()} | {:error, error()}
  def select(source, issued, %CapabilityReport{} = report) do
    # Issued candidates share one audio track; rebuilding for it detects source changes.
    with [%PlaybackCandidate{plan: %DeliveryPlan{audio_index: audio_index}} | _] <- issued,
         {:ok, video, current} <- build(source, audio_index),
         true <- current == issued do
      supported = Enum.filter(issued, &supported?(&1, report))

      case preferred(supported, report) do
        nil ->
          rejection(video, report)

        candidate ->
          {:ok, %{candidate.plan | transport: Map.fetch!(report.results, candidate.id).transport}}
      end
    else
      _ -> {:error, :source_changed}
    end
  end

  @spec validate_plan(Source.t(), DeliveryPlan.t()) ::
          :ok | {:error, :source_changed | :unsupported}
  def validate_plan(%Source{revision: revision}, %DeliveryPlan{revision: expected})
      when revision != expected,
      do: {:error, :source_changed}

  def validate_plan(source, %DeliveryPlan{} = plan) do
    with {:ok, candidates} <- candidates(source, plan.audio_index),
         true <-
           Enum.any?(
             candidates,
             &(&1.plan == %{plan | transport: nil} and plan.transport in &1.transports)
           ) do
      :ok
    else
      _ -> {:error, :unsupported}
    end
  end

  defp build(%Source{revision: revision} = source, audio_index)
       when is_integer(revision) and revision > 0 do
    with {:ok, video, audio} <- selected_tracks(source.tracks, audio_index) do
      direct = direct_candidate(source, video, audio)
      transformed = transformed_candidates(source, video, audio)
      candidates = Enum.reject([direct | transformed], &is_nil/1)
      if candidates == [], do: {:error, :metadata_required}, else: {:ok, video, candidates}
    end
  end

  defp build(_source, _audio_index), do: {:error, :metadata_required}

  defp selected_tracks(tracks, audio_index) do
    media_tracks = Enum.filter(tracks, &(&1.kind in [:video, :audio]))

    if Enum.all?(media_tracks, &valid_index?/1) and unique_indexes?(media_tracks) and
         Enum.all?(media_tracks, &known_picture_disposition?/1) do
      sorted = Enum.sort_by(media_tracks, & &1.index)
      video = Enum.find(sorted, &(&1.kind == :video and &1.attached_picture? == false))
      audio = selected_audio(Enum.filter(sorted, &(&1.kind == :audio)), audio_index)
      if video, do: {:ok, video, audio}, else: {:error, :no_video}
    else
      {:error, :metadata_required}
    end
  end

  defp selected_audio(audios, index) do
    Enum.find(audios, &(&1.index == index)) || Enum.find(audios, &(&1.default? == true)) ||
      List.first(audios)
  end

  defp known_picture_disposition?(%TechnicalTrack{kind: :video, attached_picture?: value}),
    do: is_boolean(value)

  defp known_picture_disposition?(_), do: true

  defp valid_index?(%TechnicalTrack{index: index}), do: is_integer(index) and index in 0..65_535
  defp unique_indexes?(tracks), do: length(Enum.uniq_by(tracks, & &1.index)) == length(tracks)

  defp direct_candidate(source, video, audio) do
    with true <- unambiguous_defaults?(source.tracks, video, audio),
         {:ok, container, mime} <- original_container(source.format),
         true <-
           CopyPolicy.exact_codec?(video) and (is_nil(audio) or CopyPolicy.exact_codec?(audio)) do
      candidate(source, video, audio, %{
        id: "c0",
        mode: :direct,
        video_action: :original,
        audio_action: if(audio, do: :original, else: :absent),
        configuration: configuration(container, mime, video_config(video), audio_config(audio))
      })
    else
      _ -> nil
    end
  end

  defp unambiguous_defaults?(tracks, video, audio) do
    # Additional tracks may be selected by native players and are not covered by a single probe.
    selected = Enum.reject([video, audio], &is_nil/1)
    length(tracks) == length(selected) and Enum.all?(selected, &(&1.default? in [true, false]))
  end

  defp transformed_candidates(source, video, audio) do
    if complete_video?(video), do: build_transformed_candidates(source, video, audio), else: []
  end

  defp build_transformed_candidates(source, video, audio) do
    copy_video = CopyPolicy.video?(video)
    encode_video = SdrPolicy.safe?(video)
    has_audio = not is_nil(audio)
    copy_audio = not has_audio or CopyPolicy.audio?(audio)
    fmp4 = fmp4_copy?(copy_video, video)
    remux_audio = copy_audio and fmp4_audio?(fmp4, audio)
    copied = %{video: copied_video(video), audio: audio_config(audio)}
    encoded = %{video: encoded_video(video), audio: encoded_audio(audio)}
    copy_or_absent = if has_audio, do: :copy, else: :absent
    aac_or_absent = if has_audio, do: :aac, else: :absent

    [
      {copy_video and remux_audio, "c1", :remux, {:copy, copied}, {copy_or_absent, copied}},
      {copy_video and has_audio, "c2", :audio_conversion, {:copy, copied}, {:aac, encoded}},
      {encode_video and copy_audio, "c3", :video_conversion, {:h264, encoded},
       {copy_or_absent, copied}},
      {encode_video and has_audio, "c4", :full_conversion, {:h264, encoded},
       {aac_or_absent, encoded}}
    ]
    |> Enum.filter(&elem(&1, 0))
    |> Enum.map(fn {true, id, mode, {video_action, v}, {audio_action, a}} ->
      {container, mime} = output_container(fmp4, video_action)

      candidate(source, video, audio, %{
        id: id,
        mode: mode,
        video_action: video_action,
        audio_action: audio_action,
        configuration: configuration(container, mime, v.video, a.audio)
      })
    end)
  end

  # MP3 stays in MPEG-TS, where it is already verified; next to fMP4 video it becomes AAC.
  defp output_container(true, :copy), do: {:fmp4, "video/mp4"}
  defp output_container(_fmp4, _video_action), do: {:mpegts, "video/mp2t"}

  defp fmp4_copy?(copy_video, %TechnicalTrack{codec: codec}),
    do: copy_video and codec in @fmp4_codecs

  defp fmp4_audio?(true, %TechnicalTrack{codec: "mp3"}), do: false
  defp fmp4_audio?(_fmp4, _audio), do: true

  defp candidate(source, video, audio, option) do
    %PlaybackCandidate{
      id: option.id,
      transports: if(option.mode == :direct, do: [:file], else: [:hls_js, :native_hls]),
      plan: %DeliveryPlan{
        revision: source.revision,
        video_index: video.index,
        audio_index: if(audio, do: audio.index),
        mode: option.mode,
        video_action: option.video_action,
        audio_action: option.audio_action,
        configuration: option.configuration
      }
    }
  end

  defp configuration(container, mime, video, audio),
    do: %MediaConfiguration{container: container, mime: mime, video: video, audio: audio}

  # Container names as reported by ffprobe's format_name.
  defp original_container("mov,mp4,m4a,3gp,3g2,mj2"), do: {:ok, :mp4, "video/mp4"}
  defp original_container("matroska,webm"), do: {:ok, :matroska, "video/x-matroska"}
  defp original_container(_), do: :error

  defp complete_video?(video),
    do:
      is_integer(video.width) and video.width > 0 and is_integer(video.height) and
        video.height > 0 and is_number(TechnicalTrack.frame_rate(video))

  defp video_config(video),
    do: %{
      codec_string: video.codec_string,
      width: video.width,
      height: video.height,
      frame_rate: TechnicalTrack.frame_rate(video),
      bit_rate: video.bit_rate
    }

  # Copied HEVC is written as hvc1 (parameter sets in the init segment), which Safari requires.
  defp copied_video(%TechnicalTrack{codec: "hevc", codec_string: "hev1." <> rest} = video),
    do: %{video_config(video) | codec_string: "hvc1." <> rest}

  defp copied_video(video), do: video_config(video)

  defp audio_config(nil), do: nil

  defp audio_config(audio),
    do: %{
      codec_string: audio_codec_string(audio),
      sample_rate: audio.sample_rate,
      channels: audio.channels,
      bit_rate: audio.bit_rate
    }

  defp audio_codec_string(%TechnicalTrack{codec: "mp3"}), do: @mp3_codec_string
  defp audio_codec_string(audio), do: audio.codec_string

  defp encoded_audio(nil), do: nil

  defp encoded_audio(_), do: OutputProfile.audio()

  defp encoded_video(video) do
    scale =
      min(
        1.0,
        min(OutputProfile.max_width() / video.width, OutputProfile.max_height() / video.height)
      )

    %{
      codec_string: OutputProfile.video_codec_string(),
      width: max(2, trunc(video.width * scale / 2) * 2),
      height: max(2, trunc(video.height * scale / 2) * 2),
      frame_rate: output_frame_rate(TechnicalTrack.frame_rate(video)),
      bit_rate: OutputProfile.video_bit_rate()
    }
  end

  # Dropping frames by an integer divisor keeps motion even (50 -> 25, 59.94 -> 29.97).
  defp output_frame_rate(rate) when rate <= @max_output_frame_rate, do: rate / 1

  defp output_frame_rate(rate),
    do: rate / Float.ceil(rate / @max_output_frame_rate)

  defp supported?(candidate, report),
    do: match?(%{support: :supported}, Map.get(report.results, candidate.id))

  # Candidates are ordered by server cost; a browser that predicts stutter yields to the next.
  defp preferred(candidates, %CapabilityReport{preference: :auto} = report),
    do: Enum.find(candidates, &(not stutters?(&1, report))) || List.first(candidates)

  # Compatible recovery replaces a failed delivery, so it never falls back to another envelope.
  defp preferred(candidates, %CapabilityReport{preference: :compatible}),
    do:
      Enum.find(
        candidates,
        &(&1.plan.video_action == :h264 and &1.plan.audio_action in [:aac, :absent])
      )

  defp stutters?(candidate, report),
    do: match?(%{smooth: :no}, Map.get(report.results, candidate.id))

  defp rejection(video, report) do
    cond do
      # Declared HDR, BT.2020 or RGB facts are known; they are unsupported, not missing.
      not SdrPolicy.sdr_facts?(video) ->
        {:error, :unsupported_conversion}

      Enum.all?(report.results, fn {_id, result} -> result.support == :unknown end) ->
        {:error, :detection_unknown}

      not SdrPolicy.safe?(video) or not complete_video?(video) ->
        {:error, :metadata_required}

      true ->
        {:error, :unsupported}
    end
  end
end
