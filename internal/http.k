namespace http;

import std;
import net;
import .val;

// ---- URL encoding / decoding ----

inline fn is_unreserved(c: u8) -> bool {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~';
}

fn url_encode(s: const u8[:], out: u8[>..]&) {
    let hex = "0123456789ABCDEF";
    for c in s {
        if is_unreserved(c) {
            out.push(c);
        } else {
            out.push('%');
            out.push(hex[(c >> 4)]);
            out.push(hex[(c & 15)]);
        }
    }
}

inline fn hex_val(c: u8) -> i32 {
    if c >= '0' && c <= '9' { return c - '0'; }
    if c >= 'a' && c <= 'f' { return c - 'a' + 10; }
    if c >= 'A' && c <= 'F' { return c - 'A' + 10; }
    return -1;
}

fn url_decode(s: const u8[:], out: u8[>..]&) {
    var i: i64 = 0;
    while i < s.len {
        if s[i] == '%' && i + 2 < s.len {
            let hi = hex_val(s[i + 1]);
            let lo = hex_val(s[i + 2]);
            if hi >= 0 && lo >= 0 {
                out.push(((hi << 4) | lo) as! u8);
                i += 3;
                continue;
            }
        }
        if s[i] == '+' {
            out.push(' ');
        } else {
            out.push(s[i]);
        }
        i += 1;
    }
}

fn url_decode_path(s: const u8[:], out: u8[>..]&) {
    var i: i64 = 0;
    while i < s.len {
        if s[i] == '%' && i + 2 < s.len {
            let hi = hex_val(s[i + 1]);
            let lo = hex_val(s[i + 2]);
            if hi >= 0 && lo >= 0 {
                out.push(((hi << 4) | lo) as! u8);
                i += 3;
                continue;
            }
        }
        out.push(s[i]);
        i += 1;
    }
}

// Find query parameter `name` in raw query string (after '?'), URL-decoded into `out`.
fn query_get(query: const u8[:], name: const u8[:], out: u8[>..]&) -> bool {
    var pos: i64 = 0;
    while pos <= query.len {
        var amp = find(query[pos..], "&");
        let end = if amp < 0 { query.len } else { pos + amp };
        let part = query[pos..end];
        let eq = find(part, "=");
        if eq >= 0 {
            var k: u8[>..] = [];
            url_decode(part[..eq], k);
            if k == name {
                url_decode(part[eq + 1..], out);
                return true;
            }
        } else if part == name {
            return true;
        }
        if amp < 0 { break; }
        pos = end + 1;
    }
    return false;
}

// Case-insensitive header lookup in raw header block (`Key: Value\r\n...`).
fn header_get(headers: const u8[:], name: const u8[:]) -> const u8[:] {
    var pos: i64 = 0;
    while pos < headers.len {
        var nl = find(headers[pos..], "\n");
        let end = if nl < 0 { headers.len } else { pos + nl };
        var line = headers[pos..end];
        if line.len > 0 && line[line.len - 1] == '\r' { line = line[..line.len - 1]; }
        let colon = find(line, ":");
        if colon > 0 {
            let k = trim(line[..colon]);
            if val::eq_fold(k, name) {
                return trim(line[colon + 1..]);
            }
        }
        if nl < 0 { break; }
        pos = end + 1;
    }
    return "";
}

// Decode HTTP/1.1 chunked transfer body into `out`. Returns false if truncated/malformed.
fn decode_chunked(raw: const u8[:], out: u8[>..]&) -> bool {
    var pos: i64 = 0;
    while pos < raw.len {
        let crlf = find(raw[pos..], "\r\n");
        if crlf < 0 { return false; }
        var size_line = raw[pos..pos + crlf];
        let semi = find(size_line, ";");
        if semi >= 0 { size_line = size_line[..semi]; }
        let sz, ok = parse_int(trim(size_line), 16);
        if !ok || sz < 0 { return false; }
        pos = pos + crlf + 2;
        if sz == 0 { return true; }
        if pos + sz > raw.len { return false; }
        out.append(raw[pos..pos + sz]);
        pos += sz;
        if pos + 2 <= raw.len && raw[pos] == '\r' && raw[pos + 1] == '\n' {
            pos += 2;
        }
    }
    return true;
}

// ---- HTTP/1.1 Client ----

// Read HTTP response headers and body from connected socket `sock` (assumes Connection: close or Content-Length/chunked).
// Returns HTTP status code, or -1 on network/protocol error.
fn read_response(sock: i64, resp_headers: u8[>..]&, resp_body: u8[>..]&) -> i32 {
    var raw:     u8[>..] = [];
    var hdr_end: i64     = -1;
    loop {
        let n = net::read(sock, raw, 65536);
        if n < 0 { return -1; }
        let idx = find(raw, "\r\n\r\n");
        if idx >= 0 {
            hdr_end = idx;
            break;
        }
        if n == 0 { break; }
    }
    if hdr_end < 0 { return -1; }

    let status_end = find(raw[..hdr_end], "\r\n");
    let status_line = if status_end < 0 { raw[..hdr_end] } else { raw[..status_end] };
    // Parse "HTTP/1.x NNN ..."
    let sp1 = find(status_line, " ");
    if sp1 < 0 { return -1; }
    let rest = trim_start(status_line[sp1 + 1..]);
    let sp2 = find(rest, " ");
    let code_s = if sp2 < 0 { rest } else { rest[..sp2] };
    let code, ok = parse_int(code_s, 10);
    if !ok { return -1; }

    if status_end >= 0 && status_end + 2 <= hdr_end {
        resp_headers.append(raw[status_end + 2..hdr_end]);
    }
    let body_start = hdr_end + 4;

    // 100 Continue -> skip and read next response? (Rare unless Expect: 100-continue sent)
    if code == 204 || code == 304 {
        return code as! i32;
    }

    let te = header_get(resp_headers, "Transfer-Encoding");
    let cl_s = header_get(resp_headers, "Content-Length");

    if val::find_fold(te, "chunked") >= 0 {
        // Read until chunked terminator "0\r\n\r\n" or EOF
        loop {
            if raw.len >= body_start + 5 && raw[raw.len - 5..] == "0\r\n\r\n" {
                // Verify by attempting decode? Just check carefully on EOF or complete parse
                var tmp: u8[>..] = [];
                if decode_chunked(raw[body_start..], tmp) {
                    resp_body.append(tmp);
                    return code as! i32;
                }
            }
            let n = net::read(sock, raw, 65536);
            if n <= 0 { break; }
        }
        let _ = decode_chunked(raw[body_start..], resp_body);
        return code as! i32;
    }

    if cl_s.len > 0 {
        let cl, cl_ok = parse_int(cl_s, 10);
        if cl_ok && cl >= 0 {
            let target = body_start + cl;
            while raw.len < target {
                let want = target - raw.len;
                let n = net::read(sock, raw, if want > 65536 { 65536 } else { want });
                if n <= 0 { break; }
            }
            let avail = if raw.len > target { target } else { raw.len };
            if avail > body_start {
                resp_body.append(raw[body_start..avail]);
            }
            return code as! i32;
        }
    }

    // No Content-Length and not chunked (e.g. Docker hijacked stream or Connection: close) -> read until EOF
    loop {
        let n = net::read(sock, raw, 65536);
        if n <= 0 { break; }
    }
    if raw.len > body_start {
        resp_body.append(raw[body_start..]);
    }
    return code as! i32;
}

// Perform a full HTTP/1.1 request over an already-connected socket `sock`.
inline fn request_on_sock(sock: i64, method: const u8[:], target: const u8[:], host: const u8[:],
                   content_type: const u8[:], extra_headers: const u8[:], body: const u8[:],
                   resp_headers: u8[>..]&, resp_body: u8[>..]&) -> i32 {
    var req: u8[>..] = [];
    format(req, method, " ", target, " HTTP/1.1\r\n");
    format(req, "Host: ", host, "\r\n");
    req.append("User-Agent: k-container-kiri/0.1\r\n");
    req.append("Connection: close\r\n");
    if content_type.len > 0 {
        format(req, "Content-Type: ", content_type, "\r\n");
    }
    if body.len > 0 || method == "POST" || method == "PUT" || method == "PATCH" {
        format(req, "Content-Length: ", body.len, "\r\n");
    }
    if extra_headers.len > 0 {
        req.append(extra_headers);
        if !ends_with(extra_headers, "\r\n") { req.append("\r\n"); }
    }
    req.append("\r\n");
    if !net::write_all(sock, req) { return -1; }
    if body.len > 0 {
        if !net::write_all(sock, body) { return -1; }
    }
    return read_response(sock, resp_headers, resp_body);
}
