#import "BRCore.h"

#include <algorithm>
#include <memory>

#include "address.h"
#include "feel.h"
#include "filters.h"
#include "json.h"
#include "library.h"
#include "rules.h"
#include "text.h"

using namespace brwsr;

static NSString *ns(const std::string &s) { return [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding] ?: @""; }
static std::string ss(NSString *s) { const char *c = s.UTF8String; return c ? std::string(c, [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding]) : std::string(); }
static long long now() { return (long long)([NSDate date].timeIntervalSince1970 * 1000); }
static NSString *readFile(NSString *path) { return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] ?: @""; }
static Pull pullBy(NSString *n) {
    for (Pull p : {Pull::Left, Pull::Right, Pull::Down}) if (ss(n) == orb::name(p)) return p;
    return Pull::Up;
}

/// The app never asks iOS where it is, and WebKit then leaves a page that asks waiting for good. So it is told no at once.
static const std::string kNoPlace = R"js((function () {
  if (typeof Geolocation !== 'function') return;
  var n = 0, g = Geolocation.prototype;
  function no(bad) { if (typeof bad === 'function') setTimeout(function () { bad({ code: 1, message: 'User denied Geolocation', PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 }); }, 0); }
  try {
    g.getCurrentPosition = function getCurrentPosition(ok, bad) { no(bad); };
    g.watchPosition = function watchPosition(ok, bad) { no(bad); return ++n; };
    g.clearWatch = function clearWatch() {};
  } catch (_) {}
})();
)js";

@implementation BRItem
- (instancetype)initWithUrl:(NSString *)url title:(NSString *)title host:(NSString *)host open:(BOOL)open pinned:(BOOL)pinned {
    if ((self = [super init])) { _url = [url copy]; _title = [title copy]; _host = [host copy]; _open = open; _pinned = pinned; }
    return self;
}
@end

@implementation BRScript
- (instancetype)initWithCode:(const std::string &)code inPage:(BOOL)inPage mainFrameOnly:(BOOL)mainFrameOnly {
    if ((self = [super init])) { _code = ns(code); _inPage = inPage; _mainFrameOnly = mainFrameOnly; }
    return self;
}
@end

@implementation BRFilters {
@public
    std::shared_ptr<const FilterEngine> _engine;
}
+ (instancetype)filtersFromFiles:(NSArray<NSString *> *)paths {
    // WebKit does the matching, and /regex/ rules can't be said to it, so none are compiled here.
    FilterEngine::Builder b([](const std::string &) { return RegexTest(); }, true);
    for (NSString *p in paths) {
        @autoreleasepool {
            NSData *d = [NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil];
            if (d) b.addList(std::string_view(static_cast<const char *>(d.bytes), d.length));
        }
    }
    BRFilters *f = [BRFilters new];
    f->_engine = b.build();
    f->_ruleCount = (NSInteger)f->_engine->networkRuleCount();
    NSMutableArray *lists = [NSMutableArray new];
    for (const auto &l : webKitRuleLists(b)) [lists addObject:ns(l)];
    f->_ruleLists = lists;
    return f;
}
@end

@implementation BRCore {
    NSString *_dir;
    SiteRules _rules;
    History _history;
    TopSites _top;
    std::string _page, _zappr, _reader, _bridge, _topJs, _world;
    BOOL _rulesDirty, _historyDirty, _topDirty;
}

- (instancetype)initWithDirectory:(NSString *)directory scripts:(NSString *)scripts {
    if (!(self = [super init])) return nil;
    _dir = [directory copy];
    [NSFileManager.defaultManager createDirectoryAtPath:_dir withIntermediateDirectories:YES attributes:@{NSFileProtectionKey : NSFileProtectionCompleteUntilFirstUserAuthentication} error:nil];
    auto js = [&](NSString *n) { return ss(readFile([scripts stringByAppendingPathComponent:n])); };
    _page = js(@"page.js"); _zappr = js(@"zappr.js"); _reader = js(@"reader.js");
    _bridge = js(@"bridge.js"); _topJs = js(@"top.js"); _world = js(@"world.js");
    auto saved = [&](NSString *n) { return ss(readFile([self->_dir stringByAppendingPathComponent:n])); };
    _rules.load(saved(@"sites.json"));
    _history.load(saved(@"history.json"));
    _top.load(saved(@"topsites.json"), now());
    _searchEngine = @"DuckDuckGo";
    _adblock = YES;
    _refuseCookies = YES;
    _filters = [BRFilters filtersFromFiles:@[]];
    return self;
}

- (void)save {
    auto put = [&](NSString *name, const std::string &text) {
        [[NSData dataWithBytes:text.data() length:text.size()] writeToFile:[self->_dir stringByAppendingPathComponent:name] options:NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil];
    };
    if (_rulesDirty) put(@"sites.json", _rules.dump());
    if (_historyDirty) put(@"history.json", _history.dump());
    if (_topDirty) put(@"topsites.json", _top.dump());
    _rulesDirty = _historyDirty = _topDirty = NO;
}

+ (NSArray<NSString *> *)searchEngines {
    NSMutableArray *a = [NSMutableArray new];
    for (const auto &e : SearchEngine::all()) [a addObject:ns(e.id)];
    return a;
}
- (const SearchEngine &)engine { return SearchEngine::byId(ss(_searchEngine)); }

- (NSString *)resolve:(NSString *)t { return ns(url_input::resolve(ss(t), self.engine)); }
- (NSString *)fromOutside:(NSString *)t { return ns(url_input::fromOutside(ss(t), self.engine)); }
- (NSString *)searchAddress:(NSString *)w { return ns(url_input::search(ss(w), self.engine)); }
+ (NSString *)hostOf:(NSString *)u { return ns(hosts::of(ss(u))); }
+ (NSString *)pretty:(NSString *)u { return ns(url_input::pretty(ss(u))); }
+ (NSString *)displayName:(NSString *)h { return ns(hosts::displayName(ss(h))); }
+ (NSString *)keyOf:(NSString *)u { return ns(omni::key(ss(u))); }
+ (BOOL)isWeb:(NSString *)u { return nav::isWeb(ss(u)); }
+ (NSInteger)classify:(NSString *)u tapped:(BOOL)t { return (NSInteger)nav::classify(ss(u), t); }
+ (NSString *)upgrade:(NSString *)u { return ns(nav::upgrade(ss(u))); }
- (BOOL)isAdJump:(NSString *)u from:(NSString *)h { return [self adblockOn:h] && _filters->_engine->isBlockedDomain(hosts::of(ss(u))); }
+ (NSString *)cleanName:(NSString *)n { return ns(download_name::clean(ss(n))); }
+ (NSString *)sizeText:(long long)b { return ns(download_name::size(b)); }

- (NSArray<BRItem *> *)find:(NSString *)query urls:(NSArray<NSString *> *)urls titles:(NSArray<NSString *> *)titles {
    std::vector<OmniEntry> open;
    for (NSUInteger i = 0; i < urls.count && i < titles.count; i++) open.push_back({ss(urls[i]), ss(titles[i]), true});
    NSMutableArray *out = [NSMutableArray new];
    for (const auto &e : omni::search(ss(query), open, _history.entries(), now()))
        [out addObject:[[BRItem alloc] initWithUrl:ns(e.url) title:ns(e.title) host:ns(hosts::of(e.url)) open:e.open pinned:NO]];
    return out;
}
- (NSString *)suggestAddress:(NSString *)t { return web_suggest::shouldAsk(ss(t)) ? ns(web_suggest::requestUrl(ss(t), self.engine)) : @""; }
+ (NSArray<NSString *> *)readSuggestions:(NSString *)body typed:(NSString *)typed {
    NSMutableArray *out = [NSMutableArray new];
    for (const auto &s : web_suggest::parse(ss(body), ss(typed))) [out addObject:ns(s)];
    return out;
}

+ (NSString *)pullWithDx:(double)dx dy:(double)dy { return @(orb::name(orb::direction(dx, dy))); }
+ (double)offsetFor:(double)d enabled:(BOOL)on { return orb::offset(d, on); }
+ (double)armAt:(NSString *)p corner:(NSString *)c inset:(double)inset { return orb::armDistance(pullBy(p), Corner::byName(ss(c)), inset, orb::kSize); }
+ (NSString *)actionOf:(NSString *)p canGoBack:(BOOL)b { return @(orb::name(orb::action(pullBy(p), b))); }
+ (BOOL)pull:(NSString *)p enabledOnPage:(BOOL)onPage canGoForward:(BOOL)f { return orb::enabled(pullBy(p), onPage, f); }
+ (NSString *)cornerNearX:(double)x y:(double)y width:(double)w height:(double)h { return ns(Corner::nearest(x, y, w, h).name()); }
+ (NSInteger)colsFrom:(NSInteger)start zoom:(double)z { return wall::colsFor((int)start, z); }
+ (double)tileAspectFor:(double)w height:(double)h { return wall::tileAspect(w, h); }

- (NSArray<BRScript *> *)pageScriptsWithToken:(NSString *)token {
    PageSwitches s;
    s.cosmetic = _adblock;
    const std::string t = ss(token);
    return @[
        [[BRScript alloc] initWithCode:replaceAll(_world, "__GPC__", "true") + kNoPlace inPage:YES mainFrameOnly:NO],
        [[BRScript alloc] initWithCode:_bridge inPage:NO mainFrameOnly:NO],
        [[BRScript alloc] initWithCode:scripts::page(_page, t, s, *_filters->_engine) inPage:NO mainFrameOnly:NO],
        [[BRScript alloc] initWithCode:scripts::siteRules(_rules) inPage:NO mainFrameOnly:NO],
        [[BRScript alloc] initWithCode:replaceAll(_topJs, "__TOKEN__", t) inPage:NO mainFrameOnly:YES],
    ];
}
- (NSString *)zapprScriptWithToken:(NSString *)token { return ns(scripts::zappr(_zappr, ss(token))); }
- (NSString *)readerScript { return ns(_reader); }
+ (NSString *)message:(NSString *)text token:(NSString *)token body:(NSString **)body {
    PageMessage m;
    if (!PageMessage::parse(ss(text), ss(token), m)) return nil;
    *body = ns(m.body.dump());
    return ns(m.kind);
}
static NSString *addCss(const std::string &css) { return css.empty() ? @"" : ns("window.__brwsr&&__brwsr.addCss(" + Json::quote(css) + ")"); }
- (NSString *)siteCss:(NSString *)host { return [self adblockOn:host] ? addCss(scripts::siteCss(*_filters->_engine, ss(host))) : @""; }
- (NSString *)surveyCss:(NSString *)host keys:(NSString *)json {
    if (![self adblockOn:host]) return @"";
    std::vector<std::string> keys;
    const Json all = Json::parse(ss(json));
    for (const auto &k : all.items()) if (k.isString() && keys.size() < 8000) keys.push_back(k.asString());
    return addCss(scripts::surveyCss(*_filters->_engine, ss(host), keys));
}
+ (NSString *)quote:(NSString *)t { return ns(Json::quote(ss(t))); }
- (NSString *)cookieRuleList { return ns(webKitCookieRules(_rules.cookieHosts())); }

- (NSDictionary<NSString *, id> *)ruleFor:(NSString *)host {
    NSData *d = [ns(_rules.of(ss(host)).toJson().dump()) dataUsingEncoding:NSUTF8StringEncoding];
    return [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] ?: @{};
}
- (void)change:(NSString *)host with:(void (^)(SiteRule &))f {
    _rules.update(ss(host), [&](SiteRule &r) { f(r); });
    _rulesDirty = YES;
}
- (void)setRule:(NSString *)name to:(id)value for:(NSString *)host {
    Json v;
    if ([value isKindOfClass:NSString.class]) v = Json(ss(value));
    else if ([value isKindOfClass:NSNumber.class]) v = CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID() ? Json((bool)[value boolValue]) : Json([value doubleValue]);
    [self change:host with:^(SiteRule &r) { r.set(ss(name), v); }];
}
- (void)resetRuleFor:(NSString *)host { [self change:host with:^(SiteRule &r) { r = SiteRule(); }]; }
- (void)zap:(NSString *)selector on:(NSString *)host {
    const std::string s = trim(ss(selector));
    if (s.empty()) return;
    [self change:host with:^(SiteRule &r) { if (std::find(r.zaps.begin(), r.zaps.end(), s) == r.zaps.end()) r.zaps.push_back(s); }];
}
- (void)zapText:(NSString *)text up:(NSInteger)up on:(NSString *)host {
    const std::string s = trim(ss(text));
    if (s.size() < 2) return;
    [self change:host with:^(SiteRule &r) { r.textZaps.emplace_back(s, (int)up); }];
}
- (void)unzap:(NSInteger)i text:(BOOL)text on:(NSString *)host {
    [self change:host with:^(SiteRule &r) {
        if (i < 0) return;
        if (text && i < (NSInteger)r.textZaps.size()) r.textZaps.erase(r.textZaps.begin() + i);
        if (!text && i < (NSInteger)r.zaps.size()) r.zaps.erase(r.zaps.begin() + i);
    }];
}
- (BOOL)adblockOn:(NSString *)host { return _adblock && !_rules.forPage(ss(host)).adblockOff; }
- (BOOL)cookiesAllowed:(NSString *)host { return !_refuseCookies || _rules.cookiesAllowed(ss(host)); }
- (void)setCookies:(BOOL)allow for:(NSString *)host {
    if (allow) [self change:host with:^(SiteRule &r) { r.cookies = true; }];
    else { _rules.refuseCookies(ss(host)); _rulesDirty = YES; }
}

- (void)visited:(NSString *)url title:(NSString *)title {
    _history.record(ss(url), ss(title), now());
    _top.recordVisit(ss(url), ss(title), now());
    _historyDirty = _topDirty = YES;
}
- (void)titled:(NSString *)url title:(NSString *)title { _history.updateTitle(ss(url), ss(title)); _historyDirty = YES; }
- (NSString *)titleOf:(NSString *)url { return ns(_history.titleOf(ss(url))); }
- (NSArray<BRItem *> *)topSites {
    NSMutableArray *out = [NSMutableArray new];
    for (const auto &s : _top.ranked(now())) [out addObject:[[BRItem alloc] initWithUrl:ns(s.url) title:ns(s.title) host:ns(s.host) open:NO pinned:s.pinned]];
    return out;
}
- (BOOL)isPinned:(NSString *)h { return _top.isPinned(ss(h)); }
- (void)pin:(NSString *)url title:(NSString *)title on:(BOOL)on {
    if (on) _top.pin(ss(url), ss(title), now()); else _top.unpin(hosts::of(ss(url)));
    _topDirty = YES;
}
- (void)hideSite:(NSString *)h { _top.hide(ss(h)); _topDirty = YES; }
- (void)forgetHistory { _history.clear(); _top.reset(now()); _historyDirty = _topDirty = YES; }

@end
