defmodule BolognesaWeb.MediaDelivery do
  alias Plug.Conn, as: PlugConn
  @moduledoc "Authorized-source byte responses using one validated file descriptor."
  import Plug.Conn
  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Playback
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ValueObjects.ByteRange
  alias Bolognesa.Playback.Infrastructure.LocalMediaFile
  alias BolognesaWeb.Params

  @type error ::
          :forbidden
          | :not_found
          | :missing
          | :unavailable
          | :unsupported
          | :invalid_range
          | :unsatisfiable
          | LocalMediaFile.failure()
  @chunk_size 65_536

  @doc "Carry only resource kind and a parsed file reference into delivery diagnostics."
  @spec with_resource(PlugConn.t(), :movie | :episode | :music, String.t() | pos_integer()) ::
          PlugConn.t()
  def with_resource(conn, resource_type, file_id) do
    put_private(conn, :media_observation, %{
      resource_type: resource_type,
      file_id: safe_id(file_id)
    })
  end

  @doc "Streams the source; with `download?` the file is offered as an attachment named after the original."
  @spec serve(PlugConn.t(), Source.t(), String.t(), boolean()) :: PlugConn.t()
  def serve(conn, source, mime_type, download? \\ false) do
    case Playback.open_source(source) do
      {:ok, opened} ->
        try do
          serve_opened(conn, opened, mime_type, disposition(download?, source.relative_path))
        after
          :file.close(opened.device)
        end

      {:error, reason} ->
        reject(conn, reason, :source_validation)
    end
  end

  defp serve_opened(conn, %{device: device, size: size}, mime_type, disposition) do
    case requested_range(conn) do
      {:ok, range} -> send_range(conn, device, size, mime_type, range, disposition)
      {:error, :invalid} -> reject(conn, :invalid_range, :range)
    end
  end

  @doc "`content-disposition` value offering a download as `name`."
  @spec attachment(String.t()) :: String.t()
  # RFC 6266: a quoted ASCII fallback plus the exact UTF-8 name (RFC 5987).
  def attachment(name) do
    fallback = String.replace(name, ~r/[^\x20-\x7E]|["\\%]/u, "_")
    encoded = URI.encode(name, &URI.char_unreserved?/1)

    ~s(attachment; filename="#{fallback}"; filename*=UTF-8''#{encoded})
  end

  defp disposition(false, _path), do: nil

  defp disposition(true, path), do: path |> Path.basename() |> attachment()

  defp requested_range(conn) do
    case get_req_header(conn, "range") do
      [] -> {:ok, nil}
      [range] -> {:ok, range}
      _ -> {:error, :invalid}
    end
  end

  defp send_range(conn, device, size, mime_type, range, disposition) do
    case ByteRange.parse(range, size) do
      {:ok, {offset, length, status}} ->
        conn =
          conn
          |> put_resp_header("cache-control", "private, no-store")
          |> put_resp_header("accept-ranges", "bytes")
          |> put_resp_header("content-type", mime_type)
          |> put_disposition(disposition)
          |> maybe_content_range(status, offset, length, size)

        send_opened(conn, status, device, offset, length)

      {:error, :invalid} ->
        reject(conn, :invalid_range, :range)

      {:error, :unsatisfiable} ->
        conn
        |> put_resp_header("content-range", "bytes */#{size}")
        |> reject(:unsatisfiable, :range)
    end
  end

  defp put_disposition(conn, nil), do: conn
  defp put_disposition(conn, value), do: put_resp_header(conn, "content-disposition", value)

  defp maybe_content_range(conn, 206, offset, length, size) do
    put_resp_header(conn, "content-range", "bytes #{offset}-#{offset + length - 1}/#{size}")
  end

  defp maybe_content_range(conn, _, _, _, _), do: conn

  @doc """
  Responds with `status`, `content-length` and `length` bytes of an opened file from `offset`
  in bounded chunks; a HEAD request gets no body. Failures are reported as in `stream_bytes/6`.
  """
  @spec send_opened(
          PlugConn.t(),
          non_neg_integer(),
          IO.device(),
          non_neg_integer(),
          non_neg_integer()
        ) :: PlugConn.t()
  def send_opened(conn, status, device, offset, length) do
    conn = put_resp_header(conn, "content-length", Integer.to_string(length))

    if conn.private[:original_method] == "HEAD" do
      send_resp(conn, status, "")
    else
      conn |> send_chunked(status) |> stream_range(device, offset, length)
    end
  end

  defp stream_range(conn, device, offset, length) do
    case stream_bytes(conn, device, offset, length, nil, fn _bytes, acc -> acc end) do
      {:ok, conn, _} -> conn
      {:error, _stage, conn} -> conn
    end
  end

  @doc """
  Sends `length` bytes of an opened source from `offset` in bounded chunks, folding each sent
  chunk into `acc`. Failures are already reported; `:read` leaves the response short.
  """
  @spec stream_bytes(
          PlugConn.t(),
          IO.device(),
          non_neg_integer(),
          non_neg_integer(),
          acc,
          (binary(), acc -> acc)
        ) :: {:ok, PlugConn.t(), acc} | {:error, :read | :chunk, PlugConn.t()}
        when acc: var
  def stream_bytes(conn, _device, _offset, 0, acc, _fun), do: {:ok, conn, acc}

  def stream_bytes(conn, device, offset, remaining, acc, fun) do
    case :file.pread(device, offset, min(@chunk_size, remaining)) do
      {:ok, bytes} when byte_size(bytes) > 0 ->
        size = byte_size(bytes)

        with {:ok, conn} <- send_bytes(conn, bytes) do
          stream_bytes(conn, device, offset + size, remaining - size, fun.(bytes, acc), fun)
        end

      _ ->
        observe_failure(conn, :read, :read_failed, conn.status)
        {:error, :read, conn}
    end
  end

  @doc "Sends one chunk of a delivery, reporting a failed send."
  @spec send_bytes(PlugConn.t(), iodata()) :: {:ok, PlugConn.t()} | {:error, :chunk, PlugConn.t()}
  def send_bytes(conn, bytes) do
    case chunk(conn, bytes) do
      {:ok, conn} ->
        {:ok, conn}

      {:error, reason} ->
        observe_failure(conn, :chunk, send_failure(reason), conn.status)
        {:error, :chunk, conn}
    end
  end

  @spec error_response(PlugConn.t(), error()) :: PlugConn.t()
  def error_response(conn, reason), do: reject(conn, reason, :selection)

  defp reject(conn, reason, stage) do
    status =
      case reason do
        :forbidden -> 403
        :unavailable -> 503
        :source_inaccessible -> 503
        :source_changed -> 409
        :invalid_range -> 400
        :unsatisfiable -> 416
        :unsupported -> 415
        _ -> 404
      end

    observe_failure(conn, stage, reason, status)

    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> send_resp(status, "")
  end

  @doc "Reports a delivery that failed with `status` already decided."
  @spec observe_failure(PlugConn.t(), atom(), atom(), non_neg_integer()) :: :ok
  def observe_failure(conn, stage, reason, status) do
    metadata =
      conn.private
      |> Map.get(:media_observation, %{})
      |> Map.merge(%{failure_stage: stage, reason: reason, status: status})

    Events.emit(:playback, :delivery, :failed, metadata)
  end

  defp send_failure(:closed), do: :client_closed
  defp send_failure(:timeout), do: :timeout
  defp send_failure(_reason), do: :send_failed

  defp safe_id(id) when is_integer(id) and id > 0, do: id

  defp safe_id(value), do: Params.positive_integer(value)
end
