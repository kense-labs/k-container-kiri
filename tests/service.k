import std;
import os;
import net;
fn send(peer: i64, code: i64, body: const u8[:]) {
    let resp = str("HTTP/1.1 ", code, " Reply\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: ", body.len, "\r\n\r\n", body);
    assert(net::write_all(peer, resp));
}
fn main() {
    let l = net::listen_tcp("127.0.0.1", 0); assert(l > 0); defer net::close(l);
    print(net::local_port(l)); flush_stdout();
    let digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    var live = false; var running = false; var created = 0;
    for i in 12 {
        let peer = net::accept(l, 7000); assert(peer > 0); defer net::close(peer); assert(net::set_timeout(peer, 3000, 3000));
        var req = str(""); while find(req, "\r\n\r\n") < 0 { assert(net::read(peer, req, 4096) > 0); }
        if i == 0 { assert(starts_with(req, "GET /version ")); send(peer, 200, "{\"KiriVersion\":\"test-1\"}"); }
        else if i == 1 { assert(starts_with(req, "GET /version ")); send(peer, 200, "{\"Version\":\"other\"}"); }
        else if starts_with(req, "GET /images/") {
            let body = str("{\"Id\":\"", digest, "\",\"RootFS\":{\"Layers\":[\"", digest, "\"]}}"); send(peer, 200, body);
        } else if starts_with(req, "POST /containers/create ") {
            assert(!live); while find(req, "}") < 0 { assert(net::read(peer, req, 4096) > 0); }
            assert(find(req, digest) >= 0); live = true; created += 1; send(peer, 201, "{\"Id\":\"abc123\"}");
        } else if starts_with(req, "POST /containers/abc123/start ") {
            assert(live && !running); running = created == 1; send(peer, if running { 204 } else { 500 }, "");
        } else if starts_with(req, "POST /containers/abc123/wait ") {
            assert(running); send(peer, 200, "{\"StatusCode\":0}");
        } else if starts_with(req, "POST /containers/abc123/stop?") {
            assert(running); running = false; send(peer, 204, "");
        } else {
            assert(starts_with(req, "DELETE /containers/abc123?force=true") && live && !running);
            live = false; send(peer, 204, "");
        }
    }
    assert(!live && !running && created == 2);
}
