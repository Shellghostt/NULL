use worker::*;

#[event(fetch)]
pub async fn main(req: Request, env: Env, _ctx: Context) -> Result<Response> {
    if req.path() != "/health" {
        return Response::error("Not found", 404);
    }
    if req.method() != Method::Get {
        let headers = Headers::new();
        headers.set("Allow", "GET")?;
        return Ok(Response::error("Method not allowed", 405)?.with_headers(headers));
    }

    // Read only a synthetic foundation marker. No vault/account schema exists.
    let database_ready = match env.d1("NULL_DB") {
        Ok(database) => database
            .prepare("SELECT value FROM foundation_health WHERE id = 1")
            .first::<String>(Some("value"))
            .await
            .is_ok_and(|value| value.as_deref() == Some("NULL foundation")),
        Err(_) => false,
    };

    let (body, status) = if database_ready {
        (r#"{"status":"ok","database":"ready"}"#, 200)
    } else {
        (r#"{"status":"unavailable"}"#, 503)
    };
    let headers = Headers::new();
    headers.set("Content-Type", "application/json")?;
    headers.set("Cache-Control", "no-store")?;
    Ok(Response::ok(body)?
        .with_status(status)
        .with_headers(headers))
}
