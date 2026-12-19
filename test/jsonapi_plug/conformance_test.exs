defmodule JSONAPIPlug.ConformanceTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias JSONAPIPlug.{Document, Exceptions, TestSupport.API.DefaultAPI}
  alias JSONAPIPlug.TestSupport.Plugs.{PostResourcePlug, UserResourcePlug}
  alias JSONAPIPlug.TestSupport.Resources.{Car, Post, User}

  @post %Post{id: 1, text: "example", author: %User{id: 2}, other_user: %User{id: 3}}

  test "rejects malformed or mismatched resource writes before normalizing params" do
    for {method, path, data, status} <- [
          {:post, "/posts", %{"attributes" => %{}}, 400},
          {:post, "/posts", [%{"type" => "post"}], 400},
          {:post, "/posts", %{"type" => "user"}, 409},
          {:post, "/posts", %{"type" => "post", "id" => "1"}, 403},
          {:patch, "/posts/1", %{"type" => "post"}, 400},
          {:patch, "/posts/1", %{"type" => "post", "id" => "2"}, 409},
          {:patch, "/posts/1",
           %{"type" => "post", "id" => "1", "relationships" => %{"author" => %{"meta" => %{}}}},
           400}
        ] do
      conn =
        conn(method, path, Jason.encode!(%{"data" => data}))
        |> put_req_header("content-type", JSONAPIPlug.mime_type())

      assert_raise Exceptions.InvalidDocument, fn -> PostResourcePlug.call(conn, []) end
      assert {^status, _, _} = sent_resp(conn)
    end
  end

  test "preserves explicit null primary data and a meta-only document" do
    conn = conn(:get, "/posts/1/author") |> PostResourcePlug.call([])

    assert %{"data" => nil, "links" => %{"self" => "http://www.example.com/posts/1/author"}} =
             JSONAPIPlug.render(conn, nil) |> Jason.encode!() |> Jason.decode!()

    assert Jason.encode!(%Document{meta: %{}}) == ~s({"meta":{}})
  end

  test "a sparse fieldset can select a relationship without exposing other fields" do
    conn = conn(:get, "/posts/1?fields%5Bpost%5D=author") |> PostResourcePlug.call([])
    body = JSONAPIPlug.render(conn, @post) |> Jason.encode!() |> Jason.decode!()

    assert %{"relationships" => %{"author" => author} = relationships} = body["data"]
    assert Map.keys(relationships) == ["author"]
    refute Map.has_key?(body["data"], "attributes")
    assert author["links"]["self"] == "http://www.example.com/posts/1/relationships/author"
    assert body["links"]["self"] == "http://www.example.com/posts/1?fields%5Bpost%5D=author"
  end

  test "self links use the current base URL and keep the encoded ID and request query" do
    conn =
      conn(:get, "https://api.example.com:42/lookup/a%2Fb?include=author")
      |> PostResourcePlug.call([])

    conn =
      put_private(conn, :jsonapi_plug, %{
        conn.private.jsonapi_plug
        | base_url: "https://public.example.com:43/posts"
      })

    document = JSONAPIPlug.render(conn, %{@post | id: "a/b"})

    assert %Document{
             links: %{self: "https://public.example.com:43/lookup/a%2Fb?include=author"},
             data: %{
               links: %{self: "https://public.example.com:43/posts/a%2Fb"},
               relationships: %{
                 "author" => %{
                   links: %{
                     self: "https://public.example.com:43/posts/a%2Fb/relationships/author"
                   }
                 }
               }
             }
           } = document
  end

  test "ignores @-members without removing regular attributes or relationships" do
    document =
      Document.deserialize(%{
        "data" => %{
          "type" => "post",
          "attributes" => %{"@context" => "https://schema.org", "title" => "Example"},
          "relationships" => %{
            "@edge" => true,
            "author" => %{"data" => %{"type" => "user", "id" => "1"}}
          }
        }
      })

    assert %{attributes: %{"title" => "Example"}, relationships: %{"author" => _}} = document.data
    assert map_size(document.data.attributes) == 1
    assert map_size(document.data.relationships) == 1
  end

  test "filtering @-members still rejects non-string keys passed directly to the decoder" do
    assert_raise FunctionClauseError, fn ->
      Document.deserialize(%{"data" => %{"type" => "post", "attributes" => %{title: "Example"}}})
    end
  end

  test "retains requested included resources when a fieldset suppresses their relationship" do
    conn =
      conn(:get, "/posts/1?include=author&fields%5Bpost%5D=title") |> PostResourcePlug.call([])

    body = JSONAPIPlug.render(conn, @post) |> Jason.encode!() |> Jason.decode!()

    refute Map.has_key?(body["data"], "relationships")
    assert [%{"type" => "user", "id" => "2"}] = body["included"]
  end

  test "keeps a primary resource out of included even when a nested path reaches it" do
    second = %User{id: 2}
    first = %User{id: 1, top_posts: [%Post{id: 1, text: "post", author: second}]}
    conn = conn(:get, "/users?include=topPosts.author") |> UserResourcePlug.call([])
    body = JSONAPIPlug.render(conn, [first, second]) |> Jason.encode!() |> Jason.decode!()

    assert [%{"type" => "post", "id" => "1"}] = body["included"]
  end

  test "rejects includes on endpoints that cannot serve them" do
    for {path, options} <- [
          {"/cars?include=author", [resource: Car]},
          {"/posts?include=", [resource: Post, includes: []]},
          {"/posts?include=author.company", [resource: Post, includes: [author: []]]}
        ] do
      conn = %{conn(:get, path) | body_params: %{}}
      options = JSONAPIPlug.Plug.init([{:api, DefaultAPI} | options])

      assert_raise Exceptions.InvalidQuery, fn -> JSONAPIPlug.Plug.call(conn, options) end
      assert {400, _, _} = sent_resp(conn)
    end
  end

  test "reports a query parameter or header in the corresponding error source member" do
    for {path, accept, exception, status, source} <- [
          {"/posts?bogus=1", JSONAPIPlug.mime_type(), Exceptions.InvalidQuery, 400,
           %{"parameter" => "bogus"}},
          {"/posts", "#{JSONAPIPlug.mime_type()};charset=utf-8", Exceptions.InvalidHeader, 406,
           %{"header" => "accept"}}
        ] do
      conn = conn(:get, path) |> put_req_header("accept", accept)
      assert_raise exception, fn -> PostResourcePlug.call(conn, []) end
      assert {^status, headers, body} = sent_resp(conn)
      assert {"content-type", JSONAPIPlug.mime_type()} in headers
      assert %{"errors" => [%{"source" => ^source}]} = Jason.decode!(body)
    end
  end
end
