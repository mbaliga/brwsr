#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One line of the address bar's list, or one site of the first wall.
@interface BRItem : NSObject
@property(nonatomic, readonly, copy) NSString *url;
@property(nonatomic, readonly, copy) NSString *title;
@property(nonatomic, readonly, copy) NSString *host;
@property(nonatomic, readonly) BOOL open;
@property(nonatomic, readonly) BOOL pinned;
@end

/// One of a site's own scripts: where and when it runs is up to the caller.
@interface BRScript : NSObject
@property(nonatomic, readonly, copy) NSString *code;
/// YES for the page's own world, NO for ours.
@property(nonatomic, readonly) BOOL inPage;
@property(nonatomic, readonly) BOOL mainFrameOnly;
@end

/// A compiled blocker and the same rules for WebKit. Made on any thread, then handed to BRCore.
@interface BRFilters : NSObject
+ (instancetype)filtersFromFiles:(NSArray<NSString *> *)paths;
@property(nonatomic, readonly) NSInteger ruleCount;
@property(nonatomic, readonly, copy) NSArray<NSString *> *ruleLists;
@end

/// brwsr's logic (platforms/core), for Swift. Main thread only, except where it says otherwise.
@interface BRCore : NSObject

- (instancetype)initWithDirectory:(NSString *)directory scripts:(NSString *)scripts;
/// Writes what changed.
- (void)save;

@property(nonatomic, copy) NSString *searchEngine;
@property(class, nonatomic, readonly) NSArray<NSString *> *searchEngines;
@property(nonatomic) BOOL adblock;
@property(nonatomic) BOOL refuseCookies;
@property(nonatomic, strong) BRFilters *filters;

// Addresses
- (NSString *)resolve:(NSString *)typed;
- (NSString *)fromOutside:(NSString *)text;
- (NSString *)searchAddress:(NSString *)words;
+ (NSString *)hostOf:(NSString *)url NS_SWIFT_NAME(host(of:));
+ (NSString *)pretty:(NSString *)url;
+ (NSString *)displayName:(NSString *)host;
+ (NSString *)keyOf:(NSString *)url NS_SWIFT_NAME(key(of:));
+ (BOOL)isWeb:(NSString *)url;
/// 0 web, 1 another app, 2 never.
+ (NSInteger)classify:(NSString *)url tapped:(BOOL)tapped;
/// The https form of a public http address; "" when it should be left as it is.
+ (NSString *)upgrade:(NSString *)url;
- (BOOL)isAdJump:(NSString *)url from:(NSString *)host;
+ (NSString *)cleanName:(NSString *)name;
+ (NSString *)sizeText:(long long)bytes;

// The address bar
- (NSArray<BRItem *> *)find:(NSString *)query urls:(NSArray<NSString *> *)urls titles:(NSArray<NSString *> *)titles;
/// "" when these words may not leave the phone.
- (NSString *)suggestAddress:(NSString *)typed;
+ (NSArray<NSString *> *)readSuggestions:(NSString *)body typed:(NSString *)typed;

// The orb and the wall
+ (NSString *)pullWithDx:(double)dx dy:(double)dy NS_SWIFT_NAME(pull(dx:dy:));
+ (double)offsetFor:(double)distance enabled:(BOOL)enabled NS_SWIFT_NAME(offset(for:enabled:));
+ (double)armAt:(NSString *)pull corner:(NSString *)corner inset:(double)inset;
+ (NSString *)actionOf:(NSString *)pull canGoBack:(BOOL)back NS_SWIFT_NAME(action(of:canGoBack:));
+ (BOOL)pull:(NSString *)pull enabledOnPage:(BOOL)onPage canGoForward:(BOOL)forward;
+ (NSString *)cornerNearX:(double)x y:(double)y width:(double)w height:(double)h NS_SWIFT_NAME(corner(nearX:y:width:height:));
+ (NSInteger)colsFrom:(NSInteger)start zoom:(double)zoom NS_SWIFT_NAME(cols(from:zoom:));
+ (double)tileAspectFor:(double)w height:(double)h NS_SWIFT_NAME(tileAspect(width:height:));

// Pages
- (NSArray<BRScript *> *)pageScriptsWithToken:(NSString *)token NS_SWIFT_NAME(pageScripts(token:));
- (NSString *)zapprScriptWithToken:(NSString *)token NS_SWIFT_NAME(zapprScript(token:));
@property(nonatomic, readonly) NSString *readerScript;
/// The kind of message our own script sent, with its JSON in [body]; nil when it isn't ours.
+ (nullable NSString *)message:(NSString *)text token:(NSString *)token body:(NSString *_Nullable *_Nonnull)body;
- (NSString *)siteCss:(NSString *)host;
- (NSString *)surveyCss:(NSString *)host keys:(NSString *)json;
+ (NSString *)quote:(NSString *)text;
@property(nonatomic, readonly) NSString *cookieRuleList;

// Sites
- (NSDictionary<NSString *, id> *)ruleFor:(NSString *)host NS_SWIFT_NAME(rule(for:));
- (void)setRule:(NSString *)name to:(id)value for:(NSString *)host;
- (void)resetRuleFor:(NSString *)host NS_SWIFT_NAME(resetRule(for:));
- (void)zap:(NSString *)selector on:(NSString *)host;
- (void)zapText:(NSString *)text up:(NSInteger)up on:(NSString *)host;
- (void)unzap:(NSInteger)index text:(BOOL)text on:(NSString *)host;
- (BOOL)adblockOn:(NSString *)host NS_SWIFT_NAME(adblock(on:));
- (BOOL)cookiesAllowed:(NSString *)host;
- (void)setCookies:(BOOL)allow for:(NSString *)host;

// What is remembered
- (void)visited:(NSString *)url title:(NSString *)title;
- (void)titled:(NSString *)url title:(NSString *)title;
- (NSString *)titleOf:(NSString *)url NS_SWIFT_NAME(title(of:));
@property(nonatomic, readonly) NSArray<BRItem *> *topSites;
- (BOOL)isPinned:(NSString *)host;
- (void)pin:(NSString *)url title:(NSString *)title on:(BOOL)on;
- (void)hideSite:(NSString *)host;
- (void)forgetHistory;

@end

NS_ASSUME_NONNULL_END
