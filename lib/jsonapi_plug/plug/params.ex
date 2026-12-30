defmodule JSONAPIPlug.Plug.Params do
  @moduledoc """
  Plug for parsing the JSON:API Document in requests

  It parses the `JSON:API` document in the request body to a `JSONAPIPlug.Document` struct,
  notmalizes it and stores params in the `Plug.Conn` private assigns for later use.
  """

  alias JSONAPIPlug.{Document, Exceptions.InvalidDocument, Normalizer, Resource}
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
    validate_resource_request(conn, body_params, jsonapi_plug)

    params =
      body_params
      |> Document.deserialize()
      |> Normalizer.denormalize(jsonapi_plug.resource, conn)

    Conn.put_private(conn, :jsonapi_plug, %{jsonapi_plug | params: params})
  end

  defp validate_resource_request(%Conn{method: method} = conn, body, jsonapi)
       when method in ["POST", "PATCH"] do
    with %{"data" => %{"type" => type} = data} when is_binary(type) and type != "" <- body,
         true <- valid_id?(data, method) do
      if type != Resource.type(jsonapi.resource) or
           (method == "PATCH" and id_mismatch?(conn, jsonapi.base_url, data["id"])) do
        invalid_request("The resource type or ID does not match the endpoint", :conflict)
      end

      if method == "POST" and is_map_key(data, "id") and not jsonapi.config[:client_generated_ids] do
        invalid_request("This endpoint does not accept client-generated IDs", :forbidden)
      end

      validate_relationships(data)
      if is_list(body["included"]), do: Enum.each(body["included"], &validate_relationships/1)
    else
      _ ->
        invalid_request(
          "The request requires a single resource object with a type and, for PATCH, an ID"
        )
    end
  end

  defp validate_resource_request(_conn, _body, _jsonapi), do: :ok

  defp valid_id?(%{"id" => id}, _method), do: is_binary(id) and id != ""
  defp valid_id?(_data, method), do: method == "POST"

  defp id_mismatch?(conn, base_url, id) do
    route_id = Map.get(conn.path_params, "id") || id_from_path(conn.request_path, base_url)
    not is_nil(route_id) and route_id != id
  end

  defp id_from_path(request_path, base_url) do
    prefix = String.trim_trailing(URI.parse(base_url).path || "", "/") <> "/"

    with true <- String.starts_with?(request_path, prefix),
         [id] <-
           request_path |> String.replace_prefix(prefix, "") |> String.split("/", trim: true) do
      URI.decode(id)
    else
      _ -> nil
    end
  end

  defp validate_relationships(%{"relationships" => relationships}) when is_map(relationships) do
    Enum.each(relationships, fn
      {"@" <> _, _value} ->
        :ok

      {_name, %{"data" => nil}} ->
        :ok

      {_name, %{"data" => linkage}} when is_map(linkage) ->
        validate_identifier(linkage)

      {_name, %{"data" => linkage}} when is_list(linkage) ->
        Enum.each(linkage, &validate_identifier/1)

      {_name, _value} ->
        invalid_request("Each relationship in a resource write requires a data member")
    end)
  end

  defp validate_relationships(_data), do: :ok

  defp validate_identifier(%{"type" => type} = identifier) when is_binary(type) and type != "" do
    id = Map.get(identifier, "id", identifier["lid"])

    unless is_binary(id) and id != "",
      do: invalid_request("Relationship linkage requires a string ID or lid")
  end

  defp validate_identifier(_identifier),
    do: invalid_request("Relationship linkage requires a resource identifier")

  defp invalid_request(message, status \\ :bad_request) do
    raise InvalidDocument,
      message: message,
      status: status,
      reference: "https://jsonapi.org/format/#crud"
  end
end
