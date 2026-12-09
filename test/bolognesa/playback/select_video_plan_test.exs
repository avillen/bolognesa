defmodule Bolognesa.Playback.SelectVideoPlanTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.SelectVideoPlan
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan

  defmodule Repository do
    @moduledoc false
    @behaviour Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository

    @impl true
    def fetch_video_source({:movie, 1}, 1), do: {:ok, source()}
    def fetch_video_source({:movie, 1}, 2), do: {:error, :missing}
    def fetch_video_source(_ref, _file_id), do: :not_found

    @impl true
    def fetch_track_source(_track_id, _file_id), do: :not_found

    def source do
      %Source{
        path: "/media",
        relative_path: "film.mp4",
        size_bytes: 8,
        modified_at: ~U[2026-01-01 00:00:00Z],
        revision: 1,
        format: "mov,mp4,m4a,3gp,3g2,mj2",
        duration_ms: 60_000,
        tracks: [
          %TechnicalTrack{
            kind: :video,
            codec: "h264",
            codec_string: "avc1.64002A",
            index: 0,
            default?: true,
            attached_picture?: false,
            width: 1280,
            height: 720,
            frame_rate: "24/1",
            profile: "High",
            level: 41,
            pixel_format: "yuv420p",
            bit_depth: 8
          },
          %TechnicalTrack{
            kind: :audio,
            codec: "aac",
            codec_string: "mp4a.40.2",
            index: 1,
            default?: true,
            channels: 2,
            sample_rate: 48_000,
            profile: "LC"
          }
        ]
      }
    end
  end

  @actor %AuthenticatedUser{id: 1, role: :admin}

  defp report(candidate_id) do
    %{
      "version" => 1,
      "generation" => "generation",
      "preference" => "auto",
      "results" => [
        %{"candidate_id" => candidate_id, "transport" => "file", "support" => "supported"}
      ]
    }
  end

  defp issued do
    {:ok, candidates} = Negotiation.candidates(Repository.source())
    candidates
  end

  defp select(actor, issued, raw, file_id \\ 1) do
    SelectVideoPlan.call(actor, {:movie, 1}, file_id, issued, raw, "generation", Repository)
  end

  test "a positive observation of an issued candidate selects its plan with the observed transport" do
    assert {:ok, %DeliveryPlan{mode: :direct, transport: :file}} =
             select(@actor, issued(), report("c0"))
  end

  test "the actor must be allowed to browse before a report is read" do
    assert {:error, :forbidden} = select(nil, issued(), report("c0"))
  end

  test "an unreadable report is rejected without choosing a plan" do
    assert {:error, :invalid_report} = select(@actor, issued(), %{"version" => 1})
    assert {:error, :invalid_report} = select(@actor, issued(), report("c9"))
  end

  test "candidates issued for a different source are stale" do
    stale = Enum.map(issued(), &%{&1 | plan: %{&1.plan | revision: 7}})
    assert {:error, :source_changed} = select(@actor, stale, report("c0"))
  end

  test "repository outcomes are reported as the use case's source errors" do
    assert {:error, :missing} = select(@actor, issued(), report("c0"), 2)
    assert {:error, :not_found} = select(@actor, issued(), report("c0"), 3)
    assert {:error, :not_found} = select(@actor, issued(), report("c0"), 0)
  end

  test "identifiers that fail their shape check never reach the repository" do
    fetch = fn -> flunk("the repository was consulted") end

    assert {:error, :not_found} = AuthorizeSource.call(@actor, false, fetch)
    assert {:error, :forbidden} = AuthorizeSource.call(nil, true, fetch)
  end
end
