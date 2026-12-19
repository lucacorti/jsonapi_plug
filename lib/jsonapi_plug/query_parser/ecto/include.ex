defmodule JSONAPIPlug.QueryParser.Ecto.Include do
  @moduledoc """
  Parses JSON:API relationship paths into a nested Ecto preload keyword list.
  """

  alias JSONAPIPlug.{Exceptions.InvalidQuery, QueryParser, Resource}

  @behaviour QueryParser

  @impl QueryParser
  def parse(_jsonapi, nil), do: []

  def parse(%JSONAPIPlug{resource: resource, allowed_includes: []}, include),
    do: invalid(resource, include)

  def parse(_jsonapi, ""), do: []

  def parse(%JSONAPIPlug{allowed_includes: allowed, resource: resource}, include)
      when is_binary(include) do
    include
    |> String.split(",")
    |> Enum.reduce([], fn path, preloads ->
      path = JSONAPIPlug.recase(path, :underscore)
      insert_path(resource, allowed, String.split(path, "."), preloads, path)
    end)
  end

  def parse(%JSONAPIPlug{resource: resource}, include), do: invalid(resource, include)

  defp insert_path(_resource, _allowed, [], preloads, _path), do: preloads

  defp insert_path(resource, allowed, [name | rest], preloads, path) do
    relationship =
      Enum.find(Resource.relationships(resource), fn relationship ->
        key = Resource.field_option(resource, relationship, :name) || relationship
        name in [to_string(relationship), to_string(key)]
      end)

    with relationship when not is_nil(relationship) <- relationship,
         key = Resource.field_option(resource, relationship, :name) || relationship,
         {:ok, nested_allowed} <- allowed_path(allowed, key),
         related when not is_nil(related) <-
           Resource.field_option(resource, relationship, :resource) do
      nested = insert_path(struct(related), nested_allowed, rest, preloads[key] || [], path)
      Keyword.put(preloads, key, nested)
    else
      _ -> invalid(resource, path)
    end
  end

  defp allowed_path(nil, _key), do: {:ok, nil}
  defp allowed_path(allowed, key), do: Keyword.fetch(allowed, key)

  defp invalid(resource, include) do
    raise InvalidQuery, type: Resource.type(resource), param: "include", value: include
  end
end
