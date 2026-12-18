defmodule JSONAPIPlug.QueryParser.Ecto.Sort do
  @moduledoc """
  JSON:API 'sort' query parameter parser implementation for Ecto

  Expects sort parameters to be in the *recommended* [JSON:API sort](https://jsonapi.org/format/#fetching-sorting)
  format and converts them to Ecto `order_by` format for ease of use.
  """

  alias JSONAPIPlug.{Document.ErrorObject, Exceptions.InvalidRequest, QueryParser, Resource}

  @behaviour QueryParser

  @impl QueryParser
  def parse(_jsonapi_plug, nil), do: []

  def parse(%JSONAPIPlug{} = jsonapi_plug, sort) when is_binary(sort) do
    sort
    |> String.split(",", trim: true)
    |> Enum.map(fn field_name ->
      direction = if String.starts_with?(field_name, "-"), do: :desc, else: :asc
      {direction, parse_sort_field(field_name, jsonapi_plug.resource)}
    end)
  end

  def parse(%JSONAPIPlug{resource: resource}, sort) do
    title = "Invalid query parameter"
    detail = "'sort' value '#{sort}' for '#{Resource.type(resource)}'"

    raise InvalidRequest,
      title: title,
      detail: detail,
      errors: [
        %ErrorObject{
          title: title,
          detail: detail,
          source: %ErrorObject.Source{parameter: "sort"}
        }
      ]
  end

  defp parse_sort_field(field_name, resource) do
    field_name
    |> JSONAPIPlug.recase(:underscore)
    |> String.trim_leading("-")
    |> String.split(".", trim: true)
    |> parse_sort_components(resource, [])
  end

  defp parse_sort_components([field_name], resource, components) do
    valid_attributes =
      Enum.map(
        [Resource.id_attribute(resource) | Resource.attributes(resource)],
        &to_string(Resource.field_option(resource, &1, :name) || &1)
      )

    if field_name not in valid_attributes do
      title = "Invalid query parameter"
      detail = "'sort' value '#{field_name}' for '#{Resource.type(resource)}'"

      raise InvalidRequest,
        title: title,
        detail: detail,
        errors: [
          %ErrorObject{
            title: title,
            detail: detail,
            source: %ErrorObject.Source{parameter: "sort"}
          }
        ]
    end

    [field_name | components]
    |> Enum.reverse()
    |> Enum.join("_")
    |> String.to_existing_atom()
  end

  defp parse_sort_components([field_name | rest], resource, components) do
    relationships = Resource.relationships(resource)

    valid_relationships =
      Enum.map(
        relationships,
        &to_string(Resource.field_option(resource, &1, :name) || &1)
      )

    if field_name not in valid_relationships do
      title = "Invalid query parameter"
      detail = "'sort' value '#{field_name}' for '#{Resource.type(resource)}'"

      raise InvalidRequest,
        title: title,
        detail: detail,
        errors: [
          %ErrorObject{
            title: title,
            detail: detail,
            source: %ErrorObject.Source{parameter: "sort"}
          }
        ]
    end

    related_resource =
      Enum.find_value(relationships, fn relationship ->
        String.to_existing_atom(field_name) == relationship &&
          Resource.field_option(resource, relationship, :resource)
      end)

    parse_sort_components(rest, struct(related_resource), [field_name | components])
  end
end
