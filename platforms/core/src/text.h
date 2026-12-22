#pragma once
// Small text helpers. All strings are UTF-8. Nothing here depends on Qt or Apple frameworks.
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace brwsr {

bool isSpace(unsigned char c);
std::string trim(std::string_view s);
/** Lower-cases ASCII, Latin, Greek and Cyrillic letters; anything else is left alone. */
std::string lower(std::string_view s);
/** ASCII only, and faster: for addresses. */
std::string lowerAscii(std::string_view s);
bool startsWith(std::string_view s, std::string_view p);
bool endsWith(std::string_view s, std::string_view p);
bool contains(std::string_view s, std::string_view p);
std::string removePrefix(std::string s, std::string_view p);
std::string trimEndOf(std::string s, char c);
/** The part before the first [d]; the whole string when there is none. */
std::string before(std::string_view s, char d);
/** The part after the last [d]; [none] when there is none. */
std::string afterLast(std::string_view s, char d, std::string_view none);
std::vector<std::string> split(std::string_view s, char d);
std::vector<std::string> words(std::string_view s);
std::string join(const std::vector<std::string>& v, std::string_view sep);
std::string replaceAll(std::string s, std::string_view from, std::string_view to);
/** application/x-www-form-urlencoded, as a search address wants it: space becomes +. */
std::string formEncode(std::string_view s);

/** Code points of [s]; invalid bytes come out as U+FFFD. */
std::vector<uint32_t> decodeUtf8(std::string_view s);
void appendUtf8(std::string& out, uint32_t cp);

}  // namespace brwsr
