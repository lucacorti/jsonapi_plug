defmodule JSONAPIPlug.Exceptions do
  @moduledoc false

  defmodule InvalidRequest do
    @moduledoc """
    Exception for when an invalid document is received.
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
