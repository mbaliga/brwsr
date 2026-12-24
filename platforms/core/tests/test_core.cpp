// Runs every line of fixtures/*.tsv against the C++ core, then what only this side has.
//   test_core <fixtures dir> <filters/builtin.txt> [real list files…]
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <regex>
#include <sstream>

#include "../src/address.h"
#include "../src/feel.h"
#include "../src/filters.h"
#include "../src/library.h"
#include "../src/rules.h"
#include "../src/text.h"

using namespace brwsr;

static int passed = 0, failed = 0;
static void check(const std::string& what, bool ok) {
    ok ? passed++ : failed++;
    if (!ok) std::cout << "FAIL " << what << "\n";
}
static void same(const std::string& what, const std::string& got, const std::string& want) {
    check(what + "\n     got  " + got + "\n     want " + want, got == want);
}

static std::string read(const std::string& path) {
    std::ifstream f(path, std::ios::binary);
    if (!f) { std::cout << "can't read " << path << "\n"; std::exit(2); }
    std::stringstream s;
    s << f.rdbuf();
    return s.str();
}

static std::string unescape(const std::string& s) {
    if (s == "~") return {};
    std::string out;
    for (size_t i = 0; i < s.size(); i++) {
        if (s[i] != '\\' || i + 1 >= s.size()) { out += s[i]; continue; }
        const char e = s[++i];
        if (e == 't') out += '\t';
        else if (e == 'n') out += '\n';
        else if (e == 'u') { appendUtf8(out, static_cast<uint32_t>(std::stoul(s.substr(i + 1, 4), nullptr, 16))); i += 4; }
        else out += e;
    }
    return out;
}

using Row = std::vector<std::string>;
static std::vector<std::pair<int, Row>> rows(const std::string& path) {
    std::vector<std::pair<int, Row>> out;
    int n = 0;
    for (auto line : split(read(path), '\n')) {
        n++;
        line = trimEndOf(line, '\r');
        if (line.empty() || line[0] == '#') continue;
        Row r;
        for (const auto& f : split(line, '\t')) r.push_back(unescape(f));
        out.emplace_back(n, r);
    }
    return out;
}
static std::string list(const std::vector<std::string>& v) { return join(v, " | "); }
static std::vector<std::string> unlist(const std::string& s) {
    std::vector<std::string> out;
    size_t a = 0;
    while (true) {
        const size_t b = s.find(" | ", a);
        out.push_back(s.substr(a, b == std::string::npos ? b : b - a));
        if (b == std::string::npos) return out;
        a = b + 3;
    }
}
static std::string yes(bool b) { return b ? "true" : "false"; }
static std::string num(double d) { char b[32]; std::snprintf(b, sizeof b, "%g", d); return b; }
static Pull pullBy(const std::string& s) {
    for (Pull p : {Pull::Left, Pull::Right, Pull::Down, Pull::Up}) if (s == orb::name(p)) return p;
    std::exit(3);
}

static void logic(const std::string& dir) {
    const auto& ddg = SearchEngine::byId("DuckDuckGo");
    static const char* kinds[] = {"Web", "External", "Blocked"};
    const std::map<std::string, std::function<std::string(const Row&)>> ask = {
        {"resolve", [&](const Row& r) { return url_input::resolve(r[1], ddg); }},
        {"outside", [&](const Row& r) { return url_input::fromOutside(r[1], ddg); }},
        {"guessed", [](const Row& r) { return yes(url_input::schemeWasGuessed(r[1], r[2])); }},
        {"pretty", [](const Row& r) { return url_input::pretty(r[1]); }},
        {"registrable", [](const Row& r) { return hosts::registrable(r[1]); }},
        {"hostOf", [](const Row& r) { return hosts::of(r[1]); }},
        {"thirdParty", [](const Row& r) { return yes(hosts::isThirdParty(r[1], r[2])); }},
        {"suffixes", [](const Row& r) { return list(hosts::suffixes(r[1])); }},
        {"displayName", [](const Row& r) { return hosts::displayName(r[1]); }},
        {"classify", [](const Row& r) { return std::string(kinds[static_cast<int>(nav::classify(r[1], r[2] == "true"))]); }},
        {"upgrade", [](const Row& r) { return nav::upgrade(r[1]); }},
        {"downloadName", [](const Row& r) { return download_name::clean(r[1]); }},
        {"downloadSize", [](const Row& r) { return download_name::size(std::stoll(r[1])); }},
        {"shouldAsk", [](const Row& r) { return yes(web_suggest::shouldAsk(r[1])); }},
        {"suggest", [](const Row& r) { return list(web_suggest::parse(r[1], r[2], std::stoi(r[3]))); }},
        {"key", [](const Row& r) { return omni::key(r[1]); }},
        {"cols", [](const Row& r) { return std::to_string(wall::colsFor(std::stoi(r[1]), std::stod(r[2]))); }},
        {"pull", [](const Row& r) { return std::string(orb::name(orb::direction(std::stod(r[1]), std::stod(r[2])))); }},
        {"orbOffset", [](const Row& r) { return num(orb::offset(std::stod(r[1]), r[2] == "true")); }},
        {"arm", [](const Row& r) { return num(orb::armDistance(pullBy(r[1]), Corner::byName(r[2]), std::stod(r[3]), orb::kSize)); }},
        {"action", [](const Row& r) { return std::string(orb::name(orb::action(pullBy(r[1]), r[2] == "true"))); }},
        {"pullEnabled", [](const Row& r) { return yes(orb::enabled(pullBy(r[1]), r[2] == "true", r[3] == "true")); }},
        {"corner", [](const Row& r) { return Corner::nearest(std::stod(r[1]), std::stod(r[2]), std::stod(r[3]), std::stod(r[4])).name(); }},
    };
    for (const auto& [n, r] : rows(dir + "/logic.tsv")) {
        const auto it = ask.find(r[0]);
        if (it == ask.end()) { check("logic.tsv:" + std::to_string(n) + " unknown question " + r[0], false); continue; }
        same("logic.tsv:" + std::to_string(n) + " " + r[0] + " " + r[1], it->second(r), r.back());
    }
}

/**
 * What WebKit would decide with the generated list: a stand-in for its matcher, so the list the
 * iPhone app hands over is held to the same cases.
 */
static bool webKitBlocks(const Json& rules, const std::string& url, const std::string& page) {
    bool blocked = false;
    for (const auto& r : rules.items()) {
        const Json& t = r["trigger"];
        if (t["load-context"].isArray()) continue;  // about pages themselves, not what they ask for
        const auto on = [&](const Json& d) {
            for (const auto& x : d.items()) for (const auto& h : hosts::suffixes(page)) if ("*" + h == x.asString()) return true;
            return false;
        };
        if (t["if-domain"].isArray() && !on(t["if-domain"])) continue;
        if (t["unless-domain"].isArray() && on(t["unless-domain"])) continue;
        if (t["load-type"].isArray() && (t["load-type"].items()[0].asString() == "third-party") != hosts::isThirdParty(hosts::of(url), page)) continue;
        if (!std::regex_search(url, std::regex(t["url-filter"].asString(), std::regex::icase))) continue;
        blocked = r["action"]["type"].asString() == "block";
    }
    return blocked;
}

static void filters(const std::string& dir) {
    std::string name;
    std::unique_ptr<FilterEngine::Builder> b;
    std::shared_ptr<const FilterEngine> e;
    std::vector<Json> wk;
    for (const auto& [n, r] : rows(dir + "/filters.tsv")) {
        const std::string at = "filters.tsv:" + std::to_string(n) + " (" + name + ") " + r[0] + " " + (r.size() > 1 ? r[1] : "");
        if (r[0] == "engine") { name = r[1]; b = std::make_unique<FilterEngine::Builder>(RegexMaker{}, true); e.reset(); continue; }
        if (r[0] == "rule") { b->addLine(r[1]); continue; }
        if (!e) {
            e = b->build();
            wk.clear();
            for (const auto& s : webKitRuleLists(*b)) { bool ok; wk.push_back(Json::parse(s, &ok)); check(at + " WebKit list is JSON", ok); }
        }
        if (r[0] == "block") {
            same(at, yes(e->shouldBlock(r[1], r[2])), r[3]);
            if (name != "regular expressions") {
                bool any = false;
                for (const auto& l : wk) any = any || webKitBlocks(l, lowerAscii(r[1]), r[2]);
                same(at + " in WebKit's rules", yes(any), r[3]);
            }
        } else if (r[0] == "blockedDomain") same(at, yes(e->isBlockedDomain(r[1])), r[2]);
        else if (r[0] == "site") same(at, list(e->siteSelectorsFor(r[1])), r[2]);
        else if (r[0] == "skipped") same(at, std::to_string(b->skipped()), r[1]);
        else if (r[0] == "generic") same(at, list(e->genericSelectors()), r[1]);
        else if (r[0] == "lowly") same(at, list(e->genericLowly()), r[1]);
        else if (r[0] == "keyed") same(at, list(e->genericFor(unlist(r[1]))), r[2]);
        else if (r[0] == "except") { const auto x = e->exceptionsFor(r[1]); same(at, list({x.begin(), x.end()}), r[2]); }
        else check(at + " unknown question", false);
    }
}

static void omniSearch(const std::string& dir) {
    const long long now = 1800000000000LL;
    std::vector<OmniEntry> open, hist;
    for (const auto& [n, r] : rows(dir + "/omni.tsv")) {
        if (r[0] == "case") { open.clear(); hist.clear(); }
        else if (r[0] == "open") open.push_back({r[1], r[2], true});
        else if (r[0] == "hist") hist.push_back({r[1], r[2], false, std::stoi(r[3]), now - std::stoll(r[4]) * 86400000LL});
        else {
            std::vector<std::string> got;
            for (const auto& e : omni::search(r[1], open, hist, now, std::stoi(r[2]))) got.push_back(e.url);
            same("omni.tsv:" + std::to_string(n) + " " + r[1], list(got), r[3]);
        }
    }
}

static void onlyHere(const std::string& builtin) {
    // Every pull can be reached in every corner at every inset.
    for (bool bottom : {false, true}) for (bool right : {false, true}) for (Pull p : {Pull::Left, Pull::Right, Pull::Down, Pull::Up})
        for (double i = orb::kInsetMin; i <= orb::kInsetMax; i += 4) {
            const double arm = orb::armDistance(p, {bottom, right}, i, orb::kSize);
            const bool toward = (p == Pull::Right && right) || (p == Pull::Left && !right) || (p == Pull::Down && bottom) || (p == Pull::Up && !bottom);
            check("pull within reach", arm > 30 && (toward ? arm < i + orb::kSize / 2 : arm == orb::kArm));
        }
    wall::WheelSteps w;
    check("one wheel notch, one step", w.add(120) == -1 && w.add(60) == 0 && w.add(60) == -1 && w.add(-120) == 1);
    check("a turn of the wheel starts over", w.add(100) == 0 && w.add(-100) == 0 && w.add(-20) == 1);
    check("a phone's tile is a phone page, a wide window's is wide", wall::tileAspect(400, 800) == 0.8 && wall::tileAspect(3000, 1000) == 1.6);

    // Built-in list: parses cleanly, blocks the obvious, spares the rest.
    FilterEngine::Builder b({}, true);
    b.addList(builtin);
    const auto e = b.build();
    same("built-in list skips", std::to_string(b.skipped()), "0");
    check("built-in ads", e->shouldBlock("https://securepubads.g.doubleclick.net/tag/js/gpt.js", "nytimes.com"));
    check("built-in analytics", e->shouldBlock("https://www.google-analytics.com/analytics.js", "a.com"));
    check("built-in pixel", e->shouldBlock("https://www.facebook.com/tr?id=1", "a.com"));
    check("built-in spares Facebook", !e->shouldBlock("https://www.facebook.com/home", "a.com"));
    check("built-in spares Wikipedia", !e->shouldBlock("https://en.wikipedia.org/wiki/Main_Page", "en.wikipedia.org"));
    const auto lists = webKitRuleLists(b);
    check("built-in fits one WebKit list", lists.size() == 1 && Json::parse(lists[0]).items().size() > 100);
    const Json last = Json::parse(lists[0]).items().back();
    check("the last word is that no page itself is blocked", last["action"]["type"].asString() == "ignore-previous-rules" && last["trigger"]["load-context"].items()[0].asString() == "top-frame");
    check("cookies off everywhere, then off except where allowed", webKitCookieRules({}).find("unless-domain") == std::string::npos && Json::parse(webKitCookieRules({"a.com", "b\"d"})).items()[0]["trigger"]["unless-domain"].items().size() == 1);
    check("small lists are split", webKitRuleLists(b, 50).size() == 1);  // never below 1000 rules a list

    // Site rules.
    SiteRules rules;
    check("cookies are refused until allowed", !rules.cookiesAllowed("a.com"));
    rules.update("www.shop.com", [](SiteRule& r) { r.cookies = true; });
    check("allowing covers subdomains, not lookalikes", rules.cookiesAllowed("login.shop.com") && !rules.cookiesAllowed("notshop.com") && !rules.cookiesAllowed("com"));
    check("a cookie switch doesn't count as changing the page", !rules.of("shop.com").changesPage());
    rules.update("shop.com", [](SiteRule& r) { r.zaps.push_back(".x</script>"); r.set("bg", Json("#112233")); r.set("fg", Json("red;}")); });
    check("closest changed site wins", rules.forPage("m.shop.com").zaps.size() == 1);
    check("a colour is a colour or nothing", rules.of("shop.com").background == "#112233" && rules.of("shop.com").textColor.empty());
    SiteRules again;
    again.load(rules.dump());
    same("site rules survive a save", again.dump(), rules.dump());
    check("no script can be ended early from a rule", scripts::siteRules(rules).find("</script>") == std::string::npos);
    rules.refuseCookies("login.shop.com");
    check("cookies taken back from the parent", !rules.cookiesAllowed("login.shop.com") && !rules.cookiesAllowed("shop.com") && rules.of("shop.com").zaps.size() == 1);
    rules.update("shop.com", [](SiteRule& r) { r = SiteRule(); });
    check("an empty rule is forgotten", rules.all().empty());
    check("bad files are survived", (again.load("{\"a\":"), again.all().empty()));

    // Scripts and messages.
    PageSwitches s;
    s.globalCss = "/* __TOKEN__ */ a{content:\"</script>\"}";
    const std::string p = scripts::page("var C=__CFG__;var T='__TOKEN__';", "secret-token-123456", s, *e);
    check("settings can't pick up the token", p.find("/* __TOKEN__ */") != std::string::npos && p.find("T='secret-token-123456'") != std::string::npos);
    PageMessage m;
    check("message", PageMessage::parse("brwsr:secret-token-123456:survey:[\".a\"]", "secret-token-123456", m) && m.kind == "survey" && m.body.items().size() == 1);
    check("message with the wrong secret", !PageMessage::parse("brwsr:guess:survey:[]", "secret-token-123456", m) && !PageMessage::parse("brwsr::survey:[]", "", m));

    // History and the first wall.
    const long long now = 1800000000000LL;
    History h;
    for (int i = 0; i < 3300; i++) h.record("https://s" + std::to_string(i) + ".com/", "", now + i);
    check("history is capped, oldest first", h.entries().size() <= 3000 && h.entries().size() > 2700 && h.titleOf("https://s0.com/").empty());
    h.clear();
    h.record("https://a.com/", "A", now);
    h.record("http://www.a.com/#x", "", now + 1);
    check("one page, two visits, title kept", h.entries().size() == 1 && h.entries()[0].visits == 2 && h.titleOf("https://a.com") == "A");
    h.record("file:///etc/passwd", "x", now);
    check("only web pages are remembered", h.entries().size() == 1);
    History h2;
    h2.load(h.dump());
    same("history survives a save", h2.dump(), h.dump());
    TopSites t;
    t.load("", now);
    check("a first wall to start from", t.ranked(now).size() == 8 && t.ranked(now)[0].host == "en.wikipedia.org");
    for (int i = 0; i < 3; i++) t.recordVisit("https://daily.com/x?y", "Daily", now);
    check("visits rise", t.ranked(now)[0].host == "daily.com" && t.ranked(now)[0].url == "https://daily.com/");
    t.pin("https://github.com/", "", now);
    check("pinned first", t.ranked(now)[0].host == "github.com");
    t.hide("github.com");
    check("removed is removed", t.ranked(now).size() == 8);
    check("schemes that reach into a desktop app are never followed", nav::classify("qrc:/main.qml", true) == LinkKind::Blocked && nav::classify("devtools://x", true) == LinkKind::Blocked);
}

static void realLists(int argc, char** argv) {
    using clock = std::chrono::steady_clock;
    const auto ms = [](clock::time_point a) { return std::chrono::duration<double, std::milli>(clock::now() - a).count(); };
    auto t = clock::now();
    FilterEngine::Builder b({}, true);
    for (int i = 3; i < argc; i++) b.addList(read(argv[i]));
    const auto e = b.build();
    std::printf("real lists: %zu network rules, %zu generic hiding rules, %d skipped, built in %.0f ms\n", e->networkRuleCount(), e->genericSelectors().size(), b.skipped(), ms(t));
    const char* urls[] = {"https://securepubads.g.doubleclick.net/tag/js/gpt.js", "https://www.googletagmanager.com/gtm.js?id=GTM-X", "https://cdn.jsdelivr.net/npm/jquery@3/dist/jquery.min.js",
                          "https://upload.wikimedia.org/wikipedia/commons/a/a9/Example.jpg", "https://news.ycombinator.com/news.css?abc"};
    t = clock::now();
    int hits = 0;
    for (int i = 0; i < 2000; i++) for (const char* u : urls) hits += e->shouldBlock(u, "example.com");
    const double us = ms(t) * 1000 / 10000;
    std::printf("            %.1f microseconds a request\n", us);
    check("real lists block ads", e->shouldBlock(urls[0], "example.com") && e->shouldBlock(urls[1], "example.com"));
    check("real lists spare the rest", !e->shouldBlock(urls[2], "example.com") && !e->shouldBlock(urls[3], "en.wikipedia.org"));
    check("fast enough", us < 200 && hits >= 0);
    t = clock::now();
    size_t bytes = 0;
    const auto lists = webKitRuleLists(b);
    for (const auto& l : lists) bytes += l.size();
    std::printf("            %zu WebKit lists, %.1f MB, made in %.0f ms\n", lists.size(), bytes / 1e6, ms(t));
}

int main(int argc, char** argv) {
    if (argc < 3) { std::cout << "usage: test_core <fixtures> <builtin.txt> [lists]\n"; return 2; }
    logic(argv[1]);
    filters(argv[1]);
    omniSearch(argv[1]);
    onlyHere(read(argv[2]));
    if (argc > 3) realLists(argc, argv);
    std::cout << passed << " passed, " << failed << " failed\n";
    return failed ? 1 : 0;
}
