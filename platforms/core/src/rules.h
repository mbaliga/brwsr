#pragma once
// What the user decided about each site, the settings, and the scripts that carry them into a page.
// Twin of data/SiteRules.kt and web/Scripts.kt; the scripts themselves are the Android app's own.
#include <functional>
#include <map>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

#include "filters.h"
#include "json.h"

namespace brwsr {

/** One site's changes, held as the JSON it is saved as, with everything unknown or unsafe dropped. */
class SiteRule {
public:
    SiteRule() = default;
    static SiteRule fromJson(const Json& o);
    Json toJson() const;
    /** What the page script reads. */
    Json toPage() const;

    bool isEmpty() const;
    /** Whether the page itself has to know: some switches only matter outside it. */
    bool changesPage() const;

    std::vector<std::string> zaps;
    std::vector<std::pair<std::string, int>> textZaps;
    std::string css, font = "Site", textCase = "Site", background, textColor, linkColor;
    bool nakd = false, adblockOff = false, desktop = false, jsOff = false, dark = false, unstick = false, hideImages = false, cookies = false;
    int textZoom = 100;

    /** Sets a switch or value by its saved name; false when there is no such name. */
    bool set(const std::string& name, const Json& value);
};

class SiteRules {
public:
    void load(std::string_view json);
    std::string dump() const;

    SiteRule of(std::string_view host) const;
    /** Its own changes, or its nearest parent domain's. */
    SiteRule forPage(std::string_view host) const;
    /** Allowing cookies on example.com covers its subdomains, where the sign-in page often lives. */
    bool cookiesAllowed(std::string_view host) const;
    /** Hosts whose cookies are allowed. */
    std::vector<std::string> cookieHosts() const;
    void update(std::string_view host, const std::function<void(SiteRule&)>& change);
    /** Takes the cookie permission back wherever it sits: the host or a parent domain. */
    void refuseCookies(std::string_view host);
    const std::map<std::string, SiteRule>& all() const { return all_; }

private:
    std::map<std::string, SiteRule> all_;
};

struct PageSwitches {
    bool cosmetic = true;
    bool gpc = true;
    std::string globalCss;
};

namespace scripts {
/** page.js with its settings filled in. [token] is the secret its messages carry. */
std::string page(const std::string& pageJs, const std::string& token, const PageSwitches& s, const FilterEngine& engine);
std::string zappr(const std::string& zapprJs, const std::string& token);
/**
 * Every site's changes in one script that applies only the current site's. For engines where our
 * scripts run in a world of their own: the page can't see it, so it can't read off the others.
 */
std::string siteRules(const SiteRules& rules);
std::string hideCss(const std::vector<std::string>& selectors);
/** CSS for one page: its site's own rules, minus the exceptions. */
std::string siteCss(const FilterEngine& engine, std::string_view host);
/** CSS for the class and id names a page reported. */
std::string surveyCss(const FilterEngine& engine, std::string_view host, const std::vector<std::string>& keys);
}  // namespace scripts

/** A message from our own page script: brwsr:<token>:<kind>:<json>. */
struct PageMessage {
    std::string kind;
    Json body;
    static bool parse(std::string_view text, std::string_view token, PageMessage& out);
};

}  // namespace brwsr
