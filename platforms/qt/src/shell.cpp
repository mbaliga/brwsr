#include "shell.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <algorithm>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkCookie>
#include <QNetworkReply>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <QWebEngineCookieStore>
#if QT_VERSION_MAJOR >= 6
#include <QtWebEngineCore/qtwebenginecoreglobal.h>
#include <QtWebEngineQuick/QQuickWebEngineProfile>
#else
#include <QtWebEngine/QQuickWebEngineProfile>
#endif

#include "address.h"
#include "feel.h"
#include "guard.h"
#include "json.h"
#include "lists.h"

using namespace brwsr;

namespace {
QString qs(const std::string& s) { return QString::fromStdString(s); }
std::string ss(const QString& s) { return s.toStdString(); }
qint64 now() { return QDateTime::currentMSecsSinceEpoch(); }

QByteArray readAll(const QString& path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

Json toJson(const QVariant& v) {
    if (v.userType() == QMetaType::Bool) return Json(v.toBool());
    if (v.userType() == QMetaType::QString) return Json(ss(v.toString()));
    if (v.canConvert<double>()) return Json(v.toDouble());
    return {};
}
QVariant toVariant(const Json& j) { return QJsonDocument::fromJson(QByteArray::fromStdString("[" + j.dump() + "]")).toVariant().toList().value(0); }

Pull pullBy(const QString& s) {
    for (Pull p : {Pull::Left, Pull::Right, Pull::Down}) if (s == QLatin1String(orb::name(p))) return p;
    return Pull::Up;
}
}  // namespace

Shell::Shell(const QString& dataDir, QObject* parent) : QObject(parent), dir_(dataDir) {
    QDir().mkpath(dir_ + QStringLiteral("/pictures"));
    lists_ = new Lists(dir_ + QStringLiteral("/filters"), this);
    guard_ = new Guard(this);

    page_ = scriptFile("page.js");
    zappr_ = scriptFile("zappr.js");
    reader_ = scriptFile("reader.js");
    bridge_ = scriptFile("bridge.js");
    top_js_ = scriptFile("top.js");
    world_ = scriptFile("world.js");

    const Json s = Json::parse(readAll(dir_ + QStringLiteral("/settings.json")).toStdString());
    corner_ = qs(Corner::byName(s["corner"].asString("BottomRight")).name());
    inset_ = qBound(orb::kInsetMin, s["inset"].asNumber(orb::kInset), orb::kInsetMax);
    cols_ = qBound(wall::kMin, s["cols"].asInt(wall::kDefault), wall::kMax);
    search_ = qs(SearchEngine::byId(s["search"].asString()).id);
    suggest_ = s["suggest"].asBool(true);
    adblock_ = s["adblock"].asBool(true);
    refuse_ = s["refuseCookies"].asBool(true);
    rules_.load(readAll(dir_ + QStringLiteral("/sites.json")).toStdString());
    history_.load(readAll(dir_ + QStringLiteral("/history.json")).toStdString());
    top_.load(readAll(dir_ + QStringLiteral("/topsites.json")).toStdString(), now());

    saveTimer_.setSingleShot(true);
    saveTimer_.setInterval(800);
    connect(&saveTimer_, &QTimer::timeout, this, &Shell::flush);
    askTimer_.setSingleShot(true);
    askTimer_.setInterval(180);
    connect(&askTimer_, &QTimer::timeout, this, [this] {
        QNetworkRequest q{QUrl::fromEncoded(QByteArray::fromStdString(web_suggest::requestUrl(ss(asking_), SearchEngine::byId(ss(search_)))))};
        // A plain, common value: ours would single brwsr out.
        q.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"));
        q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        q.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
        q.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
#if QT_VERSION >= QT_VERSION_CHECK(5, 15, 0)
        q.setTransferTimeout(3000);
#endif
        QNetworkReply* r = net_.get(q);
        askReply_ = r;
        connect(r, &QNetworkReply::finished, this, [this, r, typed = asking_] {
            r->deleteLater();
            if (typed != asking_ || r->error() != QNetworkReply::NoError || r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200) return;
            QStringList v;
            for (const auto& w : web_suggest::parse(r->read(64 * 1024).toStdString(), ss(typed))) v << qs(w);
            emit suggested(typed, v);
        });
    });
    connect(lists_, &Lists::changed, this, [this] { refresh(true); emit listsChanged(); });
    connect(guard_, &Guard::blocked, this, &Shell::blockedOn);
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { emit quitting(); flush(); });
    refresh(false);
}

Shell::~Shell() { flush(); }

void Shell::start(bool mayFetch) { lists_->start(mayFetch); }

std::string Shell::scriptFile(const char* name) const { return readAll(QStringLiteral(":/js/") + QLatin1String(name)).toStdString(); }

bool Shell::hub() const {
#ifdef BRWSR_CLICK
    return true;
#else
    return false;
#endif
}
QString Shell::version() const { return QCoreApplication::applicationVersion(); }
QString Shell::engineVersion() const {
#if QT_VERSION_MAJOR >= 6
    return QStringLiteral("Chromium ") + QLatin1String(qWebEngineChromiumVersion()) + QStringLiteral(", security fixes to ") + QLatin1String(qWebEngineChromiumSecurityPatchVersion());
#else
    return QStringLiteral("Qt WebEngine ") + QLatin1String(qVersion());
#endif
}
QString Shell::downloadDir() const {
    if (hub()) return dir_ + QStringLiteral("/downloads");
    const QString d = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    return d.isEmpty() ? QDir::homePath() : d;
}

// ---- settings

void Shell::saveSettings() { later(QStringLiteral("settings.json")); emit settingsChanged(); }
void Shell::setCorner(const QString& c) { if (c != corner_) { corner_ = qs(Corner::byName(ss(c)).name()); saveSettings(); } }
void Shell::setInset(double v) { inset_ = qBound(orb::kInsetMin, v, orb::kInsetMax); saveSettings(); }
void Shell::setCols(int n) { n = qBound(wall::kMin, n, wall::kMax); if (n != cols_) { cols_ = n; saveSettings(); } }
void Shell::setSearchEngine(const QString& id) { search_ = qs(SearchEngine::byId(ss(id)).id); saveSettings(); }
void Shell::setSuggestions(bool on) { suggest_ = on; saveSettings(); }
void Shell::setAdblock(bool on) { adblock_ = on; refresh(true); saveSettings(); }
void Shell::setRefuseCookies(bool on) {
    refuse_ = on;
    refresh(true);
    // Turning refusal back on also throws away what sites stored meanwhile.
    if (on && jar_) jar_->deleteAllCookies();
    saveSettings();
}
QStringList Shell::searchEngines() const {
    QStringList v;
    for (const auto& e : SearchEngine::all()) v << qs(e.id);
    return v;
}
int Shell::ruleCount() const { return static_cast<int>(lists_->engine()->networkRuleCount()); }
bool Shell::updating() const { return lists_->updating(); }
QString Shell::listsNote() const {
    if (lists_->updating()) return tr("Updating");
    if (!lists_->error().isEmpty()) return lists_->error();
    const QDateTime t = lists_->updated();
    return t.isNull() ? tr("Built-in list only") : tr("Updated %1").arg(QLocale().toString(t.date(), QLocale::ShortFormat));
}
void Shell::updateLists() { lists_->update(); }

/** Hands the engine's threads a fresh copy of what they decide by. */
void Shell::refresh(bool scripts) {
    auto s = std::make_shared<GuardState>();
    s->engine = lists_->engine();
    s->rules = rules_;
    s->plainHttpOk = plainOk_;
    s->adblock = adblock_;
    s->refuseCookies = refuse_;
    s->gpc = gpc_;
    guard_->setState(s);
    if (scripts) { generation_++; emit scriptsChanged(); }
}

// ---- addresses

QString Shell::resolve(const QString& t) const { return qs(url_input::resolve(ss(t), SearchEngine::byId(ss(search_)))); }
QString Shell::fromOutside(const QString& t) const { return qs(url_input::fromOutside(ss(t), SearchEngine::byId(ss(search_)))); }
QString Shell::searchUrl(const QString& w) const { return qs(url_input::search(ss(w), SearchEngine::byId(ss(search_)))); }
QString Shell::hostOf(const QString& u) const { return qs(hosts::of(ss(u))); }
QString Shell::pretty(const QString& u) const { return qs(url_input::pretty(ss(u))); }
QString Shell::displayName(const QString& h) const { return qs(hosts::displayName(ss(h))); }
QString Shell::key(const QString& u) const { return qs(omni::key(ss(u))); }
bool Shell::isWeb(const QString& u) const { return nav::isWeb(ss(u)); }
bool Shell::isPlain(const QString& u) const { return nav::schemeOf(ss(u)) == "http"; }
QString Shell::classify(const QString& u, bool tapped) const {
    switch (nav::classify(ss(u), tapped)) {
        case LinkKind::Web: return QStringLiteral("web");
        case LinkKind::External: return QStringLiteral("external");
        default: return QStringLiteral("blocked");
    }
}
bool Shell::isAdJump(const QString& u, const QString& from) const {
    return adblock_ && !rules_.forPage(ss(from)).adblockOff && lists_->engine()->isBlockedDomain(hosts::of(ss(u)));
}
bool Shell::openOutside(const QString& u) const { return nav::classify(ss(u), true) == LinkKind::External && QDesktopServices::openUrl(QUrl(u)); }
void Shell::allowPlainHttp(const QString& u) { plainOk_.insert(hostOf(u)); refresh(false); }
QString Shell::upgradedFrom(const QString& u) const { return guard_->upgradedFrom(u); }
void Shell::copy(const QString& t) const { QGuiApplication::clipboard()->setText(t); }

// ---- the address bar

QVariantList Shell::find(const QString& query, const QVariantList& open) const {
    std::vector<OmniEntry> o;
    for (const auto& v : open) {
        const auto m = v.toMap();
        o.push_back({ss(m.value(QStringLiteral("url")).toString()), ss(m.value(QStringLiteral("title")).toString()), true});
    }
    QVariantList out;
    for (const auto& e : omni::search(ss(query), o, history_.entries(), now()))
        out << QVariantMap{{QStringLiteral("url"), qs(e.url)}, {QStringLiteral("title"), qs(e.title)}, {QStringLiteral("open"), e.open}};
    return out;
}

void Shell::ask(const QString& typed) {
    asking_ = typed;
    if (askReply_) askReply_->abort();
    if (suggest_ && web_suggest::shouldAsk(ss(typed))) askTimer_.start(); else askTimer_.stop();
}

// ---- the orb and the wall

QString Shell::pullOf(double dx, double dy) const { return QLatin1String(orb::name(orb::direction(dx, dy))); }
double Shell::pullOffset(double d, bool on) const { return orb::offset(d, on); }
double Shell::armAt(const QString& p) const { return orb::armDistance(pullBy(p), Corner::byName(ss(corner_)), inset_, orb::kSize); }
QString Shell::actionOf(const QString& p, bool back) const { return QLatin1String(orb::name(orb::action(pullBy(p), back))); }
bool Shell::pullEnabled(const QString& p, bool onPage, bool fwd) const { return orb::enabled(pullBy(p), onPage, fwd); }
QString Shell::nearestCorner(double x, double y, double w, double h) const { return qs(Corner::nearest(x, y, w, h).name()); }
int Shell::colsFor(int start, double zoom) const { return wall::colsFor(start, zoom); }
void Shell::wheelCols(double angle) {
    wall::WheelSteps w{wheel_};
    const int step = w.add(angle);
    wheel_ = w.sum;
    if (step) setCols(cols_ + step);
}
int Shell::refreshMillis() const { return wall::refreshMillis(cols_); }
double Shell::tileAspect(double w, double h) const { return wall::tileAspect(w, h); }

// ---- pages

QVariantList Shell::pageScripts(const QString& token) const {
    const auto e = lists_->engine();
    PageSwitches s;
    s.cosmetic = adblock_;
    s.gpc = gpc_;
    const std::string t = ss(token);
    const auto one = [](const char* name, const std::string& code, const char* world, bool frames) {
        return QVariantMap{{QStringLiteral("name"), QLatin1String(name)}, {QStringLiteral("code"), qs(code)}, {QStringLiteral("world"), QLatin1String(world)}, {QStringLiteral("frames"), frames}};
    };
    const auto fill = [](std::string js, const std::string& mark, const std::string& with) {
        for (size_t i = js.find(mark); i != std::string::npos; i = js.find(mark, i + with.size())) js.replace(i, mark.size(), with);
        return js;
    };
    return {
        one("world", fill(world_, "__GPC__", gpc_ ? "true" : "false"), "page", true),
        one("bridge", bridge_, "ours", true),
        one("page", scripts::page(page_, t, s, *e), "ours", true),
        one("sites", scripts::siteRules(rules_), "ours", true),
        one("top", fill(top_js_, "__TOKEN__", t), "ours", false),
    };
}
QString Shell::zapprScript(const QString& t) const { return qs(scripts::zappr(zappr_, ss(t))); }
QString Shell::readerScript() const { return qs(reader_); }
QString Shell::newToken() const { return QUuid::createUuid().toString(QUuid::Id128); }

QVariantMap Shell::message(const QString& text, const QString& token) const {
    PageMessage m;
    if (!text.startsWith(QLatin1String("brwsr:")) || !PageMessage::parse(ss(text), ss(token), m)) return {};
    return {{QStringLiteral("kind"), qs(m.kind)}, {QStringLiteral("body"), toVariant(m.body)}};
}

static QString addCss(const std::string& css) { return css.empty() ? QString() : qs("window.__brwsr&&__brwsr.addCss(" + Json::quote(css) + ")"); }
QString Shell::siteCss(const QString& host) const {
    if (!adblock_ || rules_.forPage(ss(host)).adblockOff) return {};
    return addCss(scripts::siteCss(*lists_->engine(), ss(host)));
}
QString Shell::surveyCss(const QString& host, const QVariant& keys) const {
    if (!adblock_ || rules_.forPage(ss(host)).adblockOff) return {};
    std::vector<std::string> v;
    for (const QString& k : keys.toStringList()) {
        if (v.size() >= 8000) break;
        v.push_back(ss(k));
    }
    return addCss(scripts::surveyCss(*lists_->engine(), ss(host), v));
}
QString Shell::quote(const QString& t) const { return qs(Json::quote(ss(t))); }

bool Shell::guard(QObject* profile) {
    auto* p = qobject_cast<QQuickWebEngineProfile*>(profile);
    if (!p) { qCritical("brwsr: no engine profile to guard"); return false; }
    p->setUrlRequestInterceptor(guard_);
    jar_ = p->cookieStore();
    Guard* g = guard_;
    jar_->setCookieFilter([g](const QWebEngineCookieStore::FilterRequest& r) { return g->mayRemember(r.firstPartyUrl, r.thirdParty); });
    connect(jar_, &QWebEngineCookieStore::cookieAdded, this, [this](const QNetworkCookie& c) { cookies_.append(c); });
    connect(jar_, &QWebEngineCookieStore::cookieRemoved, this, [this](const QNetworkCookie& c) {
        for (int i = cookies_.size() - 1; i >= 0; i--) if (cookies_[i].hasSameIdentifier(c)) cookies_.removeAt(i);
    });
    jar_->loadAllCookies();
    return true;
}

QString Shell::cleanName(const QString& n) const { return qs(download_name::clean(ss(n))); }
QString Shell::sizeText(double b) const { return qs(download_name::size(static_cast<long long>(b))); }
QString Shell::waitingDir() const {
    const QString d = dir_ + QStringLiteral("/waiting");
    QDir().mkpath(d);
    return d;
}
QString Shell::keepDownload(const QString& waiting, const QString& name) const {
    const QDir d(downloadDir());
    d.mkpath(QStringLiteral("."));
    const QString clean = cleanName(name), from = waitingDir() + QLatin1Char('/') + cleanName(waiting);
    const int dot = clean.lastIndexOf(QLatin1Char('.'));
    const QString stem = dot > 0 ? clean.left(dot) : clean, ext = dot > 0 ? clean.mid(dot) : QString();
    for (int i = 1; i < 1000; i++) {
        const QString to = d.filePath(i == 1 ? clean : QStringLiteral("%1 (%2)%3").arg(stem).arg(i).arg(ext));
        if (QFile::exists(to)) continue;
        // rename() copies when the two are on different disks.
        return QFile::rename(from, to) ? to : QString();
    }
    return {};
}
void Shell::dropDownload(const QString& waiting) const {
    const QString p = waitingDir() + QLatin1Char('/') + cleanName(waiting);
    QFile::remove(p);
    QFile::remove(p + QStringLiteral(".download"));
}
QString Shell::fileUrl(const QString& path) const { return QUrl::fromLocalFile(path).toString(); }
void Shell::showFile(const QString& path) const { QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath())); }

// ---- sites

QVariantMap Shell::rule(const QString& host) const { return toVariant(rules_.of(ss(host)).toJson()).toMap(); }
void Shell::setRule(const QString& host, const QString& name, const QVariant& value) {
    rules_.update(ss(host), [&](SiteRule& r) { r.set(ss(name), toJson(value)); });
    later(QStringLiteral("sites.json"));
    refresh(true);
}
void Shell::resetRule(const QString& host) {
    const bool had = cookiesAllowed(host);
    rules_.update(ss(host), [](SiteRule& r) { r = SiteRule(); });
    if (had && !cookiesAllowed(host)) forgetCookies(host);
    later(QStringLiteral("sites.json"));
    refresh(true);
}
void Shell::zap(const QString& host, const QString& sel) {
    const std::string s = ss(sel.trimmed());
    if (s.empty()) return;
    rules_.update(ss(host), [&](SiteRule& r) { if (std::find(r.zaps.begin(), r.zaps.end(), s) == r.zaps.end()) r.zaps.push_back(s); });
    later(QStringLiteral("sites.json"));
    refresh(true);
}
void Shell::zapText(const QString& host, const QString& text, int up) {
    const std::string s = ss(text.trimmed());
    if (s.size() < 2) return;
    rules_.update(ss(host), [&](SiteRule& r) { r.textZaps.emplace_back(s, up); });
    later(QStringLiteral("sites.json"));
    refresh(true);
}
void Shell::unzap(const QString& host, int i, bool text) {
    rules_.update(ss(host), [&](SiteRule& r) {
        if (i < 0) return;
        if (text && i < static_cast<int>(r.textZaps.size())) r.textZaps.erase(r.textZaps.begin() + i);
        if (!text && i < static_cast<int>(r.zaps.size())) r.zaps.erase(r.zaps.begin() + i);
    });
    later(QStringLiteral("sites.json"));
    refresh(true);
}
bool Shell::cookiesAllowed(const QString& host) const { return !refuse_ || rules_.cookiesAllowed(ss(host)); }
void Shell::setCookies(const QString& host, bool allow) {
    if (allow) rules_.update(ss(host), [](SiteRule& r) { r.cookies = true; });
    else { rules_.refuseCookies(ss(host)); forgetCookies(host); }
    later(QStringLiteral("sites.json"));
    refresh(true);
}
void Shell::forgetCookies(const QString& host) {
    if (!jar_) return;
    const std::string site = hosts::registrable(ss(host));
    const auto all = cookies_;
    for (const auto& c : all) {
        QString d = c.domain();
        while (d.startsWith(QLatin1Char('.'))) d.remove(0, 1);
        if (hosts::registrable(ss(d)) != site) continue;
        QUrl origin;
        origin.setScheme(QStringLiteral("https"));
        origin.setHost(d);
        jar_->deleteCookie(c, origin);
    }
}

// ---- what is remembered

void Shell::visited(const QString& u, const QString& t) {
    history_.record(ss(u), ss(t), now());
    top_.recordVisit(ss(u), ss(t), now());
    later(QStringLiteral("history.json"));
    later(QStringLiteral("topsites.json"));
    emit sitesChanged();
}
void Shell::titled(const QString& u, const QString& t) { history_.updateTitle(ss(u), ss(t)); later(QStringLiteral("history.json")); }
QVariantList Shell::topSites() const {
    QVariantList out;
    for (const auto& s : top_.ranked(now()))
        out << QVariantMap{{QStringLiteral("host"), qs(s.host)}, {QStringLiteral("url"), qs(s.url)}, {QStringLiteral("title"), qs(s.title)}, {QStringLiteral("pinned"), s.pinned}};
    return out;
}
bool Shell::isPinned(const QString& h) const { return top_.isPinned(ss(h)); }
void Shell::pin(const QString& u, const QString& t, bool on) {
    if (on) top_.pin(ss(u), ss(t), now()); else top_.unpin(hosts::of(ss(u)));
    later(QStringLiteral("topsites.json"));
    emit sitesChanged();
}
void Shell::hideSite(const QString& h) { top_.hide(ss(h)); later(QStringLiteral("topsites.json")); emit sitesChanged(); }
QString Shell::titleOf(const QString& u) const { return qs(history_.titleOf(ss(u))); }
QString Shell::picture(const QString& host, const QString& kind, bool mustExist) const {
    if (host.isEmpty()) return {};
    // A host can hold characters a file name can't ([::1]).
    QString safe;
    for (const QChar c : host) safe += c.isLetterOrNumber() || c == QLatin1Char('.') || c == QLatin1Char('-') ? c : QLatin1Char('_');
    const QString p = dir_ + QStringLiteral("/pictures/") + safe + QLatin1Char('.') + kind + QStringLiteral(".png");
    return mustExist && !QFile::exists(p) ? QString() : p;
}
void Shell::saveOpen(const QStringList& urls) {
    Json a = Json::array();
    for (const QString& u : urls) if (isWeb(u)) a.push(ss(u));
    write(QStringLiteral("open.json"), a.dump());
}
QStringList Shell::restoreOpen() const {
    QStringList v;
    for (const auto& u : Json::parse(readAll(dir_ + QStringLiteral("/open.json")).toStdString()).items()) if (nav::isWeb(u.asString())) v << qs(u.asString());
    return v;
}

void Shell::clearData() {
    history_.clear();
    top_.reset(now());
    if (jar_) jar_->deleteAllCookies();
    QDir pictures(dir_ + QStringLiteral("/pictures"));
    const auto files = pictures.entryList(QDir::Files);
    for (const QString& f : files) pictures.remove(f);
    later(QStringLiteral("history.json"));
    later(QStringLiteral("topsites.json"));
    // The engine has no call to empty the storage of sites that were allowed to keep some, and it
    // is in use now. main() removes it at the next start, before the engine opens it.
    write(QStringLiteral("wipe"), "1");
    emit sitesChanged();
}

void Shell::later(const QString& file) { dirty_.insert(file); if (!saveTimer_.isActive()) saveTimer_.start(); }

void Shell::flush() {
    const auto todo = dirty_;
    dirty_.clear();
    for (const QString& f : todo) {
        if (f == QLatin1String("settings.json"))
            write(f, Json::object().set("corner", ss(corner_)).set("inset", inset_).set("cols", cols_).set("search", ss(search_)).set("suggest", suggest_).set("adblock", adblock_).set("refuseCookies", refuse_).dump());
        else if (f == QLatin1String("sites.json")) write(f, rules_.dump());
        else if (f == QLatin1String("history.json")) write(f, history_.dump());
        else if (f == QLatin1String("topsites.json")) write(f, top_.dump());
    }
}

void Shell::write(const QString& file, const std::string& text) const {
    QSaveFile f(dir_ + QLatin1Char('/') + file);
    if (!f.open(QIODevice::WriteOnly)) return;
    // Where you have been is nobody else's business on a shared computer.
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(text.data(), static_cast<qint64>(text.size()));
    f.commit();
}
