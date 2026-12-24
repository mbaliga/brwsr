#include "library.h"

#include <algorithm>
#include <cmath>
#include <optional>
#include <set>

#include "address.h"
#include "text.h"

namespace brwsr {

namespace {
double fade(long long then, long long now) { return std::exp(-static_cast<double>(std::max(0LL, now - then)) / 86400000.0 * 0.0495); }
}  // namespace

namespace omni {

std::string key(std::string_view url) {
    std::string s = removePrefix(removePrefix(lower(trim(url)), "https://"), "http://");
    return trimEndOf(before(removePrefix(s, "www."), '#'), '/');
}

/** Every typed word must hit the address or the title. */
static std::optional<double> match(const OmniEntry& e, const std::vector<std::string>& tokens) {
    const std::string k = key(e.url), host = before(k, '/'), title = lower(e.title);
    double score = 0;
    for (const auto& t : tokens) {
        if (startsWith(host, t)) score += 3.0;
        else if (contains(host, t)) score += 2.2;
        else if (startsWith(title, t) || contains(title, " " + t)) score += 2.0;
        else if (contains(k, t)) score += 1.5;
        else if (contains(title, t)) score += 1.0;
        else return std::nullopt;
    }
    return score;
}

std::vector<OmniEntry> search(std::string_view query, const std::vector<OmniEntry>& open, const std::vector<OmniEntry>& history, long long now, int limit) {
    std::vector<OmniEntry> out;
    const auto tokens = words(lower(query));
    if (tokens.empty()) return out;
    std::vector<std::pair<double, const OmniEntry*>> a, b;
    std::set<std::string> seen;
    for (const auto& e : open) {
        seen.insert(key(e.url));
        if (const auto m = match(e, tokens)) a.emplace_back(*m, &e);
    }
    for (const auto& e : history) {
        if (seen.count(key(e.url))) continue;
        if (const auto m = match(e, tokens)) b.emplace_back(*m + 0.5 * std::log(e.visits + 1.0) * fade(e.lastVisit, now), &e);
    }
    const auto byScore = [](const auto& x, const auto& y) { return x.first > y.first; };
    std::stable_sort(a.begin(), a.end(), byScore);
    std::stable_sort(b.begin(), b.end(), byScore);
    a.insert(a.end(), b.begin(), b.end());
    for (const auto& x : a) {
        if (static_cast<int>(out.size()) >= limit) break;
        out.push_back(*x.second);
    }
    return out;
}

}  // namespace omni

void History::load(std::string_view text) {
    pages_.clear();
    const Json all = Json::parse(text);
    for (const auto& o : all.items()) {
        OmniEntry e{o["u"].asString(), o["t"].asString(), false, o["v"].asInt(1), o["l"].asLong()};
        if (nav::isWeb(e.url)) pages_[omni::key(e.url)] = e;
    }
}

std::string History::dump() const {
    Json a = Json::array();
    for (const auto& p : pages_) {
        const auto& e = p.second;
        a.push(Json::object().set("u", e.url).set("t", e.title).set("v", e.visits).set("l", e.lastVisit));
    }
    return a.dump();
}

std::vector<OmniEntry> History::entries() const {
    std::vector<OmniEntry> v;
    v.reserve(pages_.size());
    for (const auto& p : pages_) v.push_back(p.second);
    return v;
}

std::string History::titleOf(std::string_view url) const {
    const auto it = pages_.find(omni::key(url));
    return it == pages_.end() ? std::string() : it->second.title;
}

void History::record(const std::string& url, const std::string& title, long long now) {
    if (!nav::isWeb(url)) return;
    auto& e = pages_[omni::key(url)];
    const bool fresh = e.url.empty();
    e.url = url;
    if (!trim(title).empty()) e.title = title;
    e.visits = fresh ? 1 : e.visits + 1;
    e.lastVisit = now;
    if (pages_.size() <= kMax) return;
    std::vector<std::pair<long long, std::string>> byAge;
    for (const auto& p : pages_) byAge.emplace_back(p.second.lastVisit, p.first);
    std::sort(byAge.begin(), byAge.end());
    for (size_t i = 0, n = pages_.size() - kMax + kSlack; i < n; i++) pages_.erase(byAge[i].second);
}

void History::updateTitle(const std::string& url, const std::string& title) {
    const auto it = pages_.find(omni::key(url));
    if (it != pages_.end() && !trim(title).empty()) it->second.title = title;
}

void TopSites::reset(long long now) {
    sites_.clear();
    static const std::pair<const char*, const char*> seeds[] = {
        {"en.wikipedia.org", "Wikipedia"}, {"duckduckgo.com", "DuckDuckGo"}, {"news.ycombinator.com", "Hacker News"}, {"github.com", "GitHub"},
        {"reddit.com", "Reddit"}, {"youtube.com", "YouTube"}, {"archive.org", "Internet Archive"}, {"theverge.com", "The Verge"},
    };
    long long i = 0;
    for (const auto& s : seeds) sites_[s.first] = {s.first, std::string("https://") + s.first + "/", s.second, 0, now - 60000 * i++, false, false};
}

void TopSites::load(std::string_view text, long long now) {
    sites_.clear();
    const Json all = Json::parse(text);
    for (const auto& m : all.members()) {
        const Json& o = m.second;
        Site s{m.first, o["url"].asString(), o["title"].asString(), o["visits"].asInt(), o["last"].asLong(), o["pinned"].asBool(), o["hidden"].asBool()};
        if (nav::isWeb(s.url)) sites_[s.host] = s;
    }
    if (sites_.empty()) reset(now);
}

std::string TopSites::dump() const {
    Json all = Json::object();
    for (const auto& p : sites_) {
        const auto& s = p.second;
        all.set(p.first, Json::object().set("url", s.url).set("title", s.title).set("visits", s.visits).set("last", s.lastVisit).set("pinned", s.pinned).set("hidden", s.hidden));
    }
    return all.dump();
}

std::vector<Site> TopSites::ranked(long long now, int limit) const {
    std::vector<Site> v;
    for (const auto& p : sites_) if (!p.second.hidden) v.push_back(p.second);
    std::stable_sort(v.begin(), v.end(), [now](const Site& a, const Site& b) {
        if (a.pinned != b.pinned) return a.pinned;
        return (a.visits + 1) * fade(a.lastVisit, now) > (b.visits + 1) * fade(b.lastVisit, now);
    });
    if (static_cast<int>(v.size()) > limit) v.resize(static_cast<size_t>(limit));
    return v;
}

void TopSites::recordVisit(const std::string& url, const std::string& title, long long now) {
    const std::string host = hosts::of(url);
    if (host.empty() || !nav::isWeb(url)) return;
    auto& s = sites_[host];
    if (s.host.empty()) {
        s.host = host;
        const size_t i = url.find("://") + 3;
        s.url = url.substr(0, std::min(url.size(), url.find_first_of("/?#", i))) + "/";
        s.title = hosts::displayName(host);
    }
    // The first page's title often is the site's name; later ones are articles.
    if (s.visits == 0 && !trim(title).empty()) s.title = title;
    s.visits++;
    s.lastVisit = now;
    s.hidden = false;
}

void TopSites::pin(const std::string& url, const std::string& title, long long now) {
    const std::string host = hosts::of(url);
    if (host.empty() || !nav::isWeb(url)) return;
    auto& s = sites_[host];
    if (s.host.empty()) s = {host, url, title.empty() ? hosts::displayName(host) : title, 0, now, false, false};
    s.pinned = true;
    s.hidden = false;
}
void TopSites::unpin(const std::string& host) {
    const auto it = sites_.find(host);
    if (it != sites_.end()) it->second.pinned = false;
}
void TopSites::hide(const std::string& host) {
    const auto it = sites_.find(host);
    if (it != sites_.end()) { it->second.hidden = true; it->second.pinned = false; }
}
bool TopSites::isPinned(const std::string& host) const {
    const auto it = sites_.find(host);
    return it != sites_.end() && it->second.pinned;
}

}  // namespace brwsr
