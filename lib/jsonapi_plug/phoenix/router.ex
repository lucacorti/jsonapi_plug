defmodule JSONAPIPlug.Phoenix.Router do
  @moduledoc "JSONAPIPlug Phoenix router helpers"

  @actions [:create, :delete, :index, :show, :update]

  @typedoc "Phoenix controller actions"
  @type action :: :create | :delete | :index | :show | :update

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
  @spec jsonapi_resource(String.t(), module(), [action()]) :: Macro.t()
  defmacro jsonapi_resource(path, controller, actions \\ @actions)

  defmacro jsonapi_resource(_path, _controller, []),
    do: raise("jsonapi_resource actions cannot be empty")

  defmacro jsonapi_resource(path, controller, actions) do
    {update?, actions} =
      Enum.reduce(actions, {false, []}, fn
        :update, {_update?, actions} ->
          {true, actions}

        action, {update?, actions} when action in [:create, :delete, :index, :show] ->
          {update?, [action | actions]}

        action, _acc ->
          raise "Invalid action #{action} for jsonapi_resource, valid actions are #{Enum.join(@actions, ", ")}"
      end)

    update =
      if update? do
        quote do
          patch unquote(path <> "/:id"), unquote(controller), :update
        end
      end

    quote do
      resource(unquote(path), unquote(controller), only: unquote(actions))
      unquote(update)
    end
  end
end
