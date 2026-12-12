import std;
import container_kiri from "..";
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
    assert(proc_wait(server) == 0); print("E2E OK");
}
