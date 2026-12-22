#include "json.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <locale>
#include <sstream>

#include "text.h"

namespace brwsr {

int Json::asInt(int def) const {
    if (type_ != Type::Number || !(std::fabs(num_) < 2e9)) return def;
    return static_cast<int>(num_);
}
long long Json::asLong(long long def) const {
    if (type_ != Type::Number || !(std::fabs(num_) < 9e15)) return def;
    return static_cast<long long>(num_);
}

const Json& Json::operator[](std::string_view key) const {
    static const Json none;
    for (const auto& m : members_) if (m.first == key) return m.second;
    return none;
}

Json& Json::set(const std::string& key, Json v) {
    type_ = Type::Object;
    for (auto& m : members_) if (m.first == key) { m.second = std::move(v); return *this; }
    members_.emplace_back(key, std::move(v));
    return *this;
}

std::string Json::quote(std::string_view s) {
    std::string out = "\"";
    for (size_t i = 0; i < s.size(); i++) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            // "</script>" and the two line separators are legal JSON but not safe inside a script.
            case '<': out += "\\u003c"; break;
            default:
                if (c < 0x20) { char b[8]; std::snprintf(b, sizeof b, "\\u%04x", c); out += b; }
                else if (c == 0xE2 && i + 2 < s.size() && static_cast<unsigned char>(s[i + 1]) == 0x80 &&
                         (static_cast<unsigned char>(s[i + 2]) & 0xFE) == 0xA8) {
                    out += static_cast<unsigned char>(s[i + 2]) == 0xA8 ? "\\u2028" : "\\u2029";
                    i += 2;
                } else out += static_cast<char>(c);
        }
    }
    return out + '"';
}

void Json::write(std::string& out) const {
    switch (type_) {
        case Type::Null: out += "null"; break;
        case Type::Bool: out += bool_ ? "true" : "false"; break;
        case Type::Number: {
            if (!std::isfinite(num_)) { out += "0"; break; }
            if (num_ == std::floor(num_) && std::fabs(num_) < 9e15) { out += std::to_string(static_cast<long long>(num_)); break; }
            // Always a dot, whatever the system's language writes.
            std::ostringstream o;
            o.imbue(std::locale::classic());
            o.precision(12);
            o << num_;
            out += o.str();
            break;
        }
        case Type::String: out += quote(str_); break;
        case Type::Array: {
            out += '[';
            for (size_t i = 0; i < items_.size(); i++) { if (i) out += ','; items_[i].write(out); }
            out += ']';
            break;
        }
        case Type::Object: {
            out += '{';
            bool first = true;
            for (const auto& m : members_) {
                if (!first) out += ',';
                first = false;
                out += quote(m.first);
                out += ':';
                m.second.write(out);
            }
            out += '}';
            break;
        }
    }
}

std::string Json::dump() const {
    std::string out;
    write(out);
    return out;
}

namespace {
class Parser {
public:
    explicit Parser(std::string_view s) : s_(s) {}
    bool run(Json& out) {
        if (!value(out, 0)) return false;
        skip();
        return i_ == s_.size();
    }

private:
    void skip() { while (i_ < s_.size() && (s_[i_] == ' ' || s_[i_] == '\n' || s_[i_] == '\r' || s_[i_] == '\t')) i_++; }
    bool lit(std::string_view w) {
        if (s_.substr(i_, w.size()) != w) return false;
        i_ += w.size();
        return true;
    }
    bool value(Json& out, int depth) {
        if (depth > 64) return false;
        skip();
        if (i_ >= s_.size()) return false;
        const char c = s_[i_];
        if (c == '{') {
            i_++;
            out = Json::object();
            skip();
            if (i_ < s_.size() && s_[i_] == '}') { i_++; return true; }
            while (true) {
                skip();
                std::string k;
                if (!string(k)) return false;
                skip();
                if (i_ >= s_.size() || s_[i_++] != ':') return false;
                Json v;
                if (!value(v, depth + 1)) return false;
                out.set(k, std::move(v));
                skip();
                if (i_ >= s_.size()) return false;
                const char d = s_[i_++];
                if (d == '}') return true;
                if (d != ',') return false;
            }
        }
        if (c == '[') {
            i_++;
            out = Json::array();
            skip();
            if (i_ < s_.size() && s_[i_] == ']') { i_++; return true; }
            while (true) {
                Json v;
                if (!value(v, depth + 1)) return false;
                out.push(std::move(v));
                skip();
                if (i_ >= s_.size()) return false;
                const char d = s_[i_++];
                if (d == ']') return true;
                if (d != ',') return false;
            }
        }
        if (c == '"') { std::string v; if (!string(v)) return false; out = Json(std::move(v)); return true; }
        if (lit("true")) { out = Json(true); return true; }
        if (lit("false")) { out = Json(false); return true; }
        if (lit("null")) { out = Json(); return true; }
        const size_t a = i_;
        while (i_ < s_.size() && ((s_[i_] >= '0' && s_[i_] <= '9') || s_[i_] == '-' || s_[i_] == '+' || s_[i_] == '.' || s_[i_] == 'e' || s_[i_] == 'E')) i_++;
        if (i_ == a) return false;
        std::istringstream in{std::string(s_.substr(a, i_ - a))};
        in.imbue(std::locale::classic());
        double n = 0;
        in >> n;
        if (in.fail()) return false;
        out = Json(n);
        return true;
    }
    bool hex4(uint32_t& out) {
        if (i_ + 4 > s_.size()) return false;
        out = 0;
        for (int k = 0; k < 4; k++) {
            const char c = s_[i_++];
            const int d = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : -1;
            if (d < 0) return false;
            out = out * 16 + static_cast<uint32_t>(d);
        }
        return true;
    }
    bool string(std::string& out) {
        if (i_ >= s_.size() || s_[i_] != '"') return false;
        i_++;
        while (i_ < s_.size()) {
            const char c = s_[i_++];
            if (c == '"') return true;
            if (c != '\\') { out += c; continue; }
            if (i_ >= s_.size()) return false;
            const char e = s_[i_++];
            switch (e) {
                case 'n': out += '\n'; break;
                case 't': out += '\t'; break;
                case 'r': out += '\r'; break;
                case 'b': out += '\b'; break;
                case 'f': out += '\f'; break;
                case 'u': {
                    uint32_t cp;
                    if (!hex4(cp)) return false;
                    if (cp >= 0xD800 && cp < 0xDC00) {
                        uint32_t lo = 0;
                        if (i_ + 1 < s_.size() && s_[i_] == '\\' && s_[i_ + 1] == 'u') { i_ += 2; if (!hex4(lo)) return false; }
                        cp = lo >= 0xDC00 && lo < 0xE000 ? 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00) : 0xFFFD;
                    } else if (cp >= 0xDC00 && cp < 0xE000) cp = 0xFFFD;
                    appendUtf8(out, cp);
                    break;
                }
                case '"': case '\\': case '/': out += e; break;
                default: return false;
            }
        }
        return false;
    }
    std::string_view s_;
    size_t i_ = 0;
};
}  // namespace

Json Json::parse(std::string_view text, bool* ok) {
    Json out;
    const bool good = Parser(text).run(out);
    if (ok) *ok = good;
    return good ? out : Json();
}

}  // namespace brwsr
