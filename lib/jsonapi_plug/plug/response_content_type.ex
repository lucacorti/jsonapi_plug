defmodule JSONAPIPlug.Plug.ResponseContentType do
  @moduledoc """
  Plug for setting the response content type

  Registers a before send function that sets the `JSON:API` content type and preserves any
  explicitly chosen non-JSON:API content type.

  The response `Content-Type` includes the negotiated extensions and profiles. An API that
  supports negotiation also sends `Vary: Accept`.
  """

  alias Plug.Conn

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    Conn.register_before_send(conn, &set_response_headers/1)
  end

  defp set_response_headers(conn) do
    conn
    |> set_content_type(Conn.get_resp_header(conn, "content-type"))
    |> set_vary()
  end

  defp set_content_type(conn, []) do
    Conn.put_resp_content_type(conn, build_content_type(conn), nil)
  end

  defp set_content_type(conn, [content_type | _]) do
    case Conn.Utils.media_type(content_type) do
      {:ok, "application", "vnd.api+json", _} -> set_content_type(conn, [])
      _ -> conn
    end
  end

  defp set_vary(conn) do
    extensions = api_config(conn, :extensions)
    profiles = api_config(conn, :profiles)

    if extensions != [] or profiles != [] do
      Conn.prepend_resp_headers(conn, [{"vary", "Accept"}])
    else
      conn
    end
  end

  defp build_content_type(conn) do
    {extensions, profiles} = conn.private[:jsonapi_representation] || {[], []}

    params =
      []
      |> add_param("ext", extensions)
      |> add_param("profile", profiles)

    case params do
      [] -> JSONAPIPlug.mime_type()
      _ -> "#{JSONAPIPlug.mime_type()}; #{Enum.join(params, "; ")}"
    end
  end

  defp add_param(params, _name, []), do: params

  defp add_param(params, name, uris) do
    params ++ ["#{name}=\"#{Enum.join(uris, " ")}\""]
  end

  defp api_config(conn, key) do
    case conn.private do
      %{jsonapi_plug: %JSONAPIPlug{config: config}} when not is_nil(config) ->
        config[key] || []

      _ ->
        []
    end
  end
end
