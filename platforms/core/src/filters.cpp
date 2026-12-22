#include "filters.h"

#include <algorithm>
#include <regex>

#include "address.h"
#include "json.h"
#include "text.h"

namespace brwsr {

const std::vector<FilterListSpec>& FilterListSpec::all() {
    static const std::vector<FilterListSpec> v = {
        {"easylist", "EasyList", "Ads", "https://easylist.to/easylist/easylist.txt", false},
        {"easyprivacy", "EasyPrivacy", "Trackers", "https://easylist.to/easylist/easyprivacy.txt", false},
        {"ublock", "uBlock filters", "Ads, anti-adblock", "https://ublockorigin.github.io/uAssets/filters/filters.txt", false},
        {"ublock-privacy", "uBlock Privacy", "Trackers", "https://ublockorigin.github.io/uAssets/filters/privacy.txt", false},
        {"adguard-dns", "AdGuard DNS", "Ad & tracker domains", "https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt", true},
        {"pgl", "Peter Lowe's list", "Ad servers", "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=hosts&showintro=0&mimetype=plaintext", false},
        {"stevenblack", "StevenBlack hosts", "Ads & malware", "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts", true},
        {"fanboy-annoyance", "Fanboy Annoyances", "Cookie banners, pop-ups, social", "https://secure.fanboy.co.nz/fanboy-annoyance.txt", false},
        {"urlhaus", "URLhaus malicious", "Malware sites", "https://malware-filter.gitlab.io/malware-filter/urlhaus-filter-agh-online.txt", true},
    };
    return v;
}

namespace {

bool alnum(char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'); }
bool tokenChar(char c) { return alnum(c) || c == '%'; }
/** What a filter's ^ stands for: anything that isn't part of a name. The end of the address counts too. */
bool separator(char c) { return !(alnum(c) || c == '_' || c == '.' || c == '%' || c == '-'); }

uint64_t hash64(std::string_view s) {
    uint64_t h = 1469598103934665603ULL;
    for (char c : s) { h ^= static_cast<unsigned char>(c); h *= 1099511628211ULL; }
    h ^= h >> 32;
    h *= 0xd6e8feb86659fd93ULL;
    return h ^ (h >> 32);
}
uint32_t hash32(std::string_view s) { return static_cast<uint32_t>(hash64(s)); }

template <class F> void eachToken(std::string_view s, F f) {
    for (size_t i = 0; i < s.size();) {
        if (!tokenChar(s[i])) { i++; continue; }
        const size_t a = i;
        while (i < s.size() && tokenChar(s[i])) i++;
        if (i - a >= 3 && !f(s.substr(a, i - a), a, i)) return;
    }
}

template <class F> bool anySuffix(std::string_view host, F f) {
    while (true) {
        if (f(host)) return true;
        const size_t d = host.find('.');
        if (d == std::string_view::npos) return false;
        host = host.substr(d + 1);
    }
}

bool has(const std::vector<uint64_t>& sorted, std::string_view host) { return std::binary_search(sorted.begin(), sorted.end(), hash64(host)); }

std::string_view hostView(std::string_view url) {
    const size_t s = url.find("://");
    if (s == std::string_view::npos || s == 0) return {};
    std::string_view h = url.substr(s + 3);
    h = h.substr(0, h.find_first_of("/?#"));
    const size_t at = h.rfind('@');
    if (at != std::string_view::npos) h = h.substr(at + 1);
    if (!h.empty() && h[0] == '[') return h;
    h = h.substr(0, h.find(':'));
    while (!h.empty() && h.back() == '.') h.remove_suffix(1);
    return h;
}

/** [p] against [s] from its start: * is anything, ^ a separator or the end. Backtracks to the last star only. */
bool glob(std::string_view p, std::string_view s, bool toEnd) {
    size_t i = 0, j = 0, starP = std::string_view::npos, starS = 0;
    while (true) {
        if (i == p.size()) {
            if (!toEnd || j == s.size()) return true;
        } else if (p[i] == '*') {
            starP = ++i;
            starS = j;
            continue;
        } else if (j < s.size() && (p[i] == '^' ? separator(s[j]) : p[i] == s[j])) {
            i++;
            j++;
            continue;
        } else if (j == s.size()) {
            // Nothing left to read: only stars and separators can still match.
            size_t k = i;
            while (k < p.size() && (p[k] == '^' || p[k] == '*')) k++;
            if (k == p.size()) return true;
        }
        if (starP == std::string_view::npos || starS >= s.size()) return false;
        i = starP;
        j = ++starS;
    }
}

bool isRegexRule(std::string_view p) { return p.size() > 2 && p.front() == '/' && p.back() == '/'; }

/** ||name^ or ||name, and nothing else: the name. */
std::string domainOnly(std::string_view p) {
    if (!startsWith(p, "||")) return {};
    p.remove_prefix(2);
    if (!p.empty() && p.back() == '|') p.remove_suffix(1);
    if (!p.empty() && p.back() == '^') p.remove_suffix(1);
    if (p.empty() || p.find('.') == std::string_view::npos) return {};
    const std::string l = lowerAscii(p);
    for (char c : l) if (!alnum(c) && c != '.' && c != '-') return {};
    return l;
}

bool bareDomain(std::string_view s) {
    const auto l = split(lowerAscii(s), '.');
    if (l.size() < 2) return false;
    for (const auto& x : l) {
        if (x.empty() || x.front() == '-' || x.back() == '-') return false;
        for (char c : x) if (!alnum(c) && c != '-') return false;
    }
    return true;
}

RegexTest stdRegex(const std::string& pattern) {
    try {
        auto re = std::make_shared<std::regex>(pattern, std::regex::ECMAScript | std::regex::icase | std::regex::optimize);
        return [re](std::string_view u) {
            // This library matches by recursion, so a very long address is left alone.
            if (u.size() > 2048) return false;
            try { return std::regex_search(u.begin(), u.end(), *re); } catch (...) { return false; }
        };
    } catch (...) { return {}; }
}

}  // namespace

bool FilterEngine::matches(std::string_view p, std::string_view url) {
    bool host = false, start = false;
    if (startsWith(p, "||")) { host = true; p.remove_prefix(2); }
    else if (startsWith(p, "|")) { start = true; p.remove_prefix(1); }
    const bool toEnd = !p.empty() && p.back() == '|';
    if (toEnd) p.remove_suffix(1);
    if (start) return glob(p, url, toEnd);
    if (host) {
        const size_t s = url.find("://");
        if (s == std::string_view::npos || s == 0) return false;
        for (size_t i = 0; i < s; i++) if (!alnum(url[i]) && url[i] != '+' && url[i] != '.' && url[i] != '-') return false;
        size_t at = s + 3;
        const size_t end = std::min(url.size(), url.find_first_of("/?#", at));
        while (true) {
            if (glob(p, url.substr(at), toEnd)) return true;
            at = url.find('.', at);
            if (at == std::string_view::npos || at >= end) return false;
            at++;
        }
    }
    // Unanchored: try every place it could start.
    const char first = p.empty() ? '*' : p[0];
    for (size_t i = 0; i <= url.size(); i++) {
        if (first != '*' && first != '^') {
            i = url.find(first, i);
            if (i == std::string_view::npos) return false;
        }
        if (glob(p, url.substr(i), toEnd)) return true;
        if (first == '*') return false;
    }
    return false;
}

std::vector<std::string> FilterEngine::literalTokens(std::string_view pattern) {
    std::vector<std::string> out;
    if (isRegexRule(pattern)) return out;
    const std::string p = lowerAscii(pattern);
    // Only tokens every matching address must hold whole: bounded on both sides, never by * or an open end.
    eachToken(p, [&](std::string_view t, size_t a, size_t b) {
        if (a > 0 && p[a - 1] != '*' && b < p.size() && p[b] != '*') out.emplace_back(t);
        return true;
    });
    return out;
}

bool FilterEngine::ruleMatches(const NetRule& r, std::string_view url, std::string_view pageHost, bool thirdParty) const {
    if (r.party != 0 && (r.party > 0) != thirdParty) return false;
    if (!r.include.empty() || !r.exclude.empty()) {
        if (pageHost.empty()) return false;
        const auto in = [&](const std::vector<std::string>& v) {
            return anySuffix(pageHost, [&](std::string_view h) { return std::find(v.begin(), v.end(), h) != v.end(); });
        };
        if (!r.exclude.empty() && in(r.exclude)) return false;
        if (!r.include.empty() && !in(r.include)) return false;
    }
    return r.regex ? r.regex(url) : matches(r.pattern, url);
}

bool FilterEngine::matchAny(const Index& index, std::string_view url, std::string_view pageHost, bool thirdParty) const {
    bool hit = false;
    eachToken(url, [&](std::string_view t, size_t, size_t) {
        const uint32_t h = hash32(t);
        for (auto it = std::lower_bound(index.byToken.begin(), index.byToken.end(), std::make_pair(h, 0u)); it != index.byToken.end() && it->first == h; ++it) {
            if (ruleMatches(rules_[it->second], url, pageHost, thirdParty)) { hit = true; return false; }
        }
        return true;
    });
    if (hit) return true;
    for (uint32_t i : index.untokened) if (ruleMatches(rules_[i], url, pageHost, thirdParty)) return true;
    return false;
}

bool FilterEngine::shouldBlock(std::string_view address, std::string_view pageHost) const {
    const std::string url = lowerAscii(address);
    const std::string_view host = hostView(url);
    if (host.empty()) return false;
    if (anySuffix(host, [&](std::string_view h) { return has(allowedDomains_, h); })) return false;
    const bool third = hosts::isThirdParty(host, pageHost);
    const bool blocked = anySuffix(host, [&](std::string_view h) { return has(blockedDomains_, h); }) || matchAny(block_, url, pageHost, third);
    return blocked && !matchAny(allow_, url, pageHost, third);
}

bool FilterEngine::isBlockedDomain(std::string_view host) const {
    return !anySuffix(host, [&](std::string_view h) { return has(allowedDomains_, h); }) &&
           anySuffix(host, [&](std::string_view h) { return has(blockedDomains_, h); });
}

std::unordered_set<std::string> FilterEngine::exceptionsFor(std::string_view host) const {
    std::unordered_set<std::string> out;
    for (const auto& h : hosts::suffixes(host)) {
        const auto it = siteExceptions_.find(h);
        if (it != siteExceptions_.end()) out.insert(it->second.begin(), it->second.end());
    }
    return out;
}

std::vector<std::string> FilterEngine::siteSelectorsFor(std::string_view host) const {
    std::vector<std::string> out;
    std::unordered_set<std::string> seen = exceptionsFor(host);
    for (const auto& h : hosts::suffixes(host)) {
        const auto it = site_.find(h);
        if (it == site_.end()) continue;
        for (const auto& s : it->second) if (seen.insert(s).second) out.push_back(s);
    }
    return out;
}

std::vector<std::string> FilterEngine::genericFor(const std::vector<std::string>& keys) const {
    std::vector<std::string> out;
    for (const auto& k : keys) {
        const auto it = keyed_.find(k);
        if (it != keyed_.end()) out.insert(out.end(), it->second.begin(), it->second.end());
    }
    return out;
}

FilterEngine::Builder::Builder(RegexMaker regex, bool keepNames) : regex_(regex ? std::move(regex) : stdRegex), keepNames_(keepNames) {}

FilterEngine::Builder& FilterEngine::Builder::addList(std::string_view text) {
    size_t a = 0;
    while (a < text.size()) {
        const size_t b = std::min(text.size(), text.find('\n', a));
        addLine(text.substr(a, b - a));
        a = b + 1;
    }
    return *this;
}

void FilterEngine::Builder::addLine(std::string_view raw) {
    while (!raw.empty() && isSpace(static_cast<unsigned char>(raw.front()))) raw.remove_prefix(1);
    while (!raw.empty() && isSpace(static_cast<unsigned char>(raw.back()))) raw.remove_suffix(1);
    if (raw.empty() || raw[0] == '!' || raw[0] == '[' || (raw[0] == '#' && !startsWith(raw, "##"))) return;
    if (parseCosmetic(raw)) return;
    if (parseHosts(raw)) return;
    parseNetwork(raw);
}

bool FilterEngine::Builder::parseCosmetic(std::string_view line) {
    constexpr size_t none = std::string_view::npos;
    const size_t exc = line.find("#@#"), idx = line.find("##");
    if (exc == none && idx == none) {
        // Other cosmetic flavours, deliberately not run.
        return contains(line, "#?#") || contains(line, "#$#") || contains(line, "#%#") || contains(line, "#@?#") || contains(line, "#@$#");
    }
    const bool isException = exc != none && (idx == none || exc < idx);
    const size_t at = isException ? exc : idx;
    const std::string selector = trim(line.substr(at + (isException ? 3 : 2)));
    static const char* procedural[] = {":-abp-", ":has-text(", ":matches-", ":xpath(", ":upward(", ":remove(", ":style(", ":min-text-length(", ":watch-attr(", ":others(", ":if(", ":contains("};
    bool plain = !selector.empty() && !startsWith(selector, "+js(") && selector[0] != '^';
    for (const char* p : procedural) plain = plain && !contains(selector, p);
    if (!plain) { skipped_++; return true; }
    std::vector<std::string> include;
    bool any = false;
    for (const auto& d : split(line.substr(0, at), ',')) {
        const std::string h = lowerAscii(trim(d));
        if (h.empty()) continue;
        any = true;
        if (h[0] != '~') include.push_back(h);
    }
    if (isException) {
        for (const auto& h : include) siteExceptions_[h].push_back(selector);
    } else if (!include.empty()) {
        for (const auto& h : include) site_[h].push_back(selector);
    } else if (any) {
        skipped_++;  // generic, except on some sites: too broad to honour
    } else if (genericSeen_.insert(selector).second) {
        generic_.push_back(selector);
    }
    return true;
}

void FilterEngine::Builder::domain(const std::string& name, bool allow) {
    (allow ? allowed_ : blocked_).push_back(hash64(name));
    if (keepNames_) (allow ? allowedNames_ : blockedNames_).push_back(name);
}

bool FilterEngine::Builder::parseHosts(std::string_view line) {
    // Cheap no: a hosts line or a bare name holds none of these before a comment.
    const std::string_view head = line.substr(0, line.find('#'));
    if (head.find_first_of("|*^$/@=") != std::string_view::npos) return false;
    const auto p = words(head);
    std::string d;
    if (p.size() >= 2 && (p[0] == "0.0.0.0" || p[0] == "127.0.0.1" || p[0] == "::" || p[0] == "::1")) d = lowerAscii(p[1]);
    else if (p.size() == 1 && bareDomain(p[0])) d = lowerAscii(p[0]);
    else return false;
    if (d == "0.0.0.0" || d == "localhost.localdomain" || d.find('.') == std::string::npos) return true;
    domain(d, false);
    return true;
}

void FilterEngine::Builder::parseNetwork(std::string_view line) {
    static const std::unordered_set<std::string> pageTypes = {"document", "doc", "popup", "popunder", "all"};
    static const std::unordered_set<std::string> resourceTypes = {
        "script", "image", "stylesheet", "css", "xmlhttprequest", "xhr", "subdocument", "frame", "media",
        "font", "object", "other", "ping", "websocket", "webrtc", "beacon", "object-subrequest",
    };
    static const std::unordered_set<std::string> ignored = {"important", "match-case", "strict1p", "strict3p", "inline-script", "inline-font"};

    NetRule r;
    if (startsWith(line, "@@")) { r.allow = true; line.remove_prefix(2); }
    // A $ inside a /regex/ doesn't start the options.
    size_t dollar = line.rfind('$');
    if (!line.empty() && line[0] == '/' && line.rfind('/') > 0) dollar = line.find('$', line.rfind('/'));
    if (dollar != std::string_view::npos) {
        const std::string options(line.substr(dollar + 1));
        line = line.substr(0, dollar);
        bool typed = false, resource = false;
        for (const auto& raw : split(options, ',')) {
            const std::string opt = lowerAscii(trim(raw));
            const std::string name = before(removePrefix(opt, "~"), '=');
            if (opt == "third-party" || opt == "3p") r.party = 1;
            else if (opt == "~third-party" || opt == "first-party" || opt == "1p") r.party = -1;
            else if (name == "domain" || name == "from") {
                const size_t eq = opt.find('=');
                for (const auto& d : split(eq == std::string::npos ? opt : opt.substr(eq + 1), '|')) {
                    if (startsWith(d, "~")) r.exclude.push_back(d.substr(1));
                    else if (!d.empty()) r.include.push_back(d);
                }
            } else if (pageTypes.count(name)) typed = true;
            else if (resourceTypes.count(name)) typed = resource = true;
            else if (!ignored.count(name)) { skipped_++; return; }  // an option we can't honour
        }
        if (typed && !resource) {
            // Rules about whole pages. @@||site^$document lets a site through entirely.
            const std::string d = r.allow ? domainOnly(line) : std::string();
            if (d.empty()) skipped_++; else domain(d, true);
            return;
        }
    }
    if (line.empty() || line == "*" || line == "|" || line == "||") { skipped_++; return; }
    if (r.party == 0 && r.include.empty() && r.exclude.empty()) {
        const std::string d = domainOnly(line);
        if (!d.empty()) { domain(d, r.allow); return; }
    }
    if (isRegexRule(line)) {
        r.pattern = std::string(line);
        r.regex = regex_(std::string(line.substr(1, line.size() - 2)));
        if (!r.regex) { skipped_++; return; }
    } else r.pattern = lowerAscii(line);
    r.pattern.shrink_to_fit();
    rules_.push_back(std::move(r));
}

std::shared_ptr<const FilterEngine> FilterEngine::Builder::build() {
    auto e = std::make_shared<FilterEngine>();
    const auto pack = [](std::vector<uint64_t> v) {
        std::sort(v.begin(), v.end());
        v.erase(std::unique(v.begin(), v.end()), v.end());
        v.shrink_to_fit();
        return v;
    };
    e->blockedDomains_ = pack(blocked_);
    e->allowedDomains_ = pack(allowed_);
    e->rules_ = rules_;

    // Index each pattern by its rarest token, so common ones ("com", "www") don't make long lists.
    std::unordered_map<uint32_t, uint32_t> freq;
    std::vector<std::vector<uint32_t>> tokens(rules_.size());
    for (size_t i = 0; i < rules_.size(); i++) {
        if (rules_[i].regex) continue;
        for (const auto& t : literalTokens(rules_[i].pattern)) tokens[i].push_back(hash32(t));
        for (uint32_t t : tokens[i]) freq[t]++;
    }
    for (size_t i = 0; i < rules_.size(); i++) {
        Index& index = rules_[i].allow ? e->allow_ : e->block_;
        if (!rules_[i].allow) e->blockRules_++;
        const auto best = std::min_element(tokens[i].begin(), tokens[i].end(), [&](uint32_t a, uint32_t b) { return freq[a] < freq[b]; });
        if (best == tokens[i].end()) index.untokened.push_back(static_cast<uint32_t>(i));
        else index.byToken.emplace_back(*best, static_cast<uint32_t>(i));
    }
    for (Index* x : {&e->block_, &e->allow_}) { std::sort(x->byToken.begin(), x->byToken.end()); x->byToken.shrink_to_fit(); }

    e->generic_ = generic_;
    for (const auto& s : generic_) {
        // A selector that starts with .class or #id can only match a page that has that name.
        size_t n = 0;
        const auto nameChar = [](char c, bool first) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c == '-' || (!first && c >= '0' && c <= '9'); };
        if (s.size() > 1 && (s[0] == '.' || s[0] == '#') && nameChar(s[1], true)) {
            n = 2;
            while (n < s.size() && nameChar(s[n], false)) n++;
        }
        if (n) e->keyed_[s.substr(0, n)].push_back(s); else e->lowly_.push_back(s);
    }
    e->site_ = site_;
    e->siteExceptions_ = siteExceptions_;
    return e;
}

// ---- WebKit content rule lists ------------------------------------------------------------------

namespace {
/** An adblock pattern in WebKit's small regular-expression language; empty when it can't be said in it. */
std::string webKitFilter(std::string_view p) {
    std::string out;
    if (startsWith(p, "||")) { out = "^[a-z][a-z0-9+.-]*://([^/?#]*\\.)?"; p.remove_prefix(2); }
    else if (startsWith(p, "|")) { out = "^"; p.remove_prefix(1); }
    const bool toEnd = !p.empty() && p.back() == '|';
    if (toEnd) p.remove_suffix(1);
    while (!toEnd && !p.empty() && p.back() == '*') p.remove_suffix(1);
    if (out.empty()) while (!p.empty() && p.front() == '*') p.remove_prefix(1);
    if (p.empty()) return {};
    for (size_t i = 0; i < p.size(); i++) {
        const char c = p[i];
        if (static_cast<unsigned char>(c) >= 0x80 || c <= ' ') return {};
        if (c == '*') out += ".*";
        else if (c == '^') out += i + 1 == p.size() && !toEnd ? "([^a-z0-9_.%-].*)?$" : "[^a-z0-9_.%-]";
        else {
            if (std::string_view("\\.+?()[]{}$|/").find(c) != std::string_view::npos) out += '\\';
            out += c;
        }
    }
    if (toEnd) out += '$';
    return out;
}

Json webKitRule(const std::string& filter, const NetRule* r, const char* action) {
    Json trigger = Json::object();
    trigger.set("url-filter", filter);
    if (r && r->party) {
        Json a = Json::array();
        a.push(r->party > 0 ? "third-party" : "first-party");
        trigger.set("load-type", a);
    }
    const auto domains = [](const std::vector<std::string>& v) {
        Json a = Json::array();
        for (const auto& d : v) a.push("*" + d);  // the star covers subdomains
        return a;
    };
    if (r && !r->include.empty()) trigger.set("if-domain", domains(r->include));
    else if (r && !r->exclude.empty()) trigger.set("unless-domain", domains(r->exclude));
    return Json::object().set("trigger", trigger).set("action", Json::object().set("type", action));
}

bool asciiDomains(const std::vector<std::string>& v) {
    for (const auto& d : v) for (char c : d) if (!alnum(c) && c != '.' && c != '-') return false;
    return true;
}
}  // namespace

std::vector<std::string> webKitRuleLists(const FilterEngine::Builder& b, size_t perList) {
    std::vector<std::string> block, allow, front;
    std::unordered_set<std::string> seen;
    for (const auto& d : b.blockedNames()) if (seen.insert(d).second) block.push_back(webKitRule(webKitFilter("||" + d + "^"), nullptr, "block").dump());
    for (const auto& r : b.netRules()) {
        // WebKit has no way to write most /regex/ rules, and refuses the whole list over one bad rule.
        if (r.regex || !asciiDomains(r.include) || !asciiDomains(r.exclude)) continue;
        const std::string f = webKitFilter(r.pattern);
        if (f.empty()) continue;
        if (!r.include.empty() && !r.exclude.empty()) {
            // "On these sites but not on those" takes two rules, kept together where the second can't undo others.
            if (r.allow) continue;
            NetRule undo = r;
            undo.include = r.exclude;
            front.push_back(webKitRule(f, &r, "block").dump() + "," + webKitRule(f, &undo, "ignore-previous-rules").dump());
        } else (r.allow ? allow : block).push_back(webKitRule(f, &r, r.allow ? "ignore-previous-rules" : "block").dump());
    }
    for (const auto& d : b.allowedNames()) allow.push_back(webKitRule(webKitFilter("||" + d + "^"), nullptr, "ignore-previous-rules").dump());
    // An exception only undoes rules in its own list, so every list carries all of them.
    front.insert(front.end(), block.begin(), block.end());
    const size_t room = perList > allow.size() + 1000 ? perList - allow.size() : 1000;
    std::vector<std::string> out;
    for (size_t i = 0; i < front.size(); i += room) {
        std::string s = "[";
        for (size_t k = i; k < std::min(front.size(), i + room); k++) { if (k > i) s += ','; s += front[k]; }
        for (const auto& a : allow) { s += ','; s += a; }
        // A page itself is never blocked, only what it asks for, its frames included.
        out.push_back(s + R"(,{"trigger":{"url-filter":".*","resource-type":["document"],"load-context":["top-frame"]},"action":{"type":"ignore-previous-rules"}}])");
    }
    return out;
}

std::string webKitCookieRules(const std::vector<std::string>& allowedHosts) {
    Json trigger = Json::object().set("url-filter", ".*");
    Json a = Json::array();
    for (const auto& h : allowedHosts) {
        bool plain = !h.empty();
        for (char c : h) plain = plain && (alnum(c) || c == '.' || c == '-');
        if (plain) a.push("*" + h);
    }
    if (!a.items().empty()) trigger.set("unless-domain", a);
    return "[" + Json::object().set("trigger", trigger).set("action", Json::object().set("type", "block-cookies")).dump() + "]";
}

}  // namespace brwsr
