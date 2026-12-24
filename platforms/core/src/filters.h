#pragma once
// The blocker. Twin of adblock/FilterEngine.kt: the same syntax, the same skips, and both pass
// fixtures/filters.tsv. It differs only in how it holds the rules: patterns are matched where they
// lie instead of being compiled to regular expressions, and domains are kept as 64-bit hashes, so
// half a million rules fit on a phone.
#include <cstdint>
#include <functional>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace brwsr {

/** Tests one address. Made from a /regex/ rule by the platform's own regular expressions. */
using RegexTest = std::function<bool(std::string_view)>;
/** Gives an empty function for a pattern it can't compile. */
using RegexMaker = std::function<RegexTest(const std::string& pattern)>;

struct FilterListSpec {
    std::string id, title, what, url;
    /** Whole-domain lists: hundreds of thousands of names. */
    bool domainsOnly;
    static const std::vector<FilterListSpec>& all();
};

/** One network rule as written, for engines that take rules rather than ask about each request. */
struct NetRule {
    std::string pattern;
    signed char party = 0;  // 0 any, 1 third-party only, -1 first-party only
    bool allow = false;
    std::vector<std::string> include, exclude;
    RegexTest regex;  // set for /regex/ rules
};

class FilterEngine {
public:
    class Builder;

    /** Should a sub-resource request to [url], made by a page on [pageHost], be refused? */
    bool shouldBlock(std::string_view url, std::string_view pageHost) const;
    /** Domain-only check, for jumps and pop-ups. */
    bool isBlockedDomain(std::string_view host) const;
    std::vector<std::string> siteSelectorsFor(std::string_view host) const;
    /** Generic selectors that could match, given the .class and #id names a page has. */
    std::vector<std::string> genericFor(const std::vector<std::string>& keys) const;
    std::unordered_set<std::string> exceptionsFor(std::string_view host) const;
    const std::vector<std::string>& genericSelectors() const { return generic_; }
    const std::vector<std::string>& genericLowly() const { return lowly_; }
    size_t networkRuleCount() const { return blockedDomains_.size() + blockRules_; }

    static std::vector<std::string> literalTokens(std::string_view pattern);
    /** Adblock pattern against an address, both lower-case. */
    static bool matches(std::string_view pattern, std::string_view url);

private:
    friend class Builder;
    struct Index {
        std::vector<std::pair<uint32_t, uint32_t>> byToken;  // (token hash, rule), sorted
        std::vector<uint32_t> untokened;
    };
    bool matchAny(const Index& index, std::string_view url, std::string_view pageHost, bool thirdParty) const;
    bool ruleMatches(const NetRule& r, std::string_view url, std::string_view pageHost, bool thirdParty) const;

    std::vector<uint64_t> blockedDomains_, allowedDomains_;  // sorted hashes
    std::vector<NetRule> rules_;
    size_t blockRules_ = 0;
    Index block_, allow_;
    std::vector<std::string> generic_, lowly_;
    std::unordered_map<std::string, std::vector<std::string>> keyed_, site_, siteExceptions_;
};

class FilterEngine::Builder {
public:
    /** [keepNames] also keeps blocked and allowed domains as text, for ruleSource(). */
    explicit Builder(RegexMaker regex = {}, bool keepNames = false);
    Builder& addList(std::string_view text);
    void addLine(std::string_view line);
    std::shared_ptr<const FilterEngine> build();
    int skipped() const { return skipped_; }

    const std::vector<std::string>& blockedNames() const { return blockedNames_; }
    const std::vector<std::string>& allowedNames() const { return allowedNames_; }
    const std::vector<NetRule>& netRules() const { return rules_; }

private:
    bool parseCosmetic(std::string_view line);
    bool parseHosts(std::string_view line);
    void parseNetwork(std::string_view line);
    void domain(const std::string& name, bool allow);

    RegexMaker regex_;
    bool keepNames_;
    std::vector<uint64_t> blocked_, allowed_;
    std::vector<std::string> blockedNames_, allowedNames_;
    std::vector<NetRule> rules_;
    std::vector<std::string> generic_;
    std::unordered_set<std::string> genericSeen_;
    std::unordered_map<std::string, std::vector<std::string>> site_, siteExceptions_;
    int skipped_ = 0;
};

/** The same rules as WebKit content rule lists, at most [perList] rules in each. */
std::vector<std::string> webKitRuleLists(const FilterEngine::Builder& rules, size_t perList = 40000);
/** One WebKit list that keeps cookies off every request, except on pages of [allowedHosts]. */
std::string webKitCookieRules(const std::vector<std::string>& allowedHosts);

}  // namespace brwsr
