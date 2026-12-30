defmodule JSONAPIPlug.Normalizer do
  @moduledoc """
  Transforms user data to and from a `JSON:API` Document.

  The default implementation transforms `JSON:API` documents in requests to an ecto
  friendly format and expects `Ecto.Schema` instances when rendering data in responses.
  The data it produces is stored under the `:params` key of the `JSONAPIPlug` struct
  that will be stored in the `Plug.Conn` private assign `:jsonapi_plug`.

  You can customize normalization to convert your application data to and from
  the `JSONAPIPlug.Document` data structure by providing an implementation of
  the `JSONAPIPlug.Normalizer` behaviour.

  ```elixir
  defmodule MyApp.API.Normalizer
    ...

    @behaviour JSONAPIPlug.Normalizer

    ...
  end
  ```

  and by configuring it in your api configuration:

  ```elixir
  config :my_app, MyApp.API, normalizer: MyApp.API.Normalizer
  ```

  You can return an error during parsing by raising `JSONAPIPlug.Exceptions.InvalidDocument` at
  any point in your normalizer code.
  """

  alias JSONAPIPlug.{
    Document,
    Document.JSONAPIObject,
    Document.RelationshipObject,
    Document.ResourceIdentifierObject,
    Document.ResourceObject,
    Exceptions.InvalidDocument,
    Resource,
    Resource.Attribute,
    Resource.Links,
    Resource.Meta
  }

  alias Plug.Conn

  @type t :: module()
  @type params :: term()
  @type value :: term()

  @callback resource_params :: params() | no_return()
  @callback denormalize_attribute(
              params(),
              Resource.field_name(),
              term()
            ) ::
              params() | no_return()
  @callback denormalize_relationship(
              params(),
              RelationshipObject.t(),
              Resource.field_name(),
              term()
            ) ::
              params() | no_return()

  @doc "Transforms a JSON:API Document user data"
  @spec denormalize(Document.t(), Resource.t(), Conn.t()) :: Conn.params() | no_return()
  def denormalize(%Document{data: nil}, _resource, _conn), do: %{}

  def denormalize(%Document{data: resource_objects} = document, resource, conn)
      when is_list(resource_objects),
      do: Enum.map(resource_objects, &denormalize_resource(document, &1, resource, conn))

  def denormalize(
        %Document{data: %ResourceObject{} = resource_object} = document,
        resource,
        conn
      ),
      do: denormalize_resource(document, resource_object, resource, conn)

  defp denormalize_resource(
         document,
         %ResourceObject{} = resource_object,
         resource,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn
       ) do
    jsonapi_plug.config[:normalizer].resource_params()
    |> denormalize_id(resource_object, resource, conn)
    |> denormalize_attributes(resource_object, resource, conn)
    |> denormalize_relationships(resource_object, document, resource, conn)
  end

  defp denormalize_id(
         params,
         %ResourceObject{} = resource_object,
         resource,
         %Conn{method: "PATCH", private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}}
       ) do
    jsonapi_plug.config[:normalizer].denormalize_attribute(
      params,
      Resource.id_attribute(resource),
      resource_object.id
    )
  end

  defp denormalize_id(
         params,
         %ResourceObject{} = resource_object,
         resource,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}}
       ) do
    case {jsonapi_plug.config[:client_generated_ids], resource_object.id} do
      {true, nil} ->
        raise InvalidDocument,
          message: "Resource ID not received in request and API requires Client-Generated IDs",
          reference: "https://jsonapi.org/format/#crud-creating-client-ids"

      {true, id} ->
        jsonapi_plug.config[:normalizer].denormalize_attribute(
          params,
          Resource.id_attribute(resource),
          id
        )

      {false, nil} ->
        params

      {false, _id} ->
        raise InvalidDocument,
          message: "Resource ID received in request and API forbids Client-Generated IDs",
          status: :forbidden,
          reference: "https://jsonapi.org/format/#crud-creating-client-ids"
    end
  end

  defp denormalize_attributes(params, %ResourceObject{} = resource_object, resource, conn) do
    Enum.reduce(Resource.attributes(resource), params, fn attribute, params ->
      denormalize_attribute(
        params,
        resource_object,
        resource,
        attribute,
        conn
      )
    end)
  end

  defp denormalize_attribute(
         params,
         resource_object,
         resource,
         attribute,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn
       ) do
    case Resource.field_option(resource, attribute, :deserialize) do
      false ->
        params

      _deserialize ->
        case Map.fetch(
               resource_object.attributes,
               Resource.recase_field(resource, attribute, jsonapi_plug.config[:case])
             ) do
          {:ok, value} ->
            jsonapi_plug.config[:normalizer].denormalize_attribute(
              params,
              Resource.field_option(resource, attribute, :name) || attribute,
              Attribute.deserialize(resource, attribute, value, conn)
            )

          :error ->
            params
        end
    end
  end

  defp denormalize_relationships(
         params,
         %ResourceObject{} = resource_object,
         %Document{} = document,
         resource,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn
       ) do
    Enum.reduce(Resource.relationships(resource), params, fn relationship, params ->
      key = to_string(Resource.field_option(resource, relationship, :name) || relationship)
      name = Resource.recase_field(resource, relationship, jsonapi_plug.config[:case])
      related_resource = struct(Resource.field_option(resource, relationship, :resource))

      case {
        Resource.field_option(resource, relationship, :many),
        resource_object.relationships[name]
      } do
        {_many?, nil} ->
          params

        {false, %RelationshipObject{data: nil} = relationship_object} ->
          jsonapi_plug.config[:normalizer].denormalize_relationship(
            params,
            relationship_object,
            key,
            nil
          )

        {true, %RelationshipObject{data: resource_identifier_object} = relationship_object}
        when is_list(resource_identifier_object) ->
          value =
            Enum.map(
              resource_identifier_object,
              &denormalize_relationship(document, &1, related_resource, conn)
            )

          jsonapi_plug.config[:normalizer].denormalize_relationship(
            params,
            relationship_object,
            key,
            value
          )

        {true, %RelationshipObject{data: nil}} ->
          raise InvalidDocument,
            message: "Null of resources for many relationship during normalization",
            reference: nil

        {true, _related_data} ->
          raise InvalidDocument,
            message: "Single resource for many relationship during normalization",
            reference: nil

        {false, %RelationshipObject{data: data}} when is_list(data) ->
          raise InvalidDocument,
            message: "List of resources for one-to-one relationship during normalization",
            reference: nil

        {false, %RelationshipObject{data: resource_identifier_object} = relationship_object} ->
          value =
            denormalize_relationship(document, resource_identifier_object, related_resource, conn)

          jsonapi_plug.config[:normalizer].denormalize_relationship(
            params,
            relationship_object,
            key,
            value
          )
      end
    end)
  end

  defp denormalize_relationship(
         document,
         %ResourceIdentifierObject{} = resource_identifier_object,
         related_resource,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn
       ) do
    Enum.find_value(
      document.included || [],
      jsonapi_plug.config[:normalizer].denormalize_attribute(
        %{},
        Resource.id_attribute(related_resource),
        resource_identifier_object.id
      ),
      &maybe_denormalize_relationship(
        document,
        resource_identifier_object,
        &1,
        related_resource,
        conn
      )
    )
  end

  defp maybe_denormalize_relationship(
         document,
         %ResourceIdentifierObject{id: id, lid: lid, type: type},
         resource_object,
         related_resource,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{}}} = conn
       ) do
    case resource_object do
      %ResourceObject{id: ^id, type: ^type}
      when not is_nil(id) ->
        denormalize_resource(document, resource_object, related_resource, conn)

      %ResourceObject{lid: ^lid, type: ^type}
      when not is_nil(lid) ->
        denormalize_resource(document, resource_object, related_resource, conn)

      _other ->
        nil
    end
  end

  @doc "Transforms user data into a JSON:API Document"
  @spec normalize(
          Conn.t(),
          Resource.t() | [Resource.t()] | nil,
          Document.links() | nil,
          Document.meta() | nil,
          Resource.options()
        ) ::
          Document.t() | no_return()
  def normalize(
        %Conn{private: %{jsonapi_plug: %JSONAPIPlug{}}} = conn,
        resource_or_resources,
        links,
        meta,
        options
      ) do
    data = normalize_data(conn, resource_or_resources, options)
    included = normalize_included(%{}, conn, resource_or_resources, options)
    {data, remaining} = merge_primary_resources(data, included)

    %Document{
      jsonapi: normalize_jsonapi(conn),
      meta: meta,
      data: data,
      data_present?: true,
      links: normalize_links(conn, resource_or_resources, links || %{}, options),
      included: Map.values(remaining)
    }
  end

  defp merge_primary_resources(data, included) when map_size(included) == 0,
    do: {data, included}

  defp merge_primary_resources(data, included) when is_list(data),
    do: Enum.map_reduce(data, included, &merge_primary_resources/2)

  defp merge_primary_resources(nil, included), do: {nil, included}

  defp merge_primary_resources(resource, included) do
    case Map.pop(included, resource_key(resource)) do
      {nil, included} -> {resource, included}
      {related, included} -> {merge_resource_objects(resource, related), included}
    end
  end

  defp resource_key(%ResourceObject{} = resource),
    do: {resource.type, resource.id || resource.lid}

  defp put_included(included, %ResourceObject{} = resource_object) do
    Map.update(
      included,
      resource_key(resource_object),
      resource_object,
      &merge_resource_objects(&1, resource_object)
    )
  end

  defp merge_resource_objects(%ResourceObject{} = base, %ResourceObject{} = incoming) do
    %ResourceObject{
      base
      | relationships: merge_relationships(base.relationships, incoming.relationships)
    }
  end

  defp merge_relationships(base, incoming) do
    Map.merge(base || %{}, incoming || %{}, fn _name, base_relationship, incoming_relationship ->
      merge_relationship(base_relationship, incoming_relationship)
    end)
  end

  defp merge_relationship(
         %RelationshipObject{data: base_data} = base_relationship,
         %RelationshipObject{data: incoming_data}
       )
       when is_list(base_data) and is_list(incoming_data) do
    %RelationshipObject{base_relationship | data: Enum.uniq(base_data ++ incoming_data)}
  end

  defp merge_relationship(
         %RelationshipObject{data: nil},
         %RelationshipObject{} = incoming_relationship
       ),
       do: incoming_relationship

  defp merge_relationship(%RelationshipObject{} = base_relationship, %RelationshipObject{}),
    do: base_relationship

  defp normalize_jsonapi(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{config: config}}} = conn) do
    {extensions, profiles} = conn.private[:jsonapi_representation] || {[], []}

    %JSONAPIObject{
      version: config[:version] && to_string(config[:version]),
      ext: nonempty_list(extensions),
      profile: nonempty_list(profiles)
    }
  end

  defp nonempty_list([_ | _] = list), do: list
  defp nonempty_list(_), do: nil

  defp normalize_data(_conn, nil, _options), do: nil

  defp normalize_data(conn, resources, options) when is_list(resources),
    do: Enum.map(resources, &normalize_resource(conn, &1, options))

  defp normalize_data(conn, resource, options), do: normalize_resource(conn, resource, options)

  defp normalize_resource(conn, resource, options) do
    %ResourceObject{
      id: normalize_id(resource),
      type: Resource.type(resource),
      attributes: normalize_attributes(conn, resource, options),
      relationships: normalize_relationships(conn, resource, options),
      links:
        Map.put(Links.links(resource, conn) || %{}, :self, JSONAPIPlug.url_for(resource, conn)),
      meta: Meta.meta(resource, conn)
    }
  end

  defp normalize_id(resource),
    do: Map.get(resource, Resource.id_attribute(resource)) |> to_string()

  defp normalize_attributes(
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn,
         resource,
         _options
       ) do
    Resource.attributes(resource)
    |> requested_fields(resource, conn)
    |> Enum.reduce(%{}, fn attribute, attributes ->
      case Resource.field_option(resource, attribute, :serialize) do
        false ->
          attributes

        _serialize ->
          key = Resource.field_option(resource, attribute, :name) || attribute

          Map.put(
            attributes,
            Resource.recase_field(resource, attribute, jsonapi_plug.config[:case]),
            Attribute.serialize(resource, attribute, Map.get(resource, key), conn)
          )
      end
    end)
  end

  defp normalize_relationships(
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn,
         resource,
         _options
       ) do
    Resource.relationships(resource)
    |> requested_fields(resource, conn)
    |> Enum.filter(fn relationship ->
      key = Resource.field_option(resource, relationship, :name) || relationship
      relationship_loaded?(Map.get(resource, key))
    end)
    |> Enum.into(%{}, fn relationship ->
      key = Resource.field_option(resource, relationship, :name) || relationship
      related_resource = Map.get(resource, key)
      related_many = Resource.field_option(resource, relationship, :many)
      name = Resource.recase_field(resource, relationship, jsonapi_plug.config[:case])

      case {related_many, related_resource} do
        {false, related_resources} when is_list(related_resources) ->
          raise InvalidDocument,
            message: "List of resources given to render for one-to-one relationship",
            reference: nil

        {true, _related_resource} when not is_list(related_resource) ->
          raise InvalidDocument,
            message: "Single resource given to render for many relationship",
            reference: nil

        {_related_many, related_resource} ->
          {
            name,
            %RelationshipObject{
              data: normalize_relationship(conn, related_resource),
              meta: Meta.meta(resource, conn),
              links: %{
                self:
                  JSONAPIPlug.url_for_relationship(
                    resource,
                    conn,
                    URI.encode(name, &URI.char_unreserved?/1)
                  )
              }
            }
          }
      end
    end)
  end

  defp normalize_relationship(conn, resources) when is_list(resources),
    do: Enum.map(resources, &normalize_relationship(conn, &1))

  defp normalize_relationship(conn, resource) do
    %ResourceIdentifierObject{
      id: Map.get(resource, Resource.id_attribute(resource)) |> to_string(),
      type: Resource.type(resource),
      meta: Meta.meta(resource, conn)
    }
  end

  defp normalize_links(
         conn,
         resources,
         links,
         options
       )
       when is_list(resources) and resources != [] do
    links
    |> Map.merge(pagination_links(conn, resources, options))
    |> Map.put(:self, self_link(conn, resources))
  end

  defp normalize_links(conn, resources, links, _options),
    do: Map.put(links, :self, self_link(conn, resources))

  defp self_link(%Conn{method: method, request_path: path, query_string: query} = conn, resources)
       when method in ["GET", "HEAD"] do
    uri = resources |> JSONAPIPlug.url_for(conn) |> URI.parse()
    to_string(%URI{uri | path: path, query: if(query != "", do: query)})
  end

  defp self_link(conn, resources), do: JSONAPIPlug.url_for(resources, conn)

  defp pagination_links(
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn,
         resources,
         options
       )
       when is_list(resources) do
    if pagination = jsonapi_plug.config[:pagination] do
      pagination.paginate(resources, conn, jsonapi_plug.page, options)
    else
      %{}
    end
  end

  defp normalize_included(included, _conn, nil, _options),
    do: included

  defp normalize_included(included, conn, resources, options) when is_list(resources),
    do: Enum.reduce(resources, included, &normalize_included(&2, conn, &1, options))

  defp normalize_included(
         included,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn,
         resource,
         options
       ) do
    Resource.relationships(resource)
    |> Enum.filter(fn relationship ->
      key = Resource.field_option(resource, relationship, :name) || relationship
      get_in(jsonapi_plug.include, [key])
    end)
    |> Enum.reduce(
      included,
      &normalize_resource_included(&2, conn, resource, options, &1)
    )
  end

  defp normalize_resource_included(
         included,
         conn,
         resource,
         options,
         relationship
       ) do
    key = Resource.field_option(resource, relationship, :name) || relationship
    related_data = Map.get(resource, key)
    related_loaded? = relationship_loaded?(related_data)
    related_many = Resource.field_option(resource, relationship, :many)

    case {related_loaded?, related_many, related_data} do
      {true, true, related_data} when is_list(related_data) ->
        Enum.reduce(related_data, included, fn related, included ->
          put_included(included, normalize_resource(conn, related, options))
        end)

      {true, _related_many, related_data} when is_list(related_data) ->
        raise InvalidDocument,
          message: "List of resources given to render for one-to-one relationship",
          reference: nil

      {true, true, _related_data} ->
        raise InvalidDocument,
          message: "Single resource given to render for many relationship",
          reference: nil

      {true, _related_many, _related_data} ->
        put_included(included, normalize_resource(conn, related_data, options))

      {false, _related_many, _related_data} ->
        included
    end
    |> normalize_included(
      update_in(conn.private.jsonapi_plug.include, & &1[key]),
      related_data,
      options
    )
  end

  defp relationship_loaded?(nil), do: false
  defp relationship_loaded?(%{__struct__: Ecto.Association.NotLoaded}), do: false
  defp relationship_loaded?(_value), do: true

  defp requested_fields(attributes, resource, %Conn{
         private: %{jsonapi_plug: %JSONAPIPlug{fields: fields}}
       })
       when is_map(fields) do
    case fields[Resource.type(resource)] do
      nil ->
        attributes

      fields when is_list(fields) ->
        Enum.filter(attributes, &(&1 in fields))
    end
  end

  defp requested_fields(attributes, _resource, _conn), do: attributes
end
