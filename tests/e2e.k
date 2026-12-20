import std;
import container_kiri from "..";
import container_kiri.internal.val;
import container_kiri.internal.kiri;
import container_kiri.internal.http;
import net;
import os;
fn main() {
    let server = proc_spawn_ex("k\0run\0tests/service.k\0\0", "", "", true, "", true, false); assert(server > 0); defer proc_close(server);
    var port = str(""); for tick in 500 { let flags = proc_poll(server, 20); if (flags & 1) != 0 { let n = proc_read_out(server, port, 80); if n > 0 && contains(port, 10) { break; } } }
    assert(port.len > 0);
    let uri = str("tcp://127.0.0.1:", trim(port));
    var engine = container_kiri::Engine { .. };
    assert(container_kiri::connect_kiri(uri, engine) == 0 && engine.version[..] == "test-1");
    assert(container_kiri::connect_kiri(uri, engine) == 3 && engine.version[..] == "test-1");
    let image = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    var status: i64 = 99;
    assert(container_kiri::run_once(engine, image, status) == 0 && status == 0);
    status = 17; let failure = container_kiri::run_once(engine, image, status);
    assert(container_kiri::kiri_diagnostic(failure) == "start failed" && status == 17);
    assert(proc_wait(server) == 0);
    exercise_val_and_http();
    print("E2E OK");
}
fn exercise_val_and_http() {
    var vp = val::Pool { .. };
    let rich = "{\"a\":null,\"b\":true,\"c\":false,\"d\":-7,\"e\":1.5,\"f\":1.0,\"g\":[],\"h\":[1,2],\"i\":{},\"s\":\"\\\"\\\\\\/\\b\\f\\n\\r\\t\\u0041\\u00e9\\u4e2d\\uD83D\\uDE00\"}";
    let rid, rerr = val::parse_json(vp, rich);
    assert(rid >= 0 && rerr.len == 0);
    let bads = ["", "\"", "\"\\", "\"\\x\"", "\"\\u12\"", "\"\\uGGGG\"", "\"\x01\"", "{1}", "{\"a\"1}", "{\"a\":1", "{\"a\":1 2}", "{\"a\":@}", "[1", "[1 2]", "[@]", "-", "@", "1 2"];
    for b in bads { let bid, berr = val::parse_json(vp, b); assert(bid < 0 && berr.len > 0); }
    let dup_id, dup_err = val::parse_json(vp, "{\"a\":1,\"a\":2}"); assert(dup_id >= 0 && dup_err.len == 0);
    let empty_sp = val::intern(vp, ""); assert(empty_sp.len == 0);
    assert(val::as_str(vp, rid).len == 0 && val::as_str(vp, -1).len == 0);
    let harr = val::obj_get(vp, rid, "h");
    assert(val::arr_get(vp, harr, 1) >= 0 && val::arr_get(vp, harr, 99) == -1 && val::arr_get(vp, -1, 0) == -1);
    assert(val::obj_get_int(vp, rid, "e", 0) == 1 && val::obj_get_int(vp, rid, "a", 77) == 77);
    let sid, serr = val::parse_json(vp, "{\"n\":\"42\",\"bad\":\"x\"}"); assert(sid >= 0 && serr.len == 0);
    assert(val::obj_get_int(vp, sid, "n", 0) == 42 && val::obj_get_int(vp, sid, "bad", 9) == 9);
    assert(val::find_fold("Hello", "") == 0 && val::find_fold("a", "long") == -1 && val::find_fold("Hello", "ELL") == 1 && val::find_fold("Hello", "xyz") == -1 && val::find_fold("abx", "abc") == -1);
    // Endpoint parsing and unix/pipe connect error paths.
    let ep1, ok1 = kiri::parse_endpoint("npipe:////./pipe/kiri_test"); assert(ok1 && ep1.is_pipe);
    assert(kiri::connect(ep1) <= 0);
    let ep2, ok2 = kiri::parse_endpoint("\\\\.\\pipe\\kiri_test"); assert(ok2 && ep2.is_pipe);
    let ep3, ok3 = kiri::parse_endpoint("unix:///tmp/nonexistent-kiri-test.sock"); assert(ok3 && ep3.is_unix);
    assert(kiri::connect(ep3) <= 0);
    let ep4, ok4 = kiri::parse_endpoint("tcp://127.0.0.1"); assert(ok4 && ep4.tcp_port == 2375);
    let ep5, ok5 = kiri::parse_endpoint("/tmp/nonexistent-kiri-test.sock"); assert(ok5 && ep5.is_unix);
    let ep6, ok6 = kiri::parse_endpoint("bad://x"); assert(!ok6);
    // HTTP chunked, split Content-Length, EOF-delimited, early-EOF, and extra_headers paths.
    var chk = str("");
    assert(http::decode_chunked("5;ext=1\r\nhello\r\n0\r\n\r\n", chk) && chk[..] == "hello");
    assert(!http::decode_chunked("5", chk) && !http::decode_chunked("zz\r\n", chk) && !http::decode_chunked("5\r\nhi", chk));
    assert(http::decode_chunked("5\r\nhello\r\n", chk));
    let l = net::listen_tcp("127.0.0.1", 0); assert(l > 0); defer net::close(l);
    let p = net::local_port(l);
    let responses = [
        "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5;ext=1\r\nhello\r\n0\r\n\r\n",
        "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n",
        "HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nhello",
        "HTTP/1.1 200 OK\r\n\r\nrawbody",
        "HTTP/1.1 200",
    ];
    for idx in responses.len {
        let c = net::connect_tcp("127.0.0.1", p, 1000); assert(c > 0);
        let peer = net::accept(l, 1000); assert(peer > 0);
        assert(net::write_all(peer, responses[idx]));
        net::close(peer);
        var rh = str(""); var rb = str("");
        let code = http::request_on_sock(c, "GET", "/t", "localhost", "", "X-Test: 1", "", rh, rb);
        net::close(c);
        if idx == 4 { assert(code == -1); } else { assert(code == 200); }
    }
}
