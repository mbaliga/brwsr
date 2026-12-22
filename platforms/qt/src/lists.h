#pragma once
#include <QDateTime>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <memory>

#include "filters.h"

/**
 * Owns the live blocker. Starts with the built-in list so the very first page is covered, then
 * compiles the copies on disk, then fetches what is older than four days and swaps the new one in.
 */
class Lists : public QObject {
    Q_OBJECT
public:
    explicit Lists(const QString& dir, QObject* parent = nullptr);
    ~Lists() override;

    std::shared_ptr<const brwsr::FilterEngine> engine() const { return engine_; }
    bool updating() const { return updating_; }
    QString error() const { return error_; }
    QDateTime updated() const;
    void start(bool mayFetch);
    void update();

signals:
    void changed();

private:
    void compile();
    void fetchNext();
    QString path(const std::string& id) const;

    QString dir_, error_;
    std::shared_ptr<const brwsr::FilterEngine> engine_;
    QNetworkAccessManager net_;
    QStringList failed_;
    size_t next_ = 0;
    int building_ = 0;
    bool updating_ = false, again_ = false;
};
