defmodule JSONAPIPlug.Phoenix.Router do
  @moduledoc "JSONAPIPlug Phoenix router helpers"

  @doc "Requires the helper macros"
  @spec __using__([]) :: Macro.t()
  defmacro __using__(_opts \\ []) do
    quote do
      require JSONAPIPlug.Phoenix.Router
      import JSONAPIPlug.Phoenix.Router
    end
  end

  @doc """
  Generates the necessary routes in the phoenix router following phoenix and JSON:API conventions.

  Routes for the given path are generated pointing to the given controlller. By default routes are
  generated for all actions following Phoenix resource conventions for CRUD operations.

  As per the `JSON:API` spec, the `:update` action is generated as a `PATCH` on `/:id` under the given path.
  """
  @spec jsonapi_resource(String.t(), module()) :: Macro.t()
  defmacro jsonapi_resource(path, controller) do
    quote do
      resource(unquote(path), unquote(controller), only: [:create, :delete, :index, :show])
      patch unquote(path <> "/:id"), unquote(controller), :update
    end
  end
end
