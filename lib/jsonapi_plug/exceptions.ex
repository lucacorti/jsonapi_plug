defmodule JSONAPIPlug.Exceptions do
  @moduledoc false

  defmodule InvalidRequest do
    @moduledoc """
    Invalid JSON:API Request exception

    This is used to to raise errors when the request needs to be terminated immediately and reported to the client.

    By default, raising this exception anywhere in the request path will respond with a 400 Bad Request with a single
    error object containing `title` and `detail` set to the corresponding exception fields. A different status can be
    returned by setting `status` to a valid `Plug.Conn.Status` with either an atom or an integer.

    For more complex error conditions with multiple errors, the errors attribute of the exception can be provided with
    a list of `t:JSONAPIPlug.Document.ErrorObject.t/0`. Those errors will be returned, with `status` and `code` set to the main
    exception `status`.
    """

    alias JSONAPIPlug.Document.ErrorObject

    defexception title: nil, detail: nil, errors: [], status: :bad_request

    @impl Exception
    def exception(options) do
      title = Keyword.fetch!(options, :title)
      detail = Keyword.fetch!(options, :detail)

      %__MODULE__{
        title: title,
        detail: detail,
        errors:
          options[:errors] ||
            [
              %ErrorObject{
                title: title,
                detail: detail
              }
            ]
      }
    end

    @impl Exception
    def message(%__MODULE__{} = exception), do: exception.title <> " " <> exception.detail
  end
end
