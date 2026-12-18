defmodule JSONAPIPlug.QueryParser.Ecto.Fields do
  @moduledoc """
  JSON:API 'fields' query parameter parser implementation for Ecto

  Expects `include` parameter to in the [JSON:API fields](https://jsonapi.org/format/#fetching-sparse-fieldsets)
  format and converts the specification format to a map of fields list format for ease of
  use with `select` option to `Ecto.Repo` functions.
  """

  alias JSONAPIPlug.{Document.ErrorObject, Exceptions.InvalidRequest, QueryParser, Resource}

  @behaviour QueryParser

  @impl QueryParser
  def parse(_jsonapi_plug, nil), do: %{}

  def parse(%JSONAPIPlug{resource: resource}, fields) when is_map(fields) do
    Enum.reduce(fields, %{}, fn {type, value}, validated_fields ->
      valid_fields =
        resource
        |> attributes_for_type(type)
        |> Enum.into(MapSet.new())

      requested_fields =
        try do
          value
          |> String.split(",", trim: true)
          |> MapSet.new(&String.to_existing_atom(JSONAPIPlug.recase(&1, :underscore)))
        rescue
          ArgumentError ->
            title = "Invalid query parameter"
            detail = "'fields' with value '#{fields}' for resource '#{Resource.type(resource)}'"

            reraise InvalidRequest.exception(
                      title: title,
                      detail: detail,
                      errors: [
                        %ErrorObject{
                          title: title,
                          detail: detail,
                          source: %ErrorObject.Source{parameter: "fields"}
                        }
                      ]
                    ),
                    __STACKTRACE__
        end

      size = MapSet.size(requested_fields)

      case MapSet.subset?(requested_fields, valid_fields) do
        false when size > 0 ->
          title = "Invalid query parameter"
          detail = "'fields' with value '#{fields}' for '#{Resource.type(resource)}'"

          raise InvalidRequest,
            title: title,
            detail: detail,
            errors: [
              %ErrorObject{
                title: title,
                detail: detail,
                source: %ErrorObject.Source{parameter: "fields"}
              }
            ]

        _ ->
          Map.put(validated_fields, type, MapSet.to_list(requested_fields))
      end
    end)
  end

  def parse(%JSONAPIPlug{resource: resource}, fields) do
    title = "Invalid query parameter"
    detail = "'fields' value '#{fields}' for '#{Resource.type(resource)}'"

    raise InvalidRequest,
      title: title,
      detail: detail,
      errors: [
        %ErrorObject{
          title: title,
          detail: detail,
          source: %ErrorObject.Source{parameter: "fields"}
        }
      ]
  end

  defp attributes_for_type(resource, type) do
    if Resource.type(resource) == type do
      Resource.attributes(resource)
    else
      case resource_for_related_type(resource, type) do
        nil ->
          title = "Invalid query parameter"
          detail = "'fields' value '#{type}' for '#{Resource.type(resource)}'"

          raise InvalidRequest,
            title: title,
            detail: detail,
            errors: [
              %ErrorObject{
                title: title,
                detail: detail,
                source: %ErrorObject.Source{parameter: "fields"}
              }
            ]

        related_resource ->
          Resource.attributes(related_resource)
      end
    end
  end

  defp resource_for_related_type(resource, type) do
    Resource.relationships(resource)
    |> Enum.find_value(fn relationship ->
      related_resource_module = Resource.field_option(resource, relationship, :resource)

      if not is_nil(related_resource_module) do
        related_resource = struct(related_resource_module)
        Resource.type(related_resource) == type && related_resource
      end
    end)
  end
end
