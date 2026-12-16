defmodule BolognesaWeb.Router do
  alias BolognesaWeb.Locale
  use BolognesaWeb, :router
  import BolognesaWeb.UserAuth
  import Phoenix.LiveDashboard.Router
  import BolognesaWeb.Locale

  pipeline :browser do
    plug :accepts, ["html", "json"]
    plug :fetch_session
    plug :fetch_browser_locale
    plug :fetch_live_flash
    plug :put_root_layout, html: {BolognesaWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope
    plug :apply_user_locale
  end

  pipeline :authenticated do
    plug :require_authenticated_user
  end

  pipeline :admin do
    plug :require_admin_user
  end

  pipeline :media do
    plug :fetch_session
    plug :put_secure_browser_headers
    plug :fetch_current_scope
    plug :require_authenticated_media
  end

  scope "/", BolognesaWeb do
    pipe_through :browser

    post "/login", SessionController, :create
    post "/login/pair", SessionController, :pair
    post "/music/playback/track", MusicPlaybackController, :track
    post "/music/playback/activity", MusicPlaybackController, :activity
    post "/music/playback/album", MusicPlaybackController, :album

    live_session :public_access, on_mount: [{Locale, :default}] do
      live "/setup", Setup.Live, :new
      live "/login", Login.Live, :new
    end
  end

  scope "/", BolognesaWeb do
    pipe_through [:browser, :authenticated]

    delete "/logout", SessionController, :delete

    live_session :authenticated,
      on_mount: [
        {BolognesaWeb.UserAuth, :require_authenticated},
        {Locale, :default},
        {BolognesaWeb.LibraryNavigation, :default}
      ] do
      live "/", Home.Live, :index
      live "/libraries", Library.Index.Live, :index
      live "/music", Music.Index.Live, :index
      live "/movies", Movie.Index.Live, :index
      live "/movies/review", Movie.Review.Live, :index
      live "/series", Series.Index.Live, :index
      live "/series/review", Series.Review.Live, :index
      live "/series/seasons/:id", Series.Season.Live, :show
      live "/series/:id", Series.Show.Live, :show
      live "/episodes/:id", Series.Episode.Live, :show
      live "/movies/:id", Movie.Show.Live, :show
      live "/profile", Profile.Live, :index
      live "/users", Users.Live, :index
      live "/about", About.Live, :index
      live "/pair/:code", Pair.Live, :show
    end
  end

  scope "/", BolognesaWeb do
    pipe_through :media

    get "/music/tracks/:track_id/media/:file_id", MediaController, :track

    get "/music/albums/:album_id/download", MusicPlaybackController, :download

    get "/episodes/:episode_id/media/:file_id", MediaController, :episode

    get "/episodes/:episode_id/media/:file_id/subtitles/:stream_index",
        MediaController,
        :episode_subtitles

    get "/episodes/:episode_id/media/:file_id/hls/:session_id/index.m3u8",
        TranscodeController,
        :manifest

    get "/episodes/:episode_id/media/:file_id/hls/:session_id/:segment",
        TranscodeController,
        :segment

    get "/movies/:movie_id/media/:file_id", MediaController, :show

    get "/movies/:movie_id/media/:file_id/subtitles/:stream_index",
        MediaController,
        :subtitles

    get "/movies/:movie_id/media/:file_id/hls/:session_id/index.m3u8",
        TranscodeController,
        :manifest

    get "/movies/:movie_id/media/:file_id/hls/:session_id/:segment", TranscodeController, :segment
  end

  scope "/dev" do
    pipe_through [:browser, :authenticated, :admin]

    live_dashboard "/dashboard",
      metrics: BolognesaWeb.Telemetry,
      on_mount: [{BolognesaWeb.UserAuth, :require_admin}]
  end
end
