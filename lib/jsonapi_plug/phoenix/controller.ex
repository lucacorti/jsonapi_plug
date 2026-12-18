defmodule JSONAPIPlug.Phoenix.Controller do
  @moduledoc """
  JSONAPIPlug Phoenix Controller

  Controller scaffolding to setup processing of requests from a resource coming from the router.
  Default implementations for all the callbacks raise, so you only implement the operations you actually need.

  This pairs nicely with `JSONAPIPlug.Phoenix.Router.jsonapi_resource/3` macro to wire up routing to the controller.
  """

  @callback jsonapi_create(JSONAPIPlug.t()) ::
              {:ok, Resource.t()} | {:error, term()}
  @callback jsonapi_delete(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, term()}
  @callback jsonapi_index(JSONAPIPlug.t()) ::
              {:ok, Resource.t()} | {:error, term()}
  @callback jsonapi_show(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, term()}
  @callback jsonapi_update(JSONAPIPlug.t(), Resource.id()) ::
              {:ok, Resource.t()} | {:error, term()}

  defmacro __using__(options) do
    quote do
      use Phoenix.Controller
      use JSONAPIPlug.Plug, unquote(options)

      alias JSONAPIPlug.{Exceptions, Resource}
      alias Plug.Conn

      @behaviour JSONAPIPlug.Phoenix.Controller

      @impl JSONAPIPlug.Phoenix.Controller
      def create_json(_jsonapi_plug), do: raise("Not Implemented")

      @impl JSONAPIPlug.Phoenix.Controller
      def delete_json(_jsonapi_plug, _id), do: raise("Not Implemented")

      @impl JSONAPIPlug.Phoenix.Controller
      def index_json(_jsonapi_plug), do: raise("Not Implemented")

      @impl JSONAPIPlug.Phoenix.Controller
      def show_json(_jsonapi_plug, _id), do: raise("Not Implemented")

      @impl JSONAPIPlug.Phoenix.Controller
      def update_json(_jsonapi_plug, _id), do: raise("Not Implemented")

      def create(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_create(jsonapi_plug) do
          {:ok, resource} ->
            conn
            |> put_status(:created)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise Exceptions.InvalidDocument, message: "test"
        end
      end

      def delete(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_delete(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:deleted)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise Exceptions.InvalidDocument, message: "test"
        end
      end

      def index(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, _params) do
        case jsonapi_list(jsonapi_plug) do
          {:ok, resources} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resources)

          {:error, reason} ->
            raise Exceptions.InvalidDocument, message: "test"
        end
      end

      def show(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, _params) do
        case jsonapi_retrieve(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise Exceptions.InvalidDocument, message: "test"
        end
      end

      def update(%Conn{private: %{jsonapi_plug: %JSONAPIPlug{} = jsonapi_plug}} = conn, params) do
        case jsonapi_update(jsonapi_plug, params["id"]) do
          {:ok, resource} ->
            conn
            |> put_status(:ok)
            |> JSONAPIPlug.render(resource)

          {:error, reason} ->
            raise Exceptions.InvalidDocument, message: "test"
        end
      end
    end
  end
end
