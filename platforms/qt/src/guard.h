#pragma once
#include <QMutex>
#include <QSet>
#include <QString>
#include <QWebEngineUrlRequestInterceptor>
#include <functional>
#include <memory>

#include "filters.h"
#include "rules.h"

/** What the engine's own threads need to decide on a request or a cookie. Swapped whole, never edited. */
struct GuardState {
    std::shared_ptr<const brwsr::FilterEngine> engine;
    brwsr::SiteRules rules;
    QSet<QString> plainHttpOk;
    bool adblock = true, refuseCookies = true, gpc = true;
};

/**
 * Sits inside the engine, on every request it makes: blocks ads and trackers, turns public http
 * into https, and says Global Privacy Control. Also answers the engine each time a page, a frame or
 * a request wants to read or write a cookie, or anything else that remembers.
 */
class Guard : public QWebEngineUrlRequestInterceptor {
    Q_OBJECT
public:
    explicit Guard(QObject* parent = nullptr) : QWebEngineUrlRequestInterceptor(parent), state_(std::make_shared<GuardState>()) {}

    void setState(std::shared_ptr<const GuardState> s);
    std::shared_ptr<const GuardState> state() const;
    void interceptRequest(QWebEngineUrlRequestInfo& info) override;
    bool mayRemember(const QUrl& page, bool thirdParty) const;
    /** The http address behind an https one we asked for instead; empty when we didn't. */
    QString upgradedFrom(const QString& httpsUrl) const;

signals:
    void blocked(const QString& pageUrl);

private:
    mutable QMutex lock_;
    std::shared_ptr<const GuardState> state_;
    QHash<QString, QString> upgraded_;
};
