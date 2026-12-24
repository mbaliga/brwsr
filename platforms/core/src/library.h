#pragma once
// What brwsr remembers, on this device only: history, the sites on the first wall, and the
// address bar's local search. Twin of core/Omni.kt, data/History.kt and data/TopSites.kt.
#include <map>
#include <string>
#include <string_view>
#include <vector>

#include "json.h"

namespace brwsr {

struct OmniEntry {
    std::string url, title;
    bool open = false;
    int visits = 1;
    long long lastVisit = 0;
};

namespace omni {
/** Identity of a page: no scheme, no www, no fragment, no trailing slash, lower-case. */
std::string key(std::string_view url);
/** Open pages first, then history, by how well the words match and how recent and frequent it is. */
std::vector<OmniEntry> search(std::string_view query, const std::vector<OmniEntry>& open, const std::vector<OmniEntry>& history, long long now, int limit = 6);
}  // namespace omni

class History {
public:
    void load(std::string_view json);
    std::string dump() const;
    std::vector<OmniEntry> entries() const;
    std::string titleOf(std::string_view url) const;
    void record(const std::string& url, const std::string& title, long long now);
    void updateTitle(const std::string& url, const std::string& title);
    void clear() { pages_.clear(); }

private:
    static constexpr size_t kMax = 3000, kSlack = 200;
    std::map<std::string, OmniEntry> pages_;
};

struct Site {
    std::string host, url, title;
    int visits = 0;
    long long lastVisit = 0;
    bool pinned = false, hidden = false;
};

/** Sites ranked by visits that fade with a two-week half-life, pinned first. */
class TopSites {
public:
    void load(std::string_view json, long long now);
    std::string dump() const;
    std::vector<Site> ranked(long long now, int limit = 24) const;
    void recordVisit(const std::string& url, const std::string& title, long long now);
    void pin(const std::string& url, const std::string& title, long long now);
    void unpin(const std::string& host);
    void hide(const std::string& host);
    bool isPinned(const std::string& host) const;
    void reset(long long now);

private:
    std::map<std::string, Site> sites_;
};

}  // namespace brwsr
