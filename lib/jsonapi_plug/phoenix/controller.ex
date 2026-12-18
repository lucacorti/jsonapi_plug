defmodule JSONAPIPlug.Phoenix.Controller do
  @moduledoc """
  JSONAPIPlug Phoenix Controller

  Controller scaffolding to setup processing of requests from a resource coming from the router.
  Default implementations for all the callbacks raise, so you only implement the operations you actually need.

  When implementing the callbacks, you have to return the resource or resources resulting from the operation or a
  list of `JSONAPIPlug.ErrorObject`s. You can also raise `JSONAPIPlug.InvalidRequest` directly from your code and
  provide your errors in the exception.

  This pairs nicely with `JSONAPIPlug.Phoenix.Router.jsonapi_resource/3` macro to wire up routing to the controller.
  """

  alias JSONAPIPlug.Document.ErrorObject

  @callback jsonapi_create(JSONAPIPlug.t()) ::
              {:ok, Resource.t()} | {:error, [ErrorObject.t()]}
  @callback jsonapi_delete(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, [ErrorObject.t()]}
  @callback jsonapi_index(JSONAPIPlug.t()) ::
              {:ok, Resource.t()} | {:error, [ErrorObject.t()]}
  @callback jsonapi_show(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, [ErrorObject.t()]}
  @callback jsonapi_update(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, [ErrorObject.t()]}

  @spec __using__(JSONAPIPlug.Plug.options()) :: Macro.t()
  defmacro __using__(options) do
    quote do
      use Phoenix.Controller
      use JSONAPIPlug.Plug, unquote(options)

      alias JSONAPIPlug.{Exceptions.InvalidRequest, Resource}
      alias Plug.Conn

      @behaviour JSONAPIPlug.Phoenix.Controller

      @impl JSONAPIPlug.Phoenix.Controller
      def create_json(_jsonapi_plug) do
        raise InvalidRequest,
          title: "Method Not Allowed",
          description: "This resource does not implement the requested operation",
          status: :method_not_allowed
      end

      @impl JSONAPIPlug.Phoenix.Controller
      def delete_json(_jsonapi_plug, _id) do
        raise InvalidRequest,
          title: "Method Not Allowed",
          description: "This resource does not implement the requested operation",
          status: :method_not_allowed
      end

      @impl JSONAPIPlug.Phoenix.Controller
      def index_json(_jsonapi_plug) do
        raise InvalidRequest,
          title: "Method Not Allowed",
          description: "This resource does not implement the requested operation",
          status: :method_not_allowed
      end

      @impl JSONAPIPlug.Phoenix.Controller
      def show_json(_jsonapi_plug, _id) do
        raise InvalidRequest,
          title: "Method Not Allowed",
          description: "This resource does not implement the requested operation",
          status: :method_not_allowed
      end

      @impl JSONAPIPlug.Phoenix.Controller
      def update_json(_jsonapi_plug, _id) do
        raise InvalidRequest,
          title: "Method Not Allowed",
          description: "This resource does not implement the requested operation",
          status: :method_not_allowed
      end

      @doc false
      def create(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_create(jsonapi_plug) do
          {:ok, resource} ->
            conn
            |> put_status(:created)
            |> JSONAPIPlug.render(resource)

          {:error, errors} ->
            raise InvalidRequest,
              title: "Invalid request",
              detail: "Error while processing the request",
              errors: errors
        end
      end

      @doc false
      def delete(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_delete(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:deleted)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise InvalidRequest,
              title: "Invalid request",
              detail: "Error while processing the request",
              errors: errors
        end
      end

      @doc false
      def index(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, _params) do
        case jsonapi_list(jsonapi_plug) do
          {:ok, resources} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resources)

          {:error, reason} ->
            raise InvalidRequest,
              title: "Invalid request",
              detail: "Error while processing the request",
              errors: errors
        end
      end

      @doc false
      def show(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, _params) do
        case jsonapi_retrieve(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise InvalidRequest,
              title: "Invalid request",
              detail: "Error while processing the request",
              errors: errors
        end
      end

      @doc false
      def update(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_update(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise InvalidRequest,
              title: "Invalid request",
              detail: "Error while processing the request",
              errors: errors
        end
      end
    end
  end
end
