#include "guard.h"

#include <QMutexLocker>

#include "address.h"

using namespace brwsr;

static std::string str(const QUrl& u) { return u.toEncoded().toStdString(); }

void Guard::setState(std::shared_ptr<const GuardState> s) {
    QMutexLocker l(&lock_);
    state_ = std::move(s);
}

std::shared_ptr<const GuardState> Guard::state() const {
    QMutexLocker l(&lock_);
    return state_;
}

QString Guard::upgradedFrom(const QString& u) const {
    QMutexLocker l(&lock_);
    return upgraded_.value(u);
}

bool Guard::mayRemember(const QUrl& page, bool thirdParty) const {
    const auto s = state();
    if (!s->refuseCookies) return !thirdParty;
    return !thirdParty && s->rules.cookiesAllowed(hosts::of(str(page)));
}

void Guard::interceptRequest(QWebEngineUrlRequestInfo& info) {
    const auto s = state();
    const QUrl url = info.requestUrl();
    const std::string u = str(url);
    if (!nav::isWeb(u)) return;
    const auto type = info.resourceType();
    const bool mainFrame = type == QWebEngineUrlRequestInfo::ResourceTypeMainFrame || type == QWebEngineUrlRequestInfo::ResourceTypeNavigationPreloadMainFrame;

    if (mainFrame) {
        const std::string better = nav::upgrade(u);
        if (!better.empty() && info.requestMethod() == "GET" && !s->plainHttpOk.contains(QString::fromStdString(hosts::of(u)))) {
            const QUrl to = QUrl::fromEncoded(QByteArray::fromStdString(better));
            {
                QMutexLocker l(&lock_);
                if (upgraded_.size() > 500) upgraded_.clear();
                upgraded_.insert(to.toString(), url.toString());
            }
            info.redirect(to);
            return;
        }
    } else if (s->adblock && s->engine) {
        const std::string page = hosts::of(str(info.firstPartyUrl()));
        if (s->engine->shouldBlock(u, page) && !s->rules.forPage(page).adblockOff) {
            info.block(true);
            emit blocked(info.firstPartyUrl().toString());
            return;
        }
    }
    if (s->gpc) {
        info.setHttpHeader("Sec-GPC", "1");
        info.setHttpHeader("DNT", "1");
    }
}
