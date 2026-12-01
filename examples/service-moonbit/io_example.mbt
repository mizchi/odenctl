///|
/// Shared conformance/demo routes for capability-based I/O.
async fn io_example(path : String) -> Json? {
  if !path.has_prefix("/io/") {
    return None
  }
  let value : Json = match path {
    "/io/env" =>
      {
        "value": ToJson::to_json(@service.env("IO_VALUE").unwrap_or("")),
        "missing": ToJson::to_json((@service.env("UNGRANTED_ENV") is None)),
      }
    "/io/read" =>
      match @service.read_file("/data/input.txt", 1024) {
        Ok(bytes) => { "value": ToJson::to_json(@utf8.decode(bytes)) }
        Err(_) => { "error": "read failed" }
      }
    "/io/write" =>
      {
        "ok": ToJson::to_json((@service.write_file(
          "/data/output.txt",
          @utf8.encode("written 日本語"),
        )
        is Ok(_))),
      }
    "/io/readonly" =>
      {
        "rejected": ToJson::to_json((@service.write_file("/readonly/output.txt", b"") is Err(_))),
      }
    "/io/read-limit" =>
      {
        "rejected": ToJson::to_json((@service.read_file("/data/input.txt", 1)
        is Err(@service.BodyTooLarge))),
      }
    "/io/escape" | "/io/parent" | "/io/missing" | "/io/ungranted" => {
      let file = match path {
        "/io/escape" => "/data/escape.txt"
        "/io/parent" => "/data/../outside.txt"
        "/io/missing" => "/data/missing.txt"
        _ => "/ungranted/file"
      }
      { "rejected": ToJson::to_json((@service.read_file(file, 1024) is Err(_))) }
    }
    "/io/fetch" | "/io/http-denied" | "/io/http-limit" => {
      let result = @service.fetch(
        {
          method_: Post,
          scheme: Http,
          authority: if path == "/io/http-denied" {
            @service.env("IO_DENIED_AUTHORITY").unwrap()
          } else {
            @service.env("IO_AUTHORITY").unwrap()
          },
          path: "/echo",
          headers: [("x-sdk", @utf8.encode("yes").to_fixedarray())],
          body: @utf8.encode("payload 日本語"),
        },
        if path == "/io/http-limit" {
          1
        } else {
          1024
        },
      )
      if path == "/io/fetch" {
        match result {
          Ok(response) => {
            let header = response.headers.any(fn(pair) {
              pair.0 == "x-upstream" &&
              @utf8.decode(Bytes::from_array(pair.1[:])) == "yes"
            })
            {
              "status": ToJson::to_json(response.status),
              "header": ToJson::to_json(header),
              "value": ToJson::to_json(@utf8.decode(response.body)),
            }
          }
          Err(_) => { "error": "fetch failed" }
        }
      } else if path == "/io/http-limit" {
        { "rejected": ToJson::to_json((result is Err(@service.BodyTooLarge))) }
      } else {
        {
          "rejected": ToJson::to_json((result is Err(@service.Http(@types.HttpRequestDenied)))),
        }
      }
    }
    "/io/durable-denied" | "/io/durable" => {
      let result = @service.durable_fetch(
        if path == "/io/durable-denied" {
          "ungranted"
        } else {
          "counter"
        },
        "sdk-shared",
        {
          method_: "POST",
          path: "/increment",
          headers: [],
          body: [],
          request_id: None,
        },
      )
      if path == "/io/durable-denied" {
        { "rejected": ToJson::to_json((result is Err(@objects.BindingDenied))) }
      } else {
        match result {
          Ok(response) =>
            @json.parse(@utf8.decode(Bytes::from_array(response.body[:])))
          Err(_) => { "error": "durable failed" }
        }
      }
    }
    _ => { "error": "unknown I/O example" }
  }
  Some(value)
}
