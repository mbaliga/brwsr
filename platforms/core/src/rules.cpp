#include "rules.h"

#include <algorithm>

#include "address.h"
#include "text.h"

namespace brwsr {

namespace {
const std::map<std::string, std::string>& fonts() {
    static const std::map<std::string, std::string> m = {
        {"Sans", "system-ui, -apple-system, Roboto, sans-serif"}, {"Serif", "Georgia, 'Noto Serif', serif"}, {"Mono", "ui-monospace, 'Roboto Mono', monospace"},
    };
    return m;
}
const std::map<std::string, std::string>& cases() {
    static const std::map<std::string, std::string> m = {{"Lower", "lowercase"}, {"Upper", "uppercase"}, {"Title", "capitalize"}};
    return m;
}
std::string color(const std::string& s) {
    if (s.size() != 7 || s[0] != '#') return {};
    for (size_t i = 1; i < 7; i++) if (!((s[i] >= '0' && s[i] <= '9') || (s[i] >= 'a' && s[i] <= 'f') || (s[i] >= 'A' && s[i] <= 'F'))) return {};
    return s;
}
std::string keyOf(std::string_view host) { return removePrefix(lowerAscii(host), "www."); }
}  // namespace

bool SiteRule::set(const std::string& n, const Json& v) {
    if (n == "css") css = v.asString();
    else if (n == "nakd") nakd = v.asBool();
    else if (n == "adblockOff") adblockOff = v.asBool();
    else if (n == "desktop") desktop = v.asBool();
    else if (n == "jsOff") jsOff = v.asBool();
    else if (n == "dark") dark = v.asBool();
    else if (n == "unstick") unstick = v.asBool();
    else if (n == "hideImages") hideImages = v.asBool();
    else if (n == "cookies") cookies = v.asBool();
    else if (n == "font") font = fonts().count(v.asString()) ? v.asString() : "Site";
    else if (n == "textCase") textCase = cases().count(v.asString()) ? v.asString() : "Site";
    else if (n == "textZoom") textZoom = std::clamp(v.asInt(100), 50, 300);
    else if (n == "bg") background = color(v.asString());
    else if (n == "fg") textColor = color(v.asString());
    else if (n == "link") linkColor = color(v.asString());
    else return false;
    return true;
}

SiteRule SiteRule::fromJson(const Json& o) {
    SiteRule r;
    for (const auto& m : o.members()) r.set(m.first, m.second);
    for (const auto& z : o["zaps"].items()) if (z.isString()) r.zaps.push_back(z.asString());
    for (const auto& z : o["textZaps"].items()) if (z["t"].isString()) r.textZaps.emplace_back(z["t"].asString(), std::clamp(z["u"].asInt(), 0, 20));
    return r;
}

Json SiteRule::toJson() const {
    Json z = Json::array(), t = Json::array();
    for (const auto& s : zaps) z.push(s);
    for (const auto& s : textZaps) t.push(Json::object().set("t", s.first).set("u", s.second));
    return Json::object().set("zaps", z).set("textZaps", t).set("css", css).set("nakd", nakd).set("adblockOff", adblockOff).set("desktop", desktop)
        .set("jsOff", jsOff).set("dark", dark).set("unstick", unstick).set("hideImages", hideImages).set("font", font).set("textZoom", textZoom)
        .set("textCase", textCase).set("cookies", cookies).set("bg", background).set("fg", textColor).set("link", linkColor);
}

Json SiteRule::toPage() const {
    const Json all = toJson();
    Json o = Json::object();
    o.set("zaps", all["zaps"]).set("textZaps", all["textZaps"]);
    if (!trim(css).empty()) o.set("css", css);
    if (nakd) o.set("nakd", true);
    if (dark) o.set("dark", true);
    if (unstick) o.set("unstick", true);
    if (hideImages) o.set("hideImages", true);
    if (adblockOff) o.set("adblockOff", true);
    if (fonts().count(font)) o.set("font", fonts().at(font));
    if (cases().count(textCase)) o.set("textCase", cases().at(textCase));
    if (!background.empty()) o.set("bg", background);
    if (!textColor.empty()) o.set("fg", textColor);
    if (!linkColor.empty()) o.set("link", linkColor);
    return o;
}

bool SiteRule::isEmpty() const { return toJson().dump() == SiteRule().toJson().dump(); }

bool SiteRule::changesPage() const {
    SiteRule r = *this;
    r.cookies = r.desktop = r.jsOff = false;
    r.textZoom = 100;
    return !r.isEmpty();
}

void SiteRules::load(std::string_view text) {
    all_.clear();
    const Json o = Json::parse(text);
    for (const auto& m : o.members()) if (m.second.isObject()) all_[keyOf(m.first)] = SiteRule::fromJson(m.second);
}

std::string SiteRules::dump() const {
    Json o = Json::object();
    for (const auto& r : all_) o.set(r.first, r.second.toJson());
    return o.dump();
}

SiteRule SiteRules::of(std::string_view host) const {
    const auto it = all_.find(keyOf(host));
    return it == all_.end() ? SiteRule() : it->second;
}

SiteRule SiteRules::forPage(std::string_view host) const {
    for (const auto& h : hosts::suffixes(keyOf(host))) {
        const auto it = all_.find(h);
        if (it != all_.end() && it->second.changesPage()) return it->second;
    }
    return {};
}

bool SiteRules::cookiesAllowed(std::string_view host) const {
    if (host.empty()) return false;
    for (const auto& h : hosts::suffixes(keyOf(host))) {
        const auto it = all_.find(h);
        if (it != all_.end() && it->second.cookies) return true;
    }
    return false;
}

std::vector<std::string> SiteRules::cookieHosts() const {
    std::vector<std::string> out;
    for (const auto& r : all_) if (r.second.cookies) out.push_back(r.first);
    return out;
}

void SiteRules::update(std::string_view host, const std::function<void(SiteRule&)>& change) {
    const std::string k = keyOf(host);
    if (k.empty()) return;
    SiteRule r = of(k);
    change(r);
    if (r.isEmpty()) all_.erase(k); else all_[k] = r;
}

void SiteRules::refuseCookies(std::string_view host) {
    for (const auto& h : hosts::suffixes(keyOf(host))) if (of(h).cookies) update(h, [](SiteRule& r) { r.cookies = false; });
}

namespace scripts {

std::string hideCss(const std::vector<std::string>& selectors) {
    std::string out;
    // One rule each: a bad selector then only drops itself.
    for (const auto& s : selectors) { out += s; out += "{display:none!important}\n"; }
    return out;
}

std::string page(const std::string& js, const std::string& token, const PageSwitches& s, const FilterEngine& engine) {
    const Json cfg = Json::object().set("cosmetic", s.cosmetic).set("lowly", hideCss(engine.genericLowly())).set("globalCss", s.globalCss).set("gpc", s.gpc);
    // The token first: text in the settings must not be able to stand in for it.
    std::string out = replaceAll(js, "__TOKEN__", token);
    const size_t i = out.find("__CFG__");
    if (i != std::string::npos) out.replace(i, 7, cfg.dump());
    return out;
}

std::string zappr(const std::string& js, const std::string& token) { return replaceAll(js, "__TOKEN__", token); }

std::string siteRules(const SiteRules& rules) {
    Json o = Json::object();
    for (const auto& r : rules.all()) if (r.second.changesPage()) o.set(r.first, r.second.toPage());
    return "(function(){var all=" + o.dump() +
           ",h=(location.hostname||'').toLowerCase().replace(/^www\\./,''),r={};"
           "while(h){if(Object.prototype.hasOwnProperty.call(all,h)){r=all[h];break;}var d=h.indexOf('.');if(d<0)break;h=h.slice(d+1);}"
           "if(window.__brwsr&&window.__brwsr.setRule)window.__brwsr.setRule(r);"
           "else Object.defineProperty(window,'__brwsrRule',{value:r,configurable:true,enumerable:false});})();";
}

std::string siteCss(const FilterEngine& engine, std::string_view host) { return hideCss(engine.siteSelectorsFor(host)); }

std::string surveyCss(const FilterEngine& engine, std::string_view host, const std::vector<std::string>& keys) {
    const auto except = engine.exceptionsFor(host);
    std::vector<std::string> v;
    for (auto& s : engine.genericFor(keys)) if (!except.count(s)) v.push_back(s);
    return hideCss(v);
}

}  // namespace scripts

bool PageMessage::parse(std::string_view text, std::string_view token, PageMessage& out) {
    const std::string head = "brwsr:" + std::string(token) + ":";
    if (token.size() < 16 || text.size() > 400000 || !startsWith(text, head)) return false;
    text.remove_prefix(head.size());
    const size_t c = text.find(':');
    if (c == std::string_view::npos) return false;
    bool ok = false;
    out.kind = std::string(text.substr(0, c));
    out.body = Json::parse(text.substr(c + 1), &ok);
    return ok;
}

}  // namespace brwsr
