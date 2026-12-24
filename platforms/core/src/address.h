#pragma once
// Addresses: what was typed, where it may go, and what a site is. The C++ twin of the Android
// app's core/Hosts.kt, NavPolicy.kt, UrlInput.kt and WebSuggest.kt; both pass fixtures/logic.tsv.
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace brwsr {

namespace hosts {
/** Lower-case host without a leading "www."; empty when there is none. */
std::string of(std::string_view url);
/** Approximate registrable domain: a.b.example.co.uk gives example.co.uk. */
std::string registrable(std::string_view host);
bool isThirdParty(std::string_view requestHost, std::string_view pageHost);
/** a.b.com gives [a.b.com, b.com, com]. */
std::vector<std::string> suffixes(std::string_view host);
std::string displayName(std::string_view host);
}  // namespace hosts

enum class LinkKind { Web, External, Blocked };

namespace nav {
std::string schemeOf(std::string_view url);
bool isWeb(std::string_view url);
/** Another app opens only for something the user tapped, and never for schemes that reach into this one. */
LinkKind classify(std::string_view url, bool hasGesture);
/** Names that only mean something on this device or network, where https rarely exists. */
bool isLocal(std::string_view host);
/** The https form of a public http address; empty when it should be left as it is. */
std::string upgrade(std::string_view url);
}  // namespace nav

struct SearchEngine {
    std::string id, label, templ, suggest;
    static const std::vector<SearchEngine>& all();
    /** DuckDuckGo when [id] is unknown. */
    static const SearchEngine& byId(std::string_view id);
};

namespace url_input {
std::string resolve(std::string_view raw, const SearchEngine& engine);
/** What another app handed over. Never returns anything but http(s) or nothing. */
std::string fromOutside(std::string_view text, const SearchEngine& engine);
bool looksLikeAddress(std::string_view raw);
bool schemeWasGuessed(std::string_view raw, std::string_view resolved);
std::string search(std::string_view query, const SearchEngine& engine);
std::string pretty(std::string_view url);
}  // namespace url_input

namespace web_suggest {
/** Only words someone would search for may leave the device, never an address. */
bool shouldAsk(std::string_view typed);
std::string requestUrl(std::string_view typed, const SearchEngine& engine);
std::vector<std::string> parse(std::string_view body, std::string_view typed, int limit = 4);
}  // namespace web_suggest

namespace download_name {
/** A site suggests file names, so nothing in them is trusted. */
std::string clean(std::string_view raw);
/** Empty when the size is unknown. */
std::string size(long long bytes);
}  // namespace download_name

}  // namespace brwsr
