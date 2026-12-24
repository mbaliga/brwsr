#include "address.h"

#include <algorithm>
#include <cstdio>
#include <set>

#include "text.h"

namespace brwsr {

namespace {
bool isDigits(std::string_view s) { return !s.empty() && std::all_of(s.begin(), s.end(), [](char c) { return c >= '0' && c <= '9'; }); }
bool isAlnum(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'); }

bool isIpv4Shape(std::string_view h) {
    const auto p = split(h, '.');
    if (p.size() != 4) return false;
    return std::all_of(p.begin(), p.end(), [](const std::string& s) { return s.size() <= 3 && isDigits(s); });
}

/** Everything between "://" and the first / ? or #. */
std::string authorityOf(std::string_view url) {
    const size_t i = url.find("://");
    if (i == std::string_view::npos) return {};
    std::string_view r = url.substr(i + 3);
    return std::string(r.substr(0, r.find_first_of("/?#")));
}
}  // namespace

namespace hosts {

std::string of(std::string_view url) {
    const std::string t = trim(url);
    if (nav::schemeOf(t).empty()) return {};
    std::string a = authorityOf(t);
    a = afterLast(a, '@', a);
    if (startsWith(a, "[")) {
        const size_t e = a.find(']');
        return e == std::string::npos ? std::string() : lowerAscii(a.substr(0, e + 1));
    }
    a = lowerAscii(before(a, ':'));
    for (char c : a) if (static_cast<unsigned char>(c) <= ' ') return {};
    return removePrefix(trimEndOf(a, '.'), "www.");
}

std::string registrable(std::string_view host) {
    static const std::set<std::string> second = {"co", "com", "net", "org", "gov", "edu", "ac", "or", "ne", "go", "gob", "nic", "mil", "ltd", "plc"};
    const auto l = split(trimEndOf(lowerAscii(host), '.'), '.');
    if (l.size() <= 2) return join(l, ".");
    const size_t take = l.back().size() == 2 && second.count(l[l.size() - 2]) ? 3 : 2;
    return join({l.end() - static_cast<long>(take), l.end()}, ".");
}

bool isThirdParty(std::string_view requestHost, std::string_view pageHost) {
    return !pageHost.empty() && registrable(requestHost) != registrable(pageHost);
}

std::vector<std::string> suffixes(std::string_view host) {
    std::vector<std::string> out;
    std::string_view h = host;
    while (true) {
        out.emplace_back(h);
        const size_t d = h.find('.');
        if (d == std::string_view::npos) return out;
        h = h.substr(d + 1);
    }
}

std::string displayName(std::string_view host) {
    std::string n = before(registrable(host), '.');
    if (!n.empty() && n[0] >= 'a' && n[0] <= 'z') n[0] = static_cast<char>(n[0] - 32);
    return n;
}

}  // namespace hosts

namespace nav {

std::string schemeOf(std::string_view url) {
    const std::string t = trim(url);
    const size_t i = t.find(':');
    if (i == std::string::npos || i == 0) return {};
    const std::string s = lowerAscii(t.substr(0, i));
    if (!(s[0] >= 'a' && s[0] <= 'z')) return {};
    for (char c : s) if (!isAlnum(c) && c != '+' && c != '.' && c != '-') return {};
    return s;
}

bool isWeb(std::string_view url) {
    const std::string s = schemeOf(url);
    return s == "http" || s == "https";
}

LinkKind classify(std::string_view url, bool hasGesture) {
    // These reach into this app, the device's files, or run code. The last line is what the desktop engines add.
    static const std::set<std::string> never = {
        "javascript", "data", "file", "content", "blob", "about", "filesystem", "view-source", "chrome", "android.resource",
        "qrc", "chrome-extension", "chrome-untrusted", "devtools", "chrome-devtools", "x-apple.systempreferences", "ms-appinstaller", "search-ms",
    };
    const std::string s = schemeOf(url);
    if (s == "http" || s == "https") return LinkKind::Web;
    if (s.empty() || never.count(s) || !hasGesture) return LinkKind::Blocked;
    return LinkKind::External;
}

bool isLocal(std::string_view host) {
    const std::string h = trimEndOf(lowerAscii(host), '.');
    if (startsWith(h, "[") || h.find('.') == std::string::npos) return true;
    if (endsWith(h, ".local") || endsWith(h, ".localhost") || endsWith(h, ".lan") || endsWith(h, ".home.arpa")) return true;
    if (!isIpv4Shape(h)) return false;
    const auto p = split(h, '.');
    const int a = std::stoi(p[0]), b = std::stoi(p[1]);
    return a == 10 || a == 127 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31) || (a == 169 && b == 254);
}

std::string upgrade(std::string_view url) {
    if (schemeOf(url) != "http") return {};
    const std::string t = trim(url);
    const size_t i = t.find("://");
    if (i == std::string::npos) return {};
    std::string a = authorityOf(t);
    a = afterLast(a, '@', a);
    // An explicit port almost never speaks https on the same number.
    if (a.empty() || isLocal(a) || isDigits(afterLast(a, ':', ""))) return {};
    return "https://" + t.substr(i + 3);
}

}  // namespace nav

const std::vector<SearchEngine>& SearchEngine::all() {
    static const std::vector<SearchEngine> v = {
        {"DuckDuckGo", "DuckDuckGo", "https://duckduckgo.com/?q=%s", "https://duckduckgo.com/ac/?q=%s&type=list"},
        {"Startpage", "Startpage", "https://www.startpage.com/do/search?q=%s", "https://www.startpage.com/suggestions?q=%s&format=opensearch"},
        {"Brave", "Brave", "https://search.brave.com/search?q=%s", "https://search.brave.com/api/suggest?q=%s"},
        {"Google", "Google", "https://www.google.com/search?q=%s", "https://www.google.com/complete/search?client=firefox&q=%s"},
        {"Kagi", "Kagi", "https://kagi.com/search?q=%s", "https://kagisuggest.com/api/autosuggest?q=%s"},
    };
    return v;
}

const SearchEngine& SearchEngine::byId(std::string_view id) {
    for (const auto& e : all()) if (e.id == id) return e;
    return all().front();
}

namespace url_input {

namespace {
/** Letters of any script count, so any non-ASCII byte does. */
bool isLabel(std::string_view s) {
    return !s.empty() && std::all_of(s.begin(), s.end(), [](char c) { return isAlnum(c) || c == '-' || static_cast<unsigned char>(c) >= 0x80; });
}

/** localhost, a dotted name or an IPv4 address, then an optional port, then an optional path. */
bool isHostLike(std::string_view t) {
    const std::string_view auth = t.substr(0, t.find_first_of("/?#"));
    const size_t c = auth.find(':');
    const std::string_view host = auth.substr(0, c);
    if (c != std::string_view::npos && !isDigits(auth.substr(c + 1))) return false;
    if (host == "localhost") return true;
    const auto l = split(host, '.');
    return l.size() >= 2 && std::all_of(l.begin(), l.end(), isLabel);
}
}  // namespace

std::string search(std::string_view query, const SearchEngine& engine) { return replaceAll(engine.templ, "%s", formEncode(query)); }

std::string resolve(std::string_view raw, const SearchEngine& engine) {
    const std::string text = trim(raw);
    if (text.empty()) return {};
    if (text.find(' ') != std::string::npos) return search(text, engine);
    const std::string scheme = nav::schemeOf(text);
    if (!scheme.empty()) {
        if (scheme == "http" || scheme == "https") return text;
        if (lowerAscii(text) == "about:blank") return "about:blank";
        // Everything else that parses as a scheme is searched for, never loaded: javascript: would
        // run in the open page, and file: and data: have no place here. "localhost:8080" also
        // parses as a scheme; it is a host.
        if (!isHostLike(text)) return search(text, engine);
    }
    if (isHostLike(text)) {
        const std::string host = text.substr(0, text.find_first_of("/?#:"));
        const std::string tld = afterLast(host, '.', "");
        const bool local = host == "localhost" || isIpv4Shape(host);
        // "3.14" or "v1.2" is not a site.
        if (!local && (decodeUtf8(tld).size() < 2 || isDigits(tld))) return search(text, engine);
        return (local ? "http://" : "https://") + text;
    }
    return search(text, engine);
}

std::string fromOutside(std::string_view text, const SearchEngine& engine) {
    const std::string t = trim(text);
    if (t.empty()) return {};
    const std::string l = lowerAscii(t);
    size_t at = std::string::npos;
    for (std::string_view p : {std::string_view("http://"), std::string_view("https://")}) at = std::min(at, l.find(p));
    if (at != std::string::npos) {
        size_t e = at;
        while (e < t.size() && !isSpace(static_cast<unsigned char>(t[e])) && t[e] != '<' && t[e] != '>' && t[e] != '"') e++;
        std::string link = t.substr(at, e - at);
        while (!link.empty() && std::string_view(".,)]>\"'").find(link.back()) != std::string_view::npos) link.pop_back();
        if (link.size() > link.find("://") + 3) return link;
    }
    const std::string r = resolve(t, engine);
    return nav::isWeb(r) ? r : search(t, engine);
}

bool looksLikeAddress(std::string_view raw) {
    const std::string t = trim(raw);
    if (contains(t, "://")) return true;
    return t.find(' ') == std::string::npos && t.find_first_of("./:@") != std::string::npos;
}

bool schemeWasGuessed(std::string_view raw, std::string_view resolved) { return resolved == "https://" + trim(raw); }

std::string pretty(std::string_view url) {
    std::string s = removePrefix(removePrefix(std::string(url), "https://"), "http://");
    return trimEndOf(removePrefix(s, "www."), '/');
}

}  // namespace url_input

namespace web_suggest {

bool shouldAsk(std::string_view typed) {
    const std::string t = trim(typed);
    const size_t n = decodeUtf8(t).size();
    return n >= 2 && n <= 80 && !url_input::looksLikeAddress(t);
}

std::string requestUrl(std::string_view typed, const SearchEngine& engine) { return replaceAll(engine.suggest, "%s", formEncode(trim(typed))); }

namespace {
/** Reads strings out of a possibly cut-off answer. */
class Reader {
public:
    explicit Reader(std::string_view s) : s_(s) {}
    bool take(char c) {
        skip();
        if (i_ < s_.size() && s_[i_] == c) { i_++; return true; }
        return false;
    }
    std::optional<std::string> string() {
        if (!take('"')) return std::nullopt;
        std::string out;
        while (i_ < s_.size()) {
            const char c = s_[i_++];
            if (c == '"') return out;
            if (c != '\\') { out += c; continue; }
            if (i_ >= s_.size()) return std::nullopt;
            const char e = s_[i_++];
            if (e == 'n' || e == 't' || e == 'r' || e == 'b' || e == 'f') { out += ' '; continue; }
            if (e != 'u') { out += e; continue; }
            uint32_t cp;
            if (!hex(cp)) return std::nullopt;
            if (cp >= 0xD800 && cp < 0xDC00 && s_.substr(i_, 2) == "\\u") {
                uint32_t lo;
                i_ += 2;
                if (!hex(lo)) return std::nullopt;
                cp = lo >= 0xDC00 && lo < 0xE000 ? 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00) : 0xFFFD;
            }
            appendUtf8(out, cp >= 0xD800 && cp < 0xE000 ? 0xFFFD : cp);
        }
        return std::nullopt;
    }

private:
    bool hex(uint32_t& cp) {
        const std::string_view h = s_.substr(std::min(i_, s_.size()), 4);
        cp = 0;
        for (char x : h) {
            const int d = x >= '0' && x <= '9' ? x - '0' : x >= 'a' && x <= 'f' ? x - 'a' + 10 : x >= 'A' && x <= 'F' ? x - 'A' + 10 : -1;
            if (d < 0) return false;
            cp = cp * 16 + static_cast<uint32_t>(d);
        }
        i_ += h.size();
        return h.size() == 4;
    }
    void skip() {
        while (i_ < s_.size()) {
            if (isSpace(static_cast<unsigned char>(s_[i_]))) i_++;
            else if (s_.substr(i_, 3) == "\xEF\xBB\xBF") i_ += 3;
            else break;
        }
    }
    std::string_view s_;
    size_t i_ = 0;
};
}  // namespace

std::vector<std::string> parse(std::string_view body, std::string_view typed, int limit) {
    Reader r(body);
    std::vector<std::string> out;
    if (!r.take('[') || !r.string() || !r.take(',') || !r.take('[')) return out;
    const std::string asked = lower(trim(typed));
    while (static_cast<int>(out.size()) < limit) {
        const auto s = r.string();
        if (!s) break;
        const std::string t = trim(*s);
        if (!t.empty() && lower(t) != asked && std::find(out.begin(), out.end(), t) == out.end()) out.push_back(t);
        if (!r.take(',')) break;
    }
    return out;
}

}  // namespace web_suggest

namespace download_name {

std::string clean(std::string_view raw) {
    constexpr size_t kMax = 120;
    // Control characters, and the invisible marks that can make "exe.pdf" out of "fdp.exe".
    const auto hidden = [](uint32_t c) {
        return c < 0x20 || (c >= 0x7F && c < 0xA0) || c == 0xAD || (c >= 0x600 && c <= 0x605) || c == 0x61C || c == 0x6DD || c == 0x70F ||
               c == 0x180E || (c >= 0x200B && c <= 0x200F) || (c >= 0x202A && c <= 0x202E) || (c >= 0x2060 && c <= 0x206F) || c == 0xFEFF ||
               (c >= 0xFFF9 && c <= 0xFFFB) || (c >= 0xE0000 && c <= 0xE007F);
    };
    std::vector<uint32_t> cp;
    for (uint32_t c : decodeUtf8(raw)) {
        if (hidden(c)) continue;
        if (c == '/' || c == '\\') { cp.clear(); continue; }
        cp.push_back(c < 0x80 && std::string_view(":*?\"<>|").find(static_cast<char>(c)) != std::string_view::npos ? '_' : c);
    }
    size_t a = 0;
    while (a < cp.size() && (cp[a] == ' ' || cp[a] == '.')) a++;
    while (cp.size() > a && cp.back() == ' ') cp.pop_back();
    cp.erase(cp.begin(), cp.begin() + static_cast<long>(a));
    if (cp.empty()) return "download";
    if (cp.size() > kMax) {
        std::vector<uint32_t> ext;
        for (size_t i = cp.size(); i-- > 0;) if (cp[i] == '.') { ext.assign(cp.begin() + static_cast<long>(i) + 1, cp.end()); break; }
        if (ext.empty() || ext.size() > 10) cp.resize(kMax);
        else {
            cp.resize(kMax - ext.size() - 1);
            cp.push_back('.');
            cp.insert(cp.end(), ext.begin(), ext.end());
        }
    }
    std::string out;
    for (uint32_t c : cp) appendUtf8(out, c);
    return out;
}

std::string size(long long bytes) {
    char b[32];
    // Tenths worked out in whole numbers, so no language's decimal comma gets in.
    const auto tenths = [&](long long unit, const char* name) {
        const long long t = (bytes * 10 + unit / 2) / unit;
        std::snprintf(b, sizeof b, "%lld.%lld %s", t / 10, t % 10, name);
        return std::string(b);
    };
    if (bytes <= 0) return {};
    if (bytes < 1000) return std::to_string(bytes) + " B";
    if (bytes < 1000000) return std::to_string(bytes / 1000) + " KB";
    if (bytes < 1000000000) return tenths(1000000, "MB");
    return tenths(1000000000, "GB");
}

}  // namespace download_name

}  // namespace brwsr
