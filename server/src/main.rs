//! Ø³ÙŠØ±ÙØ± Ù…Ø­Ù„ÙŠ Ø®ÙÙŠÙ Ù„Ù…ÙƒØªØ¨Ø© Ø§Ù„Ù…Ø°Ø§ÙƒØ±Ø© (library_management).
//! ÙŠÙ‚Ø±Ø£ Ù†ÙØ³ Ù‚Ø§Ø¹Ø¯Ø© Ø¨ÙŠØ§Ù†Ø§Øª SQLite Ø§Ù„ØªÙŠ ÙŠØ³ØªØ®Ø¯Ù…Ù‡Ø§ Ø§Ù„ØªØ·Ø¨ÙŠÙ‚ Ø¹Ù„Ù‰ Ø¬Ù‡Ø§Ø² Ø§Ù„Ù…Ø¯ÙŠØ±ØŒ
//! ÙˆÙŠØ¹Ø±Ø¶ ÙˆØ§Ø¬Ù‡Ø© HTTP Ø¨Ø³ÙŠØ·Ø© Ø¯Ø§Ø®Ù„ Ø§Ù„Ø´Ø¨ÙƒØ© Ø§Ù„Ù…Ø­Ù„ÙŠØ©:
//!   GET  /health
//!   GET  /api/members | /api/visits | /api/tabs | /api/orders | /api/cameras
//!   GET  /api/cameras/{id}/snapshot   (ffmpeg ÙŠÙ„ØªÙ‚Ø· ØµÙˆØ±Ø© JPEG Ù…Ù† RTSP)
//!   GET  /live/{id}                   (ØµÙØ­Ø© HTML ØªØ¹Ø±Ø¶ Ø§Ù„Ù„Ù‚Ø·Ø© ÙˆØªØ­Ø¯Ù‘Ø«Ù‡Ø§)
//!   POST /api/ai/analyze              (ÙˆØ³ÙŠØ· Ù„Ù…Ø²ÙˆÙ‘Ø¯ Ø°ÙƒØ§Ø¡ Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ù…ÙØ¹Ø¯Ù‘ ÙÙŠ config.toml)

use std::io::Read;
use std::process::Command;
use std::sync::Arc;
use std::time::Duration;

use serde::Deserialize;
use serde_json::{json, Value};
use tiny_http::{Header, Method, Request, Response, Server};

#[derive(Debug, Clone, Deserialize)]
struct Config {
    #[serde(default)]
    server: ServerConfig,
    #[serde(default)]
    ai: AiConfig,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            server: ServerConfig::default(),
            ai: AiConfig::default(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
struct ServerConfig {
    #[serde(default = "default_port")]
    port: u16,
    #[serde(default = "default_db_path")]
    db_path: String,
    #[serde(default = "default_ffmpeg")]
    ffmpeg_path: String,
}

fn default_port() -> u16 {
    8090
}
fn default_db_path() -> String {
    "library_management.db".to_string()
}
fn default_ffmpeg() -> String {
    "ffmpeg".to_string()
}

impl Default for ServerConfig {
    fn default() -> Self {
        ServerConfig {
            port: default_port(),
            db_path: default_db_path(),
            ffmpeg_path: default_ffmpeg(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
struct AiConfig {
    #[serde(default)]
    provider: String,
    #[serde(default)]
    base_url: String,
    #[serde(default)]
    api_key: String,
    #[serde(default)]
    model: String,
}

impl Default for AiConfig {
    fn default() -> Self {
        AiConfig {
            provider: "none".to_string(),
            base_url: String::new(),
            api_key: String::new(),
            model: String::new(),
        }
    }
}

fn load_config(path: &str) -> Config {
    match std::fs::read_to_string(path) {
        Ok(text) => match toml::from_str::<Config>(&text) {
            Ok(cfg) => cfg,
            Err(err) => {
                eprintln!("ØªØ­Ø°ÙŠØ±: ØªØ¹Ø°Ù‘Ø± Ù‚Ø±Ø§Ø¡Ø© {path}: {err} â€” Ø³ÙŠØªÙ… Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª Ø§Ù„Ø§ÙØªØ±Ø§Ø¶ÙŠØ©");
                Config::default()
            }
        },
        Err(_) => Config::default(),
    }
}

fn main() {
    let config_path =
        std::env::var("STUDY_SERVER_CONFIG").unwrap_or_else(|_| "config.toml".to_string());
    let config = Arc::new(load_config(&config_path));
    let addr = format!("0.0.0.0:{}", config.server.port);
    let server = match Server::http(&addr) {
        Ok(s) => s,
        Err(err) => {
            eprintln!("ØªØ¹Ø°Ù‘Ø± ØªØ´ØºÙŠÙ„ Ø§Ù„Ø³ÙŠØ±ÙØ± Ø¹Ù„Ù‰ {addr}: {err}");
            std::process::exit(1);
        }
    };
    println!("study-server v{} ÙŠØ¹Ù…Ù„ Ø¹Ù„Ù‰ http://{addr}", env!("CARGO_PKG_VERSION"));
    println!("Ù‚Ø§Ø¹Ø¯Ø© Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª: {}", config.server.db_path);
    for request in server.incoming_requests() {
        let cfg = Arc::clone(&config);
        std::thread::spawn(move || {
            handle(request, &cfg);
        });
    }
}

fn handle(mut request: Request, cfg: &Config) {
    let method = request.method().clone();
    let path = request.url().split('?').next().unwrap_or("/").to_string();
    let owned: Vec<String> = path
        .split('/')
        .filter(|s| !s.is_empty())
        .map(|s| s.to_string())
        .collect();
    let parts: Vec<&str> = owned.iter().map(|s| s.as_str()).collect();

    match (method, parts.as_slice()) {
        (Method::Get, ["health"]) => respond_json(
            request,
            200,
            json!({
                "status": "ok",
                "service": "study-server",
                "version": env!("CARGO_PKG_VERSION"),
                "ai_provider": cfg.ai.provider,
            }),
        ),
        (Method::Get, ["api", "members"]) => match list_members(cfg) {
            Ok(value) => respond_json(request, 200, value),
            Err(err) => respond_error(request, 500, &err),
        },
        (Method::Get, ["api", "visits"]) => match list_visits(cfg) {
            Ok(value) => respond_json(request, 200, value),
            Err(err) => respond_error(request, 500, &err),
        },
        (Method::Get, ["api", "tabs"]) => match list_tabs(cfg) {
            Ok(value) => respond_json(request, 200, value),
            Err(err) => respond_error(request, 500, &err),
        },
        (Method::Get, ["api", "orders"]) => match list_orders(cfg) {
            Ok(value) => respond_json(request, 200, value),
            Err(err) => respond_error(request, 500, &err),
        },
        (Method::Get, ["api", "cameras"]) => match list_cameras(cfg) {
            Ok(value) => respond_json(request, 200, value),
            Err(err) => respond_error(request, 500, &err),
        },
        (Method::Get, ["api", "cameras", id, "snapshot"]) => match id.parse::<i64>() {
            Ok(camera_id) => match camera_snapshot(cfg, camera_id) {
                Ok(bytes) => respond_bytes(request, 200, "image/jpeg", bytes),
                Err(err) => respond_error(request, 502, &err),
            },
            Err(_) => respond_error(request, 400, "invalid camera id"),
        },
        (Method::Get, ["live", id]) => match id.parse::<i64>() {
            Ok(camera_id) => respond_html(request, 200, &live_page(camera_id)),
            Err(_) => respond_error(request, 400, "invalid camera id"),
        },
        (Method::Post, ["api", "ai", "analyze"]) => {
            let mut body = String::new();
            if let Err(err) = request.as_reader().read_to_string(&mut body) {
                respond_error(request, 400, &format!("cannot read body: {err}"));
                return;
            }
            match analyze(cfg, &body) {
                Ok(answer) => respond_json(request, 200, json!({ "result": answer })),
                Err(err) => respond_error(request, 502, &err),
            }
        }
        _ => respond_error(request, 404, "not found"),
    }
}

// ------------------------- Ø§Ø³ØªØ¬Ø§Ø¨Ø§Øª HTTP -------------------------

fn base_headers(content_type: &'static str) -> Vec<Header> {
    vec![
        Header::from_bytes(&b"Content-Type"[..], content_type.as_bytes()).unwrap(),
        Header::from_bytes(&b"Access-Control-Allow-Origin"[..], &b"*"[..]).unwrap(),
    ]
}

fn respond_json(request: Request, status: u16, value: Value) {
    let headers = base_headers("application/json; charset=utf-8");
    let mut response = Response::from_string(value.to_string()).with_status_code(status);
    for header in headers {
        response = response.with_header(header);
    }
    let _ = request.respond(response);
}

fn respond_html(request: Request, status: u16, html: &str) {
    let headers = base_headers("text/html; charset=utf-8");
    let mut response = Response::from_string(html.to_string()).with_status_code(status);
    for header in headers {
        response = response.with_header(header);
    }
    let _ = request.respond(response);
}

fn respond_bytes(request: Request, status: u16, content_type: &'static str, bytes: Vec<u8>) {
    let headers = base_headers(content_type);
    let mut response = Response::from_data(bytes).with_status_code(status);
    for header in headers {
        response = response.with_header(header);
    }
    let _ = request.respond(response);
}

fn respond_error(request: Request, status: u16, message: &str) {
    respond_json(request, status, json!({ "error": message }));
}

// ------------------------- Ù‚Ø§Ø¹Ø¯Ø© Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª -------------------------

fn open_db(cfg: &Config) -> Result<rusqlite::Connection, String> {
    rusqlite::Connection::open(&cfg.server.db_path).map_err(|err| format!("db open: {err}"))
}

fn list_members(cfg: &Config) -> Result<Value, String> {
    let conn = open_db(cfg)?;
    let mut stmt = conn
        .prepare(
            "SELECT id, name, phone, status, subscription_type, end_date, debts, branch_id \
             FROM subscribers WHERE deleted_at IS NULL ORDER BY id DESC LIMIT 500",
        )
        .map_err(|err| err.to_string())?;
    let rows = stmt
        .query_map([], |row| {
            Ok(json!({
                "id": row.get::<_, i64>(0)?,
                "name": row.get::<_, Option<String>>(1)?,
                "phone": row.get::<_, Option<String>>(2)?,
                "status": row.get::<_, Option<String>>(3)?,
                "subscription_type": row.get::<_, Option<String>>(4)?,
                "end_date": row.get::<_, Option<String>>(5)?,
                "debts": row.get::<_, Option<f64>>(6)?.unwrap_or(0.0),
                "branch_id": row.get::<_, Option<i64>>(7)?,
            }))
        })
        .map_err(|err| err.to_string())?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row.map_err(|err| err.to_string())?);
    }
    Ok(json!({ "members": out }))
}

fn list_visits(cfg: &Config) -> Result<Value, String> {
    let conn = open_db(cfg)?;
    let mut stmt = conn
        .prepare(
            "SELECT v.id, v.member_id, m.name AS member_name, v.seat_id, s.code AS seat_code, \
                    v.check_in_at, v.check_out_at, v.status, v.billing_type, v.amount, \
                    v.charged_to_account, v.settled, v.branch_id \
             FROM study_visits v \
             LEFT JOIN subscribers m ON m.id = v.member_id \
             LEFT JOIN study_seats s ON s.id = v.seat_id \
             ORDER BY v.check_in_at DESC LIMIT 500",
        )
        .map_err(|err| err.to_string())?;
    let rows = stmt
        .query_map([], |row| {
            Ok(json!({
                "id": row.get::<_, i64>(0)?,
                "member_id": row.get::<_, i64>(1)?,
                "member_name": row.get::<_, Option<String>>(2)?,
                "seat_id": row.get::<_, Option<i64>>(3)?,
                "seat_code": row.get::<_, Option<String>>(4)?,
                "check_in_at": row.get::<_, Option<String>>(5)?,
                "check_out_at": row.get::<_, Option<String>>(6)?,
                "status": row.get::<_, Option<String>>(7)?,
                "billing_type": row.get::<_, Option<String>>(8)?,
                "amount": row.get::<_, Option<f64>>(9)?.unwrap_or(0.0),
                "charged_to_account": row.get::<_, Option<i64>>(10)?.unwrap_or(0) != 0,
                "settled": row.get::<_, Option<i64>>(11)?.unwrap_or(0) != 0,
                "branch_id": row.get::<_, Option<i64>>(12)?,
            }))
        })
        .map_err(|err| err.to_string())?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row.map_err(|err| err.to_string())?);
    }
    Ok(json!({ "visits": out }))
}

fn list_tabs(cfg: &Config) -> Result<Value, String> {
    let conn = open_db(cfg)?;
    let mut stmt = conn
        .prepare(
            "SELECT t.id, t.member_id, m.name AS member_name, t.visit_id, t.status, t.total, \
                    t.payment_method, t.opened_at, t.settled_at, t.branch_id \
             FROM study_tabs t LEFT JOIN subscribers m ON m.id = t.member_id \
             ORDER BY t.id DESC LIMIT 300",
        )
        .map_err(|err| err.to_string())?;
    let rows = stmt
        .query_map([], |row| {
            Ok((
                row.get::<_, i64>(0)?,
                json!({
                    "id": row.get::<_, i64>(0)?,
                    "member_id": row.get::<_, i64>(1)?,
                    "member_name": row.get::<_, Option<String>>(2)?,
                    "visit_id": row.get::<_, Option<i64>>(3)?,
                    "status": row.get::<_, Option<String>>(4)?,
                    "total": row.get::<_, Option<f64>>(5)?.unwrap_or(0.0),
                    "payment_method": row.get::<_, Option<String>>(6)?,
                    "opened_at": row.get::<_, Option<String>>(7)?,
                    "settled_at": row.get::<_, Option<String>>(8)?,
                    "branch_id": row.get::<_, Option<i64>>(9)?,
                }),
            ))
        })
        .map_err(|err| err.to_string())?;
    let mut raw = Vec::new();
    for row in rows {
        raw.push(row.map_err(|err| err.to_string())?);
    }
    let mut out = Vec::new();
    for (tab_id, mut tab) in raw {
        let mut items_stmt = conn
            .prepare(
                "SELECT product_name, quantity, unit_price, total FROM study_tab_items \
                 WHERE tab_id = ? ORDER BY id ASC",
            )
            .map_err(|err| err.to_string())?;
        let items = items_stmt
            .query_map([tab_id], |row| {
                Ok(json!({
                    "product_name": row.get::<_, Option<String>>(0)?,
                    "quantity": row.get::<_, Option<f64>>(1)?.unwrap_or(0.0),
                    "unit_price": row.get::<_, Option<f64>>(2)?.unwrap_or(0.0),
                    "total": row.get::<_, Option<f64>>(3)?.unwrap_or(0.0),
                }))
            })
            .map_err(|err| err.to_string())?;
        let mut item_list = Vec::new();
        for item in items {
            item_list.push(item.map_err(|err| err.to_string())?);
        }
        tab["items"] = Value::Array(item_list);
        out.push(tab);
    }
    Ok(json!({ "tabs": out }))
}

fn list_orders(cfg: &Config) -> Result<Value, String> {
    let conn = open_db(cfg)?;
    let mut stmt = conn
        .prepare(
            "SELECT id, invoice_number, customer_name, total_amount, payment_method, order_type, \
                    status, sale_date, branch_id \
             FROM sales ORDER BY id DESC LIMIT 300",
        )
        .map_err(|err| err.to_string())?;
    let rows = stmt
        .query_map([], |row| {
            Ok(json!({
                "id": row.get::<_, i64>(0)?,
                "invoice_number": row.get::<_, Option<String>>(1)?,
                "customer_name": row.get::<_, Option<String>>(2)?,
                "total_amount": row.get::<_, Option<f64>>(3)?.unwrap_or(0.0),
                "payment_method": row.get::<_, Option<String>>(4)?,
                "order_type": row.get::<_, Option<String>>(5)?,
                "status": row.get::<_, Option<String>>(6)?,
                "sale_date": row.get::<_, Option<String>>(7)?,
                "branch_id": row.get::<_, Option<i64>>(8)?,
            }))
        })
        .map_err(|err| err.to_string())?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row.map_err(|err| err.to_string())?);
    }
    Ok(json!({ "orders": out }))
}

fn list_cameras(cfg: &Config) -> Result<Value, String> {
    let conn = open_db(cfg)?;
    let mut stmt = conn
        .prepare(
            "SELECT id, name, rtsp_url, hls_url, enabled, branch_id FROM study_cameras ORDER BY id ASC",
        )
        .map_err(|err| err.to_string())?;
    let rows = stmt
        .query_map([], |row| {
            Ok(json!({
                "id": row.get::<_, i64>(0)?,
                "name": row.get::<_, Option<String>>(1)?,
                "rtsp_url": row.get::<_, Option<String>>(2)?,
                "hls_url": row.get::<_, Option<String>>(3)?,
                "enabled": row.get::<_, Option<i64>>(4)?.unwrap_or(1) != 0,
                "branch_id": row.get::<_, Option<i64>>(5)?,
                "snapshot": format!("/api/cameras/{}/snapshot", row.get::<_, i64>(0)?),
                "live": format!("/live/{}", row.get::<_, i64>(0)?),
            }))
        })
        .map_err(|err| err.to_string())?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row.map_err(|err| err.to_string())?);
    }
    Ok(json!({ "cameras": out }))
}

// ------------------------- Ø§Ù„ÙƒØ§Ù…ÙŠØ±Ø§Øª -------------------------

fn camera_rtsp(cfg: &Config, camera_id: i64) -> Result<String, String> {
    let conn = open_db(cfg)?;
    let row = conn
        .query_row(
            "SELECT rtsp_url, username, password FROM study_cameras WHERE id = ?",
            [camera_id],
            |row| {
                Ok((
                    row.get::<_, Option<String>>(0)?,
                    row.get::<_, Option<String>>(1)?,
                    row.get::<_, Option<String>>(2),
                ))
            },
        )
        .map_err(|err| format!("camera {camera_id}: {err}"))?;
    let url = row.0.unwrap_or_default();
    if url.is_empty() {
        return Err("camera has no RTSP URL".to_string());
    }
    let user = row.1.unwrap_or_default();
    let pass = row.2.unwrap_or_default();
    if user.is_empty() || url.contains('@') {
        return Ok(url);
    }
    // Ø¥Ø¯Ø®Ø§Ù„ Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø¯Ø®ÙˆÙ„ ÙÙŠ Ø§Ù„Ø±Ø§Ø¨Ø·: rtsp://user:pass@host/...
    if let Some(pos) = url.find("://") {
        let (scheme, rest) = url.split_at(pos + 3);
        return Ok(format!("{scheme}{user}:{pass}@{rest}"));
    }
    Ok(url)
}

fn camera_snapshot(cfg: &Config, camera_id: i64) -> Result<Vec<u8>, String> {
    let rtsp = camera_rtsp(cfg, camera_id)?;
    let output = Command::new(&cfg.server.ffmpeg_path)
        .args([
            "-rtsp_transport",
            "tcp",
            "-y",
            "-loglevel",
            "error",
            "-i",
            &rtsp,
            "-frames:v",
            "1",
            "-f",
            "image2pipe",
            "-vcodec",
            "mjpeg",
            "pipe:1",
        ])
        .output()
        .map_err(|err| format!("ffmpeg not available: {err}"))?;
    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(format!("ffmpeg failed: {}", stderr.trim()));
    }
    if output.stdout.is_empty() {
        return Err*"ffmpeg returned no image".to_string());
    }
    Ok(output.stdout)
}

fn live_page(camera_id: i64) -> String {
    format!(
        "<!doctype html><html dir=\"rtl\" lang=\"ar\"><head><meta charset=\"utf-8\">\
         <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\
         <title>Ø§Ù„Ø¹Ù…éØ±Ø© {camera_id}</title></head>\
         <body style=\"margin:0;background:#000;display:flex;align-items:center;justify-content:center;min-height:100vh\">\
         <img id=\"snap\" alt=\"camera {camera_id}\" style=\"max-width:100%;max-height:100vh\" \
         src=\"/api/cameras/{camera_id}/snapshot?t=0\">\
         <script>setInterval(function(){var img=document.getElementById('snap');\
         img.src='/api/cameras/{camera_id}/snapshot?t='+Date.now();},2000);</script>\
         </body></html>"
    )
}

// ------------------------- Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ -------------------------

#[derive(Debug, Deserialize)]
struct AnalyzeRequest {
    #[serde(default)]
    prompt: String,
    #[serde(default)]
    input: String,
    #[serde(default)]
    image_base64: Option<String>,
}

fn analyze(cfg: &Config, body: &str) -> Result<String, String> {
    let req: AnalyzeRequest =
        serde_json::from_str(body).map_err(|err| format!("invalid JSON body: {err}"))?;
    let provider = cfg.ai.provider.trim().to_lowercase();
    if provider.is_empty() || provider == "none" {
        return Err"Š
            "AI provider is not configured on the server (set [ai] provider in config.toml)"
                .to_string(),
        );
    }
    let prompt = if req.prompt.trim().is_empty() {
        "Ø­Ù„Ù‘Ù„ ØµÙˆØ±Ø©/Ø­Ø§Ù„Ø© Ù…Ø¹ÙƒØ¨Ø¥ Ø§Ù„Ù…Ø°Ø§ÙƒØ±Ø© ÙˆÙ‚Ø¯Ù‘Ù… Ù…Ù„Ø«¢ÖbŸf,ƒfb×f+bÇbŸf,ƒfb¿f+b¿b¤¸ˆ¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ô•±Í”ì(€€€€€€€É•Ä¹ÁÉ½µÁĞ¹±½¹” ¤(€€€ôì(€€€±•Ğ±¥•¹Ğ€ôÉ•ÅÕ•ÍĞèé‰±½­¥¹œèé±¥•¹Ğèé‰Õ¥±‘•È ¤(€€€€€€€€¹Ñ¥µ•½ÕĞ¡ÕÉ…Ñ¥½¸èé™É½µ}Í•Ì äÀ¤¤(€€€€€€€€¹‰Õ¥± ¤(€€€€€€€€¹µ…Á}•ÉÈ¡ñ•ÉÉğ•ÉÈ¹Ñ½}ÍÑÉ¥¹œ ¤¤üì(€€€µ…Ñ ÁÉ½Ù¥‘•È¹…Í}ÍÑÈ ¤ì(€€€€€€€€‰½Á•¹…¤ˆğ€‰±½Õ‘}½Á•¹…¤ˆğ€‰½Á•¹…¤µ½µÁ…Ñ¥‰±”ˆ€ôøì(€€€€€€€€€€€…¹…±åé•}½Á•¹…¤¡™œ°€™±¥•¹Ğ°€™ÁÉ½µÁĞ°€™É•Ä¤(€€€€€€€ô(€€€€€€€€‰•µ¥¹¤ˆğ€‰±½Õ‘}•µ¥¹¤ˆğ€‰½½±”ˆ€ôø…¹…±åé•}•µ¥¹¤¡™œ°€™±¥•¹Ğ°€™ÁÉ½µÁĞ°€™É•Ä¤°(€€€€€€€½Ñ¡•È€ôøÉÈ¡™½Éµ…Ğ„ ‰Õ¹­¹½İ¸$ÁÉ½Ù¥‘•Èèí½Ñ¡•Éôˆ¤¤°(€€€ô)ô()™¸…¹…±åé•}½Á•¹…¤ (€€€™œè€™½¹™¥œ°(€€€±¥•¹Ğè€™É•ÅÕ•ÍĞèé‰±½­¥¹œèé±¥•¹Ğ°(€€€ÁÉ½µÁĞè€™ÍÑÈ°(€€€É•Äè€™¹…±åé•I•ÅÕ•ÍĞ°(¤€´øI•ÍÕ±ĞñMÑÉ¥¹œ°MÑÉ¥¹œøì(€€€±•Ğ‰…Í”€ô¥˜™œ¹…¤¹‰…Í•}ÕÉ°¹ÑÉ¥´ ¤¹¥Í}•µÁÑä ¤ì(€€€€€€€€‰¡ÑÑÁÌè¼½…Á¤¹½Á•¹…¤¹½´½ØÄˆ¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ô•±Í”ì(€€€€€€€™œ¹…¤¹‰…Í•}ÕÉ°¹ÑÉ¥´ ¤¹ÑÉ¥µ}•¹‘}µ…Ñ¡•Ì œ¼œ¤¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ôì(€€€±•Ğµ½‘•°€ô¥˜™œ¹…¤¹µ½‘•°¹ÑÉ¥´ ¤¹¥Í}•µÁÑä ¤ì(€€€€€€€€‰ÁĞ´Ñ¼µµ¥¹¤ˆ¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ô•±Í”ì(€€€€€€€™œ¹…¤¹µ½‘•°¹ÑÉ¥´ ¤¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ôì(€€€±•ĞÑ•áĞ€ô™½Éµ…Ğ„ ‰íÁÉ½µÁÑõq¹q¹íôˆ°É•Ä¹¥¹ÁÕĞ¤ì(€€€±•Ğ½¹Ñ•¹ĞèY…±Õ”€ôµ…Ñ É•Ä¹¥µ…•}‰…Í”ØĞ¹…Í}‘•É•˜ ¤ì(€€€€€€€M½µ”¡¥µ…”¤¥˜€…¥µ…”¹¥Í}•µÁÑä ¤€ôø©Í½¸„¡l(€€€€€€€€€€€ì€‰ÑåÁ”ˆè€‰Ñ•áĞˆ°€‰Ñ•áĞˆèÑ•áĞô°(€€€€€€€€€€€ì€‰ÑåÁ”ˆè€‰¥µ…•}ÕÉ°ˆ°€‰¥µ…•}ÕÉ°ˆèì€‰ÕÉ°ˆè™½Éµ…Ğ„ ‰‘…Ñ„é¥µ…”½©Á•œí‰…Í”ØĞ±í¥µ…•ôˆ¤ôô(€€€€€€€t¤°(€€€€€€€|€ôøY…±Õ”èéMÑÉ¥¹œ¡Ñ•áĞ¤°(€€€ôì(€€€±•ĞÁ…å±½…€ô©Í½¸„¡ì(€€€€€€€€‰µ½‘•°ˆèµ½‘•°°(€€€€€€€€‰µ•ÍÍ…•Ìˆèlì€‰É½±”ˆè€‰ÕÍ•Èˆ°€‰½¹Ñ•¹Ğˆè½¹Ñ•¹Ğôt(€€€ô¤ì(€€€±•ĞÉ•ÍÁ½¹Í”€ô±¥•¹Ğ(€€€€€€€€¹Á½ÍĞ¡™½Éµ…Ğ„ ‰í‰…Í•ô½¡…Ğ½½µÁ±•Ñ¥½¹Ìˆ¤¤(€€€€€€€€¹‰•…É•É}…ÕÑ ¡™œ¹…¤¹…Á¥}­•ä¹ÑÉ¥´ ¤¤(€€€€€€€€¹©Í½¸ ™Á…å±½…¤(€€€€€€€€¹Í•¹ ¤(€€€€€€€€¹µ…Á}•ÉÈ¡ñ•ÉÉğ™½Éµ…Ğ„ ‰ÁÉ½Ù¥‘•ÈÉ•ÅÕ•ÍĞ™…¥±•èí•ÉÉôˆ¤¤üì(€€€±•ĞÍÑ…ÑÕÌ€ôÉ•ÍÁ½¹Í”¹ÍÑ…ÑÕÌ ¤ì(€€€±•ĞÑ•áÑ}‰½‘ä€ôÉ•ÍÁ½¹Í”¹Ñ•áĞ ¤¹µ…Á}•ÉÈ¡ñ•ÉÉğ•ÉÈ¹Ñ½}ÍÑÉ¥¹œ ¤¤üì(€€€¥˜€…ÍÑ…ÑÕÌ¹¥Í}ÍÕ•ÍÌ ¤ì(€€€€€€€É•ÑÕÉ¸ÉÈ¡™½Éµ…Ğ„ ‰ÁÉ½Ù¥‘•È•ÉÉ½ÈíÍÑ…ÑÕÍôèíÑ•áÑ}‰½‘åôˆ¤¤ì(€€€ô(€€€±•ĞÙ…±Õ”èY…±Õ”€ô(€€€€€€€Í•É‘•}©Í½¸èé™É½µ}ÍÑÈ ™Ñ•áÑ}‰½‘ä¤¹µ…Á}•ÉÈ¡ñ•ÉÉğ™½Éµ…Ğ„ ‰‰…ÁÉ½Ù¥‘•È)M=8èí•ÉÉôˆ¤¤üì(€€€Ù…±Õ•l‰¡½¥•Ì‰ulÁul‰µ•ÍÍ…”‰ul‰½¹Ñ•¹Ğ‰t(€€€€€€€€¹…Í}ÍÑÈ ¤(€€€€€€€€¹µ…À¡ñÍğÌ¹Ñ½}ÍÑÉ¥¹œ ¤¤(€€€€€€€€¹½­}½É}•±Í”¡ñğ€‰Õ¹•áÁ•Ñ•ÁÉ½Ù¥‘•ÈÉ•ÍÁ½¹Í”ˆ¹Ñ½}ÍÑÉ¥¹œ ¤¤)ô()™¸…¹…±åé•}•µ¥¹¤ (€€€™œè€™½¹™¥œ°(€€€±¥•¹Ğè€™É•Åİ•ÍĞèé‰±½­¥¹œèé±¥•¹Ğ°(€€€ÁÉ½µÁĞè€™ÍÑÈ°(€€€É•Äè€™¹…±åé•I•ÅÕ•ÍĞ°(¤€´øI•ÍÕ±ĞñMÑÉ¥¹œ°MÑÉ¥¹œøì(€€€±•Ğ‰…Í”€ô¥˜™œ¹…¤¹‰…Í•}ÕÉ°¹ÑÉ¥´ ¤¹¥Í}•µÁÑä ¤ì(€€€€€€€€‰¡ÑÑÁÌè¼½•¹•É…Ñ¥Ù•±…¹Õ…”¹½½±•…Á¥Ì¹½´½ØÅ‰•Ñ„ˆ¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ô•±Í”ì(€€€€€€€™œ¹…¤¹‰…Í•}ÕÉ°¹ÑÉ¥´ ¤¹ÑÉ¥µ}•¹‘}µ…Ñ¡•Ì œ¼œ¤¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ôì(€€€±•Ğµ½‘•°€ô¥˜™œ¹…¤¹µ½‘•°¹ÑÉ¥´ ¤¹¥Í}•µÁÑä ¤ì(€€€€€€€€‰•µ¥¹¤´Ä¸Ôµ™±…Í ˆ¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ô•±Í”ì(€€€€€€€™œ¹…¤¹µ½‘•°¹ÑÉ¥´ ¤¹Ñ½}ÍÑÉ¥¹œ ¤(€€€ôì(€€€±•ĞÑ•áĞ€ô™½Éµ…Ğ„ ‰íÁÉ½µÁÑõq¹q¹íôˆ°É•Ä¹¥¹ÁÕĞ¤ì(€€€±•ĞµÕĞÁ…ÉÑÌ€ôÙ•Œ…m©Í½¸„¡ì€‰Ñ•áĞˆèÑ•áĞô¥tì(€€€¥˜±•ĞM½µ”¡¥µ…”¤€ôÉ•Ä¹¥µ…•}‰…Í”ØĞ¹…Í}‘•É•˜ ¤ì(€€€€€€€¥˜€…¥µ…”¹¥Í}•µÁÑä ¤ì(€€€€€€€€€€€Á…ÉÑÌ¹ÁÕÍ ¡©Í½¸„¡ì(€€€€€€€€€€€€€€€€‰¥¹±¥¹•}‘…Ñ„ˆèì€‰µ¥µ•}ÑåÁ”ˆè€‰¥µ…”½©Á•œˆ°€‰‘…Ñ„ˆè¥µ…”ô(€€€€€€€€€€€ô¤¤ì(€€€€€€€ô(€€€ô(€€€±•ĞÁ…å±½…€ô©Í½¸„¡ì€‰½¹Ñ•¹ÑÌˆèlì€‰Á…ÉÑÌˆèÁ…ÉÑÌôtô¤ì(€€€±•ĞÕÉ°€ô™½Éµ…Ğ„ (€€€€€€€€‰í‰…Í•ô½µ½‘•±Ì½íµ½‘•±ôé•¹•É…Ñ•½¹Ñ•¹Ğı­•äõíôˆ°(€€€€€€€™œ¹…¤¹…Á¥}­•ä¹ÑÉ¥´ ¤(€€€€¤ì(€€€±•ĞÉ•ÍÁ½¹Í”€ô±¥•¹Ğ(€€€€€€€€¹Á½ÍĞ¡ÕÉ°¤(€€€€€€€€¹©Í½¸ ™Á…å±½…¤(€€€€€€€€¹Í•¹ ¤(€€€€€€€€¹µ…Á}•ÉÈ¡ñ•ÉÉğ™½Éµ…Ğ„ ‰ÁÉ½Ù¥‘•ÈÉ•ÅÕ•ÍĞ™…¥±•èí•ÉÉôˆ¤¤üì(€€€±•ĞÍÑ…ÑÕÌ€ôÉ•ÍÁ½¹Í”¹ÍÑ…ÑÕÌ ¤ì(€€€±•ĞÑ•áÑ}‰½‘ä€ôÉ•ÍÁ½¹Í”¹Ñ•áĞ ¤¹µ…Á}•ÉÈ¡ñ•ÉÉğ•ÉÈ¹Ñ½}ÍÑÉ¥¹œ ¤¤üì(€€€¥˜€…ÍÑ…ÑÕÌ¹¥Í}ÍÕ•ÍÌ ¤ì(€€€€€€€É•ÑÕÉ¸ÉÈ¡™½Éµ…Ğ„ ‰ÁÉ½Ù¥‘•È•ÉÉ½ÈíÍÑ…ÑÕÍôèíÑ•áÑ}‰½‘åôˆ¤¤ì(€€€ô(€€€±•ĞÙ…±Õ”èY…±Õ”€ô(€€€€€€€Í•É‘•}©Í½¸èé™É½µ}ÍÑÈ ™Ñ•áÑ}‰½‘ä¤¹µ…Á}•ÉÈ¡ñ•ÉÉğ™½Éµ…Ğ„ ‰‰…ÁÉ½Ù¥‘•È)M=8èí•ÉÉôˆ¤¤üì(€€€Ù…±Õ•l‰…¹‘¥‘…Ñ•Ì‰ulÁul‰½¹Ñ•¹Ğ‰ul‰Á…ÉÑÌ‰ulÁul‰Ñ•áĞ‰t(€€€€€€€€¹…Í}ÍÑÈ ¤(€€€€€€€€¹µ…À¡ñÍğÌ¹Ñ½}ÍÑÉ¥¹œ ¤¤(€€€€€€€€¹½­}½É}•±Í”¡ñğ€‰Õ¹•áÁ•Ñ•ÁÉ½Ù¥‘•ÈÉ•ÍÁ½¹Í”ˆ¹Ñ½}ÍÑÉ¥¹œ ¤¤)ô(