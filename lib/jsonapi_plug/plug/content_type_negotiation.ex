defmodule JSONAPIPlug.Plug.ContentTypeNegotiation do
  @moduledoc """
  Validates JSON:API request headers and selects the response extensions and profiles.
  """

  alias JSONAPIPlug.Exceptions.InvalidHeader
  alias Plug.Conn

  @behaviour Plug
  @reference "https://jsonapi.org/format/#content-negotiation-servers"
  @plain_media_type JSONAPIPlug.mime_type()
  @media_type ~r/\Aapplication\/vnd\.api\+json(?:\s*[;,\s]|\z)/i

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    config = conn.private[:jsonapi_plug] && conn.private.jsonapi_plug.config
    extensions = config[:extensions] || []
    profiles = config[:profiles] || []

    validate_content_type(conn, extensions)
    {extensions, profiles} = negotiate_accept(conn, extensions, profiles)
    Conn.put_private(conn, :jsonapi_representation, {extensions, profiles})
  end

  defp validate_content_type(conn, extensions) do
    case Conn.get_req_header(conn, "content-type") do
      [] ->
        :ok

      [@plain_media_type] ->
        :ok

      [header] ->
        validate_content_type_entry(
          parse_entry(header, ["ext", "profile"]),
          conn.method,
          extensions
        )

      _ ->
        unsupported_media_type()
    end
  end

  defp validate_content_type_entry({:ok, params}, _method, extensions) do
    unless supported_extensions?(params, extensions), do: unsupported_media_type()
  end

  defp validate_content_type_entry(:other, method, _extensions)
       when method in ["GET", "HEAD", "DELETE"],
       do: :ok

  defp validate_content_type_entry(_entry, _method, _extensions), do: unsupported_media_type()

  defp negotiate_accept(conn, extensions, profiles) do
    case Conn.get_req_header(conn, "accept") do
      [] -> {[], []}
      [@plain_media_type] -> {[], []}
      headers -> negotiate_versions(headers, extensions, profiles)
    end
  end

  defp negotiate_versions(headers, extensions, profiles) do
    headers
    |> Enum.flat_map(&split_entries/1)
    |> Enum.map(&parse_entry(&1, ["ext", "profile", "q"]))
    |> Enum.reject(&(&1 == :other))
    |> select_representation(extensions, profiles)
  end

  defp select_representation([], _extensions, _profiles), do: {[], []}

  defp select_representation(entries, extensions, profiles) do
    choices =
      for {:ok, params} <- entries,
          supported_extensions?(params, extensions),
          quality = quality(params),
          quality > 0 do
        {quality, uris(params, "ext"), Enum.filter(uris(params, "profile"), &(&1 in profiles))}
      end

    case Enum.max_by(choices, &elem(&1, 0), fn -> nil end) do
      {_, extensions, profiles} ->
        {extensions, profiles}

      nil ->
        raise InvalidHeader,
          status: :not_acceptable,
          message:
            "The 'accept' request header does not contain any acceptable JSON:API media type",
          reference: @reference,
          header: "accept"
    end
  end

  defp parse_entry(entry, allowed) do
    [media_type | parameters] = split(String.trim(entry), ";")

    cond do
      String.downcase(String.trim(media_type)) == @plain_media_type ->
        Enum.reduce_while(parameters, {:ok, %{}}, &parse_parameter(&1, &2, allowed))

      Regex.match?(@media_type, media_type) ->
        :invalid

      true ->
        :other
    end
  end

  defp parse_parameter(parameter, {:ok, params}, allowed) do
    with [name, raw_value] <- String.split(String.trim(parameter), "=", parts: 2),
         key = String.downcase(name),
         true <- key in allowed and not is_map_key(params, key),
         value when is_binary(value) <- Conn.Utils.token(raw_value),
         true <- valid_value?(key, raw_value, value) do
      {:cont, {:ok, Map.put(params, key, value)}}
    else
      _ -> {:halt, :invalid}
    end
  end

  defp valid_value?("q", raw, value) do
    raw == value and Regex.match?(~r/\A(?:0(?:\.[0-9]{0,3})?|1(?:\.0{0,3})?)\z/, value)
  end

  defp valid_value?(_key, "\"" <> _, value) do
    value != "" and
      Enum.all?(String.split(value, " "), fn uri ->
        not Regex.match?(~r/[\s"\\]/, uri) and is_binary(URI.parse(uri).scheme)
      end)
  end

  defp valid_value?(_key, _raw, _value), do: false

  defp quality(%{"q" => value}) do
    {quality, _} = Float.parse(value)
    quality
  end

  defp quality(_params), do: 1.0

  defp supported_extensions?(params, supported),
    do: Enum.all?(uris(params, "ext"), &(&1 in supported))

  defp uris(params, key), do: String.split(Map.get(params, key, ""), " ", trim: true)

  defp split_entries(header), do: split(header, ",") |> Enum.reject(&(String.trim(&1) == ""))

  defp split(value, separator) do
    case :binary.match(value, separator) do
      :nomatch -> [value]
      _ -> split_quoted(value, separator)
    end
  end

  defp split_quoted(value, separator) do
    # A URI in a quoted parameter may itself contain a comma or semicolon.
    pattern = ~r/"(?:[^"\\]|\\.)*"|\Q#{separator}\E/

    for {offset, length} <- Regex.scan(pattern, value, return: :index) |> List.flatten(),
        binary_part(value, offset, length) == separator,
        reduce: {[], 0} do
      {parts, start} -> {[binary_part(value, start, offset - start) | parts], offset + length}
    end
    |> then(fn {parts, start} ->
      Enum.reverse([binary_part(value, start, byte_size(value) - start) | parts])
    end)
  end

  defp unsupported_media_type do
    raise InvalidHeader,
      status: :unsupported_media_type,
      message: "The 'content-type' request header must contain a supported JSON:API media type",
      reference: @reference,
      header: "content-type"
  end
end
