defprotocol JSONAPIPlug.Resource.Validator do
  @moduledoc """
  Resource Validator

  Implement this protocol to validate a JSON:API resource.
  Validation will be performed on resource attributes before normalizig them.

  This example implementation always accepts params regardless of what is received.

  ```elixir
    defimpl JSONAPIPlug.Resource.Validator, for: MyApp.Post do
      def validate(%@for{} = post, _params, _conn), do: :ok
    end
  ```
  """

  alias JSONAPIPlug.Document.{ErrorObject, ResourceObject}
  alias JSONAPIPlug.Resource
  alias Plug.Conn

  @fallback_to_any true

  @doc """
  Validates the resource

  Returns `:ok` if the resource is valid, or `{:error, [ErrorObject.t()]}` if it is invalid.
  """
  @spec validate(Resource.t(), ResourceObject.attributes(), Conn.t()) ::
          {:ok, ResourceObject.attributes()} | {:error, [ErrorObject.t()]}
  def validate(resource, attributes, conn)
end

defimpl JSONAPIPlug.Resource.Validator, for: Any do
  alias JSONAPIPlug.Document.ErrorObject
  alias JSONAPIPlug.Resource
  alias Plug.Conn

  def validate(resource, attributes, %Conn{method: "PATCH"} = conn) do
    Resource.schema(resource)
    |> Zoi.Schema.traverse(fn
      node, [_attribute] -> node |> Zoi.optional()
      node, _path -> node
    end)
    |> do_validate(resource, attributes, conn)
  end

  def validate(resource, attributes, conn) do
    Resource.schema(resource)
    |> do_validate(resource, attributes, conn)
  end

  defp do_validate(nil, _resource, _attributes, _conn), do: :ok

  defp do_validate(
         schema,
         resource,
         attributes,
         %Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}}
       ) do
    case Zoi.parse(schema, attributes) do
      {:ok, attributes} ->
        {:ok, attributes}

      {:error, errors} ->
        {
          :error,
          Zoi.treefy_errors(errors)
          |> Enum.flat_map(fn {attribute, messages} ->
            Enum.map(messages, fn message ->
              %ErrorObject{
                status: :unprocessable_content,
                title: message,
                detail: message,
                source: %ErrorObject.Source{
                  pointer: format_pointer(resource, attribute, jsonapi_plug.config[:case])
                }
              }
            end)
          end)
        }
    end
  end

  defp format_pointer(resource, attribute, case),
    do: "/data/attributes/" <> Resource.recase_field(resource, attribute, case)
end
