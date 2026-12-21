namespace container_kiri;
import std;
import .internal.kiri;
import .internal.val;
struct Engine { endpoint: kiri::Endpoint = kiri::Endpoint { .. }, version: u8[..128] = "" }
inline fn kiri_diagnostic(rc: i64) -> const u8[:] {
    let errors = ["ok", "invalid endpoint", "transport error", "not a Kiri engine", "invalid image", "create failed", "start failed", "wait failed", "cleanup failed"];
    if rc < 0 || rc >= errors.len { return "unknown error"; } return errors[rc];
}
fn recognize(code: i64, body: const u8[:], out: Engine&) -> i64 {
    if code != 200 { return 2; }
    var p = val::Pool { .. }; let obj, err = val::parse_json(p, body);
    if obj < 0 || err.len > 0 { return 3; }
    let version = val::obj_get_str(p, obj, "KiriVersion");
    if version.len == 0 || version.len > 128 { return 3; }
    out.version = version; return 0;
}
inline fn request(engine: const Engine&, method: const u8[:], path: const u8[:], payload: const u8[:], data: u8[>..]&) -> i64 {
    var headers = str(""); data.clear();
    return kiri::api_request(engine.endpoint, method, path, "application/json", "", payload, headers, data);
}
fn connect_kiri(uri: const u8[:], out: Engine&) -> i64 {
    if uri.len > 512 || contains(uri, 0) || contains(uri, 10) || contains(uri, 13) { return 1; }
    let ep, ok = kiri::parse_endpoint(uri); if !ok { return 1; }
    if !ep.is_unix && !ep.is_pipe && ep.tcp_host[..] != "127.0.0.1" && ep.tcp_host[..] != "localhost" { return 1; }
    var candidate = Engine { endpoint: ep, .. }; var data = str("");
    let code = request(candidate, "GET", "/version", "", data);
    let rc = recognize(code, data, candidate); if rc == 0 { out = candidate; } return rc;
}
fn digest(id: const u8[:]) -> bool {
    if id.len != 71 || !starts_with(id, "sha256:") { return false; }
    for c in id[7..] { if !ascii::is_digit(c) && (c < 'a' || c > 'f') { return false; } }
    return true;
}
fn run_once(engine: const Engine&, image: const u8[:], status: i64&) -> i64 {
    if engine.version.len == 0 || !digest(image) { return 4; }
    var data = str(""); let path = str("/images/", image, "/json");
    if request(engine, "GET", path, "", data) != 200 { return 4; }
    var p = val::Pool { .. }; let info, err = val::parse_json(p, data);
    if info < 0 || err.len > 0 || val::obj_get_str(p, info, "Id") != image { return 4; }
    let layers = val::obj_get(p, val::obj_get(p, info, "RootFS"), "Layers");
    if layers < 0 || p.vals[layers].kind != val::KIND_ARR { return 4; }
    for i in val::arr_len(p, layers) { if !digest(val::as_str(p, val::arr_get(p, layers, i))) { return 4; } }
    let config = str("{\"Image\":\"", image, "\",\"NetworkDisabled\":true}");
    if request(engine, "POST", "/containers/create", config, data) != 201 { return 5; }
    let obj, bad = val::parse_json(p, data); if obj < 0 || bad.len > 0 { return 5; }
    let id = val::obj_get_str(p, obj, "Id"); if id.len == 0 || id.len > 64 { return 5; }
    for c in id { if ascii::hex_value(c) < 0 { return 5; } }
    let prefix = str("/containers/", id); let start = str(prefix, "/start"); let wait = str(prefix, "/wait");
    let stop = str(prefix, "/stop?t=2"); let remove = str(prefix, "?force=true&v=true");
    var rc = 6; var result: i64 = -1;
    if request(engine, "POST", start, "", data) == 204 {
        rc = 7;
        if request(engine, "POST", wait, "", data) == 200 {
            let reply, problem = val::parse_json(p, data);
            if reply >= 0 && problem.len == 0 { result = val::obj_get_int(p, reply, "StatusCode", -1); if result >= 0 { rc = 0; } }
        }
        let stopped = request(engine, "POST", stop, "", data);
        if stopped != 204 && stopped != 304 { rc = 8; }
    }
    let removed = request(engine, "DELETE", remove, "", data);
    return complete(rc, removed, result, status);
}
inline fn complete(rc: i64, removed: i64, result: i64, status: i64&) -> i64 {
    if removed != 204 { return 8; }
    if rc == 0 && result < 0 { return 7; }
    if rc == 0 { status = result; } return rc;
}
