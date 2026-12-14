defmodule JSONAPIPlug.Plug.Params do
  @moduledoc """
  Plug for parsing the JSON:API Document in requests

  It parses the `JSON:API` document in the request body to a `JSONAPIPlug.Document` struct,
  notmalizes it and stores params in the `Plug.Conn` private assigns for later use.
  """

  alias JSONAPIPlug.{Document, Normalizer, Resource}
  alias JSONAPIPlug.Document.ResourceObject
  alias JSONAPIPlug.Exceptions.InvalidDocument
  alias Plug.Conn

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Conn{body_params: %Conn.Unfetched{aspect: :body_params}}, _opts) do
    raise "Body unfetched when trying to parse JSON:API Document"
  end

  def call(
        %Conn{body_params: body_params, private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} =
          conn,
        _opts
      ) do
    params =
      body_params
      |> require_resource_object(conn.method)
      |> Document.deserialize()
      |> validate_resource(conn, jsonapi_plug.resource)
      |> Normalizer.denormalize(jsonapi_plug.resource, conn)

    Conn.put_private(conn, :jsonapi_plug, %{jsonapi_plug | params: params})
  end

  defp require_resource_object(%{"data" => data} = body, _method) when is_map(data), do: body

  defp require_resource_object(_body, method) when method in ["POST", "PATCH"] do
    raise InvalidDocument,
      message: "Document 'data' must be a single resource object",
      reference: "https://jsonapi.org/format/1.0/#document-top-level"
  end

  defp require_resource_object(body, _method), do: body

  defp validate_resource(
         %Document{data: %ResourceObject{id: id, type: type}} = document,
         %Conn{method: method, path_params: path_params},
         resource
       )
       when method in ["POST", "PATCH"] do
    route_id = Map.get(path_params, "id")

    cond do
      method == "PATCH" and is_nil(id) ->
        raise InvalidDocument,
          message: "Resource object must contain an 'id' for PATCH",
          reference: "https://jsonapi.org/format/1.0/#crud-updating"

      type != Resource.type(resource) or
          (method == "PATCH" and not is_nil(route_id) and id != route_id) ->
        raise InvalidDocument,
          status: :conflict,
          message: "Resource object does not match the endpoint's type or ID",
          reference:
            if(method == "POST",
              do: "https://jsonapi.org/format/1.0/#crud-creating-responses-409",
              else: "https://jsonapi.org/format/1.0/#crud-updating-responses-409"
            )

      true ->
        document
    end
  end

  defp validate_resource(document, _conn, _resource), do: document
end
