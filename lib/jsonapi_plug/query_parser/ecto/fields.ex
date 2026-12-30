defmodule JSONAPIPlug.QueryParser.Ecto.Fields do
  @moduledoc """
  Parses JSON:API sparse fieldsets into a map of attributes and relationships by resource type.
  """

  alias JSONAPIPlug.{Exceptions.InvalidQuery, QueryParser, Resource}

  @behaviour QueryParser

  @impl QueryParser
  def parse(_jsonapi_plug, nil), do: %{}

  def parse(%JSONAPIPlug{resource: resource}, fields) when is_map(fields) do
    Map.new(fields, fn {type, value} ->
      valid_fields = fields_for_type(resource, type)
      unless is_binary(value), do: invalid(resource, fields)

      names = if value == "", do: [], else: String.split(value, ",")
      requested = Enum.map(names, &Map.get(valid_fields, JSONAPIPlug.recase(&1, :underscore)))
      if nil in requested, do: invalid(resource, fields)

      {type, Enum.uniq(requested)}
    end)
  end

  def parse(%JSONAPIPlug{resource: resource}, fields), do: invalid(resource, fields)

  defp fields_for_type(resource, type) do
    case find_type([resource], type, MapSet.new()) do
      nil ->
        raise InvalidQuery, type: Resource.type(resource), param: "fields", value: type

      matching ->
        Map.new(
          Resource.attributes(matching) ++ Resource.relationships(matching),
          &{to_string(&1), &1}
        )
    end
  end

  defp find_type([], _type, _seen), do: nil

  defp find_type([resource | rest], type, seen) do
    cond do
      Resource.type(resource) == type ->
        resource

      MapSet.member?(seen, resource.__struct__) ->
        find_type(rest, type, seen)

      true ->
        related =
          for relationship <- Resource.relationships(resource),
              module = Resource.field_option(resource, relationship, :resource),
              do: struct(module)

        find_type(related ++ rest, type, MapSet.put(seen, resource.__struct__))
    end
  end

  defp invalid(resource, fields),
    do:
      raise(InvalidQuery, type: Resource.type(resource), param: "fields", value: inspect(fields))
end
