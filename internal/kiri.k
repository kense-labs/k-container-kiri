namespace kiri;

import std;
import os;
import net;
import .val;
import .http;

struct Endpoint {
    is_unix:   bool      = true,
    is_pipe:   bool      = false,
    unix_path: u8[..512] = "",
    tcp_host:  u8[..256] = "",
    tcp_port:  i32       = 2375,
    raw_uri:   u8[..512] = "",
}

fn parse_endpoint(uri: const u8[:]) -> Endpoint, bool {
    var ep = Endpoint { .. };
    if uri.len == 0 { return ep, false; }
    if uri.len <= 512 { ep.raw_uri.append(uri); }
    if starts_with(uri, "npipe://") {
        var p = uri[8..];
        // Normalize npipe:////./pipe/kiri -> \\.\pipe\kiri
        var np: u8[>..] = [];
        for c in p {
            if c == '/' { np.push('\\'); } else { np.push(c); }
        }
        if np.len == 0 || np.len > 512 { return ep, false; }
        ep.is_unix = false;
        ep.is_pipe = true;
        ep.unix_path.append(np);
        return ep, true;
    }
    if starts_with(uri, "\\\\.\\pipe\\") {
        if uri.len > 512 { return ep, false; }
        ep.is_unix = false;
        ep.is_pipe = true;
        ep.unix_path.append(uri);
        return ep, true;
    }
    if starts_with(uri, "unix://") {
        let p = uri[7..];
        if p.len == 0 || p[0] != '/' || p.len > 512 { return ep, false; }
        ep.is_unix = true;
        ep.is_pipe = false;
        ep.unix_path.append(p);
        return ep, true;
    }
    if starts_with(uri, "tcp://") || starts_with(uri, "http://") {
        let off = if starts_with(uri, "tcp://") { 6 } else { 7 };
        let rest = uri[off..];
        let colon = rfind(rest, ":");
        if colon > 0 {
            let host = rest[..colon];
            let port, ok = parse_int(rest[colon + 1..], 10);
            if !ok || port < 1 || port > 65535 || host.len > 256 { return ep, false; }
            ep.is_unix = false;
            ep.tcp_host.append(host);
            ep.tcp_port = port as! i32;
            return ep, true;
        }
        if rest.len == 0 || rest.len > 256 { return ep, false; }
        ep.is_unix = false;
        ep.tcp_host.append(rest);
        ep.tcp_port = 2375;
        return ep, true;
    }
    if starts_with(uri, "/") {
        if uri.len > 512 { return ep, false; }
        ep.is_unix = true;
        ep.unix_path.append(uri);
        ep.raw_uri.clear();
        if uri.len + 7 <= 512 {
            ep.raw_uri.append("unix://");
            ep.raw_uri.append(uri);
        }
        return ep, true;
    }
    return ep, false;
}

fn connect(ep: const Endpoint&) -> i64 {
    if ep.is_pipe {
        return net::connect_pipe(ep.unix_path[..], 10000);
    }
    if ep.is_unix {
        return net::connect_unix(ep.unix_path[..]);
    }
    return net::connect_tcp(ep.tcp_host[..], ep.tcp_port, 10000);
}

inline fn api_request(ep: const Endpoint&, method: const u8[:], path: const u8[:],
               content_type: const u8[:], extra_headers: const u8[:], body: const u8[:],
               resp_headers: u8[>..]&, resp_body: u8[>..]&) -> i32 {
    let sock = connect(ep);
    if sock <= 0 { return -1; }
    defer net::close(sock);
    if !net::set_timeout(sock, 5000, 5000) { return -1; }
    let host = if ep.is_unix || ep.is_pipe { "localhost" } else { ep.tcp_host[..] };
    return http::request_on_sock(sock, method, path, host, content_type, extra_headers, body, resp_headers, resp_body);
}
