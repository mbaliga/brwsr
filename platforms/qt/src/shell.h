#pragma once
#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

#include "library.h"
#include "rules.h"

class Guard;
class Lists;
class QNetworkReply;
class QWebEngineCookieStore;
class QNetworkCookie;

/**
 * Everything the interface needs that isn't a picture: the settings, what is remembered, the
 * blocker, and the logic in platforms/core. One of these per run, seen in QML as `shell`.
 */
class Shell : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool qt6 READ qt6 CONSTANT)
    /** Ubuntu Touch, where sharing and files go through the system's own hub. */
    Q_PROPERTY(bool hub READ hub CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString engineVersion READ engineVersion CONSTANT)
    Q_PROPERTY(QString dataDir READ dataDir CONSTANT)
    Q_PROPERTY(QString downloadDir READ downloadDir CONSTANT)

    Q_PROPERTY(QString corner READ corner WRITE setCorner NOTIFY settingsChanged)
    Q_PROPERTY(double inset READ inset WRITE setInset NOTIFY settingsChanged)
    Q_PROPERTY(int cols READ cols WRITE setCols NOTIFY settingsChanged)
    Q_PROPERTY(QString searchEngine READ searchEngine WRITE setSearchEngine NOTIFY settingsChanged)
    Q_PROPERTY(QStringList searchEngines READ searchEngines CONSTANT)
    Q_PROPERTY(bool suggestions READ suggestions WRITE setSuggestions NOTIFY settingsChanged)
    Q_PROPERTY(bool adblock READ adblock WRITE setAdblock NOTIFY settingsChanged)
    Q_PROPERTY(bool refuseCookies READ refuseCookies WRITE setRefuseCookies NOTIFY settingsChanged)

    Q_PROPERTY(int ruleCount READ ruleCount NOTIFY listsChanged)
    Q_PROPERTY(bool updating READ updating NOTIFY listsChanged)
    Q_PROPERTY(QString listsNote READ listsNote NOTIFY listsChanged)

    /** Bumped whenever a site's rule, the look or the blocker changes: scripts must be put in again. */
    Q_PROPERTY(int generation READ generation NOTIFY scriptsChanged)

public:
    explicit Shell(const QString& dataDir, QObject* parent = nullptr);
    ~Shell() override;

    static bool qt6() { return QT_VERSION_MAJOR >= 6; }
    bool hub() const;
    QString version() const;
    QString engineVersion() const;
    QString dataDir() const { return dir_; }
    QString downloadDir() const;
    /** Fetching lists is skipped in tests. */
    void start(bool mayFetch);

    QString corner() const { return corner_; }
    void setCorner(const QString& c);
    double inset() const { return inset_; }
    void setInset(double v);
    int cols() const { return cols_; }
    void setCols(int n);
    QString searchEngine() const { return search_; }
    void setSearchEngine(const QString& id);
    QStringList searchEngines() const;
    bool suggestions() const { return suggest_; }
    void setSuggestions(bool on);
    bool adblock() const { return adblock_; }
    void setAdblock(bool on);
    bool refuseCookies() const { return refuse_; }
    void setRefuseCookies(bool on);
    int ruleCount() const;
    bool updating() const;
    QString listsNote() const;
    int generation() const { return generation_; }

    // ---- addresses
    Q_INVOKABLE QString resolve(const QString& typed) const;
    Q_INVOKABLE QString fromOutside(const QString& text) const;
    Q_INVOKABLE QString hostOf(const QString& url) const;
    Q_INVOKABLE QString pretty(const QString& url) const;
    Q_INVOKABLE QString displayName(const QString& host) const;
    Q_INVOKABLE QString key(const QString& url) const;
    Q_INVOKABLE bool isWeb(const QString& url) const;
    Q_INVOKABLE bool isPlain(const QString& url) const;
    /** "web", "external" or "blocked". */
    Q_INVOKABLE QString classify(const QString& url, bool tapped) const;
    /** A jump nobody asked for, into a domain on the lists. */
    Q_INVOKABLE bool isAdJump(const QString& url, const QString& fromHost) const;
    Q_INVOKABLE bool openOutside(const QString& url) const;
    Q_INVOKABLE void allowPlainHttp(const QString& url);
    Q_INVOKABLE QString upgradedFrom(const QString& url) const;
    Q_INVOKABLE void copy(const QString& text) const;

    // ---- the address bar
    /** [open]: a list of {url, title}. Answers a list of {url, title, open}. */
    Q_INVOKABLE QVariantList find(const QString& query, const QVariantList& open) const;
    Q_INVOKABLE void ask(const QString& typed);
    Q_INVOKABLE QString searchUrl(const QString& words) const;

    // ---- the orb and the wall
    Q_INVOKABLE QString pullOf(double dx, double dy) const;
    Q_INVOKABLE double pullOffset(double distance, bool enabled) const;
    Q_INVOKABLE double armAt(const QString& pull) const;
    Q_INVOKABLE QString actionOf(const QString& pull, bool canGoBack) const;
    Q_INVOKABLE bool pullEnabled(const QString& pull, bool onPage, bool canGoForward) const;
    Q_INVOKABLE QString nearestCorner(double x, double y, double w, double h) const;
    Q_INVOKABLE int colsFor(int start, double zoom) const;
    Q_INVOKABLE void wheelCols(double angle);
    Q_INVOKABLE int refreshMillis() const;
    Q_INVOKABLE double tileAspect(double w, double h) const;

    // ---- pages
    /** Scripts for a page, in order: {name, code, world: "page"|"ours", frames}. */
    Q_INVOKABLE QVariantList pageScripts(const QString& token) const;
    Q_INVOKABLE QString zapprScript(const QString& token) const;
    Q_INVOKABLE QString readerScript() const;
    Q_INVOKABLE QString newToken() const;
    /** A console line from a page: {} unless our own script sent it. */
    Q_INVOKABLE QVariantMap message(const QString& text, const QString& token) const;
    /** JavaScript that adds a page's own hiding rules, or "" for none. */
    Q_INVOKABLE QString siteCss(const QString& host) const;
    Q_INVOKABLE QString surveyCss(const QString& host, const QVariant& keys) const;
    Q_INVOKABLE QString quote(const QString& text) const;
    /** Hands the engine its blocker and its cookie rule. Takes the QML profile. */
    Q_INVOKABLE bool guard(QObject* profile);
    Q_INVOKABLE QString cleanName(const QString& name) const;
    Q_INVOKABLE QString sizeText(double bytes) const;
    /** Where a download waits until the user has said yes. */
    Q_INVOKABLE QString waitingDir() const;
    /** Moves a finished download out of waiting, under a name nothing has yet. Answers its path, or "". */
    Q_INVOKABLE QString keepDownload(const QString& waitingName, const QString& name) const;
    Q_INVOKABLE void dropDownload(const QString& waitingName) const;
    Q_INVOKABLE QString fileUrl(const QString& path) const;
    Q_INVOKABLE void showFile(const QString& path) const;

    // ---- sites
    Q_INVOKABLE QVariantMap rule(const QString& host) const;
    Q_INVOKABLE void setRule(const QString& host, const QString& name, const QVariant& value);
    Q_INVOKABLE void resetRule(const QString& host);
    Q_INVOKABLE void zap(const QString& host, const QString& selector);
    Q_INVOKABLE void zapText(const QString& host, const QString& text, int up);
    Q_INVOKABLE void unzap(const QString& host, int index, bool text);
    Q_INVOKABLE bool cookiesAllowed(const QString& host) const;
    Q_INVOKABLE void setCookies(const QString& host, bool allow);

    // ---- what is remembered
    Q_INVOKABLE void visited(const QString& url, const QString& title);
    Q_INVOKABLE void titled(const QString& url, const QString& title);
    Q_INVOKABLE QVariantList topSites() const;
    Q_INVOKABLE bool isPinned(const QString& host) const;
    Q_INVOKABLE void pin(const QString& url, const QString& title, bool on);
    Q_INVOKABLE void hideSite(const QString& host);
    Q_INVOKABLE QString titleOf(const QString& url) const;
    /** Where a site's picture is kept; "" when [mustExist] and there is none. */
    Q_INVOKABLE QString picture(const QString& host, const QString& kind, bool mustExist) const;
    Q_INVOKABLE void saveOpen(const QStringList& urls);
    Q_INVOKABLE QStringList restoreOpen() const;
    Q_INVOKABLE void updateLists();
    Q_INVOKABLE void clearData();

signals:
    void settingsChanged();
    void listsChanged();
    void scriptsChanged();
    void sitesChanged();
    void suggested(const QString& typed, const QStringList& words);
    void blockedOn(const QString& pageUrl);
    /** Another start of brwsr, or another app, handed something over. */
    void openRequested(const QString& text);
    void quitting();

private:
    void refresh(bool scripts);
    void saveSettings();
    void later(const QString& file);
    void flush();
    void write(const QString& file, const std::string& text) const;
    void forgetCookies(const QString& host);
    std::string scriptFile(const char* name) const;

    QString dir_, corner_ = QStringLiteral("BottomRight"), search_ = QStringLiteral("DuckDuckGo");
    double inset_ = 56, wheel_ = 0;
    int cols_ = 3, generation_ = 0;
    bool suggest_ = true, adblock_ = true, refuse_ = true, gpc_ = true;
    QSet<QString> plainOk_, dirty_;
    QTimer saveTimer_, askTimer_;
    QString asking_;
    QNetworkAccessManager net_;
    QPointer<QNetworkReply> askReply_;
    brwsr::SiteRules rules_;
    brwsr::History history_;
    brwsr::TopSites top_;
    Lists* lists_;
    Guard* guard_;
    QList<QNetworkCookie> cookies_;
    QPointer<QWebEngineCookieStore> jar_;
    std::string page_, zappr_, reader_, bridge_, top_js_, world_;
};
