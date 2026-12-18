defmodule JSONAPIPlug.Document.ErrorObject do
  @moduledoc """
  JSON:API Error Object

  https://jsonapi.org/format/#error-objects
  """

  alias JSONAPIPlug.Document
  alias JSONAPIPlug.Exceptions.InvalidRequest

  defmodule Source do
    @moduledoc """
    JSON:API Error Source

    https://jsonapi.org/format/#error-objects
    """
    @type t :: %__MODULE__{
            pointer: String.t() | nil,
            parameter: String.t() | nil,
            header: String.t() | nil
          }
    defstruct pointer: nil, parameter: nil, header: nil
  end

  @type t :: %__MODULE__{
          code: String.t() | nil,
          detail: String.t() | nil,
          id: String.t() | nil,
          links: Document.links() | nil,
          meta: Document.meta() | nil,
          source: Source.t() | nil,
          status: String.t() | nil,
          title: String.t() | nil
        }
  defstruct code: nil,
            detail: nil,
            id: nil,
            links: nil,
            meta: nil,
            source: nil,
            status: nil,
            title: nil

  @spec deserialize(Document.payload()) :: t() | no_return()
  def deserialize(data) do
    %__MODULE__{
      code: data["code"],
      detail: data["detail"],
      id: data["id"],
      links: data["links"],
      meta: data["meta"],
      source: deserialize_source(data["source"]),
      status: data["status"],
      title: data["title"]
    }
  end

  defp deserialize_source(nil), do: nil

  defp deserialize_source(%{"header" => header} = source) when map_size(source) == 1,
    do: %Source{header: header}

  defp deserialize_source(%{"parameter" => parameter} = source) when map_size(source) == 1,
    do: %Source{parameter: parameter}

  defp deserialize_source(%{"pointer" => pointer} = source) when map_size(source) == 1,
    do: %Source{pointer: pointer}

  defp deserialize_source(_data) do
    raise InvalidRequest,
      title:
        "JSON:API ErrorObject source must contain one of header, parameter or pointer attributes",
      detail: "https://jsonapi.org/format/1.1/#error-objects"
  end

  @spec serialize(t()) :: t()
  def serialize(error_object), do: error_object
end
