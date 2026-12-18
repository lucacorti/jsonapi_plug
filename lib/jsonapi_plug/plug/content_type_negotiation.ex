defmodule JSONAPIPlug.Plug.ContentTypeNegotiation do
  @moduledoc """
  Provides content type negotiation by validating the `content-type` and `accept` headers.

  The proper jsonapi.org content type is `application/vnd.api+json` as per
  [the specification](http://jsonapi.org/format/#content-negotiation-servers).
  """

  alias JSONAPIPlug.{Document.ErrorObject, Exceptions.InvalidRequest}
  alias Plug.Conn

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Conn{method: method} = conn, _opts) when method in ["DELETE", "GET", "HEAD"],
    do: conn

  def call(conn, _opts) do
    conn |> validate("content_type") |> validate("accept")
  end

  defp validate(conn, "content_type") do
    if validate_header(conn, "content-type") do
      conn
    else
      title =
        "The 'content-type' request header must contain the JSON:API mime type (#{JSONAPIPlug.mime_type()})"

      detail = "https://jsonapi.org/format/#content-negotiation."

      raise InvalidRequest,
        status: :usupported_media_type,
        title: title,
        detail: detail,
        errors: [
          %ErrorObject{
            title: title,
            detail: detail,
            source: %ErrorObject.Source{header: "content-type"}
          }
        ]
    end
  end

  defp validate(conn, "accept") do
    if validate_header(conn, "accept") do
      conn
    else
      title =
        "The 'accept' request header must contain the JSON:API mime type (#{JSONAPIPlug.mime_type()})"

      detail = "https://jsonapi.org/format/#content-negotiation."

      raise InvalidRequest,
        status: :unsupported_media_type,
        title: title,
        detail: detail,
        errors: [
          %ErrorObject{
            title: title,
            detail: detail,
            source: %ErrorObject.Source{header: "accept"}
          }
        ]
    end
  end

  defp validate_header(conn, header) do
    conn
    |> Conn.get_req_header(header)
    |> List.first(JSONAPIPlug.mime_type())
    |> String.split(",", trim: true)
    |> Enum.member?(JSONAPIPlug.mime_type())
  end
end
