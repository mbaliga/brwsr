#pragma once
// Just enough JSON for brwsr's own files, the page scripts' settings and the messages they send.
#include <map>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace brwsr {

class Json {
public:
    enum class Type { Null, Bool, Number, String, Array, Object };

    Json() = default;
    Json(bool b) : type_(Type::Bool), bool_(b) {}
    Json(double n) : type_(Type::Number), num_(n) {}
    Json(int n) : Json(static_cast<double>(n)) {}
    Json(long long n) : Json(static_cast<double>(n)) {}
    Json(std::string s) : type_(Type::String), str_(std::move(s)) {}
    Json(const char* s) : Json(std::string(s)) {}
    static Json array() { Json j; j.type_ = Type::Array; return j; }
    static Json object() { Json j; j.type_ = Type::Object; return j; }

    /** Null on anything malformed, with [ok] set to false. */
    static Json parse(std::string_view text, bool* ok = nullptr);
    std::string dump() const;
    static std::string quote(std::string_view s);

    Type type() const { return type_; }
    bool isObject() const { return type_ == Type::Object; }
    bool isArray() const { return type_ == Type::Array; }
    bool isString() const { return type_ == Type::String; }

    bool asBool(bool def = false) const { return type_ == Type::Bool ? bool_ : def; }
    double asNumber(double def = 0) const { return type_ == Type::Number ? num_ : def; }
    int asInt(int def = 0) const;
    long long asLong(long long def = 0) const;
    std::string asString(const std::string& def = {}) const { return type_ == Type::String ? str_ : def; }

    const std::vector<Json>& items() const& { return items_; }
    /** Of a temporary they are handed over: a loop over Json::parse(…).items() would read freed memory otherwise. */
    std::vector<Json> items() && { return std::move(items_); }
    void push(Json v) { items_.push_back(std::move(v)); }

    /** Object members keep the order they were written in. */
    const std::vector<std::pair<std::string, Json>>& members() const { return members_; }
    const Json& operator[](std::string_view key) const;
    Json& set(const std::string& key, Json v);

private:
    void write(std::string& out) const;
    Type type_ = Type::Null;
    bool bool_ = false;
    double num_ = 0;
    std::string str_;
    std::vector<Json> items_;
    std::vector<std::pair<std::string, Json>> members_;
};

}  // namespace brwsr
