#include "lists.h"

#include <QDir>
#include <QFile>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QThread>

using brwsr::FilterEngine;
using brwsr::FilterListSpec;

namespace {
constexpr qint64 kMaxAgeSecs = 4 * 24 * 60 * 60;
constexpr qint64 kMaxBytes = 32 * 1024 * 1024;

QByteArray read(const QString& path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

brwsr::RegexTest qtRegex(const std::string& pattern) {
    const QRegularExpression re(QString::fromStdString(pattern), QRegularExpression::CaseInsensitiveOption);
    if (!re.isValid()) return {};
    return [re](std::string_view u) { return re.match(QString::fromUtf8(u.data(), static_cast<int>(u.size()))).hasMatch(); };
}

std::shared_ptr<const FilterEngine> build(const QStringList& paths) {
    FilterEngine::Builder b(qtRegex);
    for (const QString& p : paths) {
        const QByteArray t = read(p);
        b.addList(std::string_view(t.constData(), static_cast<size_t>(t.size())));
    }
    return b.build();
}
}  // namespace

Lists::Lists(const QString& dir, QObject* parent) : QObject(parent), dir_(dir), engine_(build({QStringLiteral(":/filters/builtin.txt")})) {
    QDir().mkpath(dir_);
}

Lists::~Lists() = default;

QString Lists::path(const std::string& id) const { return dir_ + QLatin1Char('/') + QString::fromStdString(id) + QStringLiteral(".txt"); }

QDateTime Lists::updated() const {
    QDateTime oldest;
    for (const auto& s : FilterListSpec::all()) {
        const QFileInfo f(path(s.id));
        if (!f.exists()) continue;
        if (oldest.isNull() || f.lastModified() < oldest) oldest = f.lastModified();
    }
    return oldest;
}

void Lists::start(bool mayFetch) {
    compile();
    if (!mayFetch) return;
    bool stale = false;
    for (const auto& s : FilterListSpec::all()) {
        const QFileInfo f(path(s.id));
        stale = stale || !f.exists() || f.lastModified().secsTo(QDateTime::currentDateTime()) > kMaxAgeSecs;
    }
    if (stale) update();
}

void Lists::compile() {
    if (building_) { again_ = true; return; }
    building_ = 1;
    QStringList paths{QStringLiteral(":/filters/builtin.txt")};
    for (const auto& s : FilterListSpec::all()) if (QFile::exists(path(s.id))) paths << path(s.id);
    auto* t = QThread::create([this, paths] {
        auto made = build(paths);
        QMetaObject::invokeMethod(this, [this, made] {
            engine_ = made;
            building_ = 0;
            emit changed();
            if (again_) { again_ = false; compile(); }
        }, Qt::QueuedConnection);
    });
    // The app outlives a build, or waits for it: the thread belongs to this object.
    t->setParent(this);
    connect(t, &QThread::finished, t, &QObject::deleteLater);
    connect(this, &QObject::destroyed, t, [t] { t->wait(); });
    t->start(QThread::LowPriority);
}

void Lists::update() {
    if (updating_) return;
    updating_ = true;
    failed_.clear();
    next_ = 0;
    emit changed();
    fetchNext();
}

/** One list at a time: this runs behind the pages, not in front of them. */
void Lists::fetchNext() {
    const auto& all = FilterListSpec::all();
    if (next_ >= all.size()) {
        updating_ = false;
        error_ = failed_.isEmpty() ? QString() : tr("Couldn't fetch %1").arg(failed_.join(QStringLiteral(", ")));
        emit changed();
        compile();
        return;
    }
    const auto& spec = all[next_++];
    const QString target = path(spec.id), title = QString::fromStdString(spec.title);
    QNetworkRequest q{QUrl(QString::fromStdString(spec.url))};
    q.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("brwsr"));
    q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    q.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    q.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
#if QT_VERSION >= QT_VERSION_CHECK(5, 15, 0)
    q.setTransferTimeout(30000);
#endif
    const QFileInfo have(target);
    if (have.exists()) q.setHeader(QNetworkRequest::IfModifiedSinceHeader, have.lastModified());
    QNetworkReply* r = net_.get(q);
    connect(r, &QNetworkReply::downloadProgress, r, [r](qint64 got, qint64) { if (got > kMaxBytes) r->abort(); });
    connect(r, &QNetworkReply::finished, this, [this, r, target, title] {
        r->deleteLater();
        const int code = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (code == 304) {
            QFile f(target);
            if (f.open(QIODevice::ReadWrite)) f.setFileTime(QDateTime::currentDateTime(), QFileDevice::FileModificationTime);
        } else {
            const QByteArray body = r->readAll();
            QSaveFile f(target);
            // An error page in a list's place would block nothing and look up to date.
            const bool list = r->error() == QNetworkReply::NoError && code == 200 && body.size() > 64 && !body.left(256).toLower().contains("<html");
            if (!list || !f.open(QIODevice::WriteOnly) || f.write(body) != body.size() || !f.commit()) failed_ << title;
        }
        fetchNext();
    });
}
