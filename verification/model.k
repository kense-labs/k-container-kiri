import std;
import container_kiri from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var k = 0;
    for http in [200, 204, 400, 500] {
        for size in 131 {
            var ver = str(""); for i in size { ver.push('x'); }
            let body = str("{\"KiriVersion\":\"", ver, "\"}");
            var engine = container_kiri::Engine { version: "prior", .. };
            let ok = container_kiri::recognize(http, body, engine) == 0;
            law(k, http == 200 && size >= 1 && size <= 128, ok, if ok { engine.version[..] == ver[..] } else { engine.version[..] == "prior" }); k += 1;
        }
    }
    for rc in [0, 6, 7, 8] { for removed in [200, 204, 404, 500] { for code in [-1, 0, 42] {
        var status: i64 = 99;
        let ok = container_kiri::complete(rc, removed, code, status) == 0;
        let want = rc == 0 && removed == 204 && code >= 0;
        law(k, want, ok, status == (if want { code } else { 99 })); k += 1;
    } } }
}
