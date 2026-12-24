#include <QCommandLineParser>
#include <QCryptographicHash>
#include <QDir>
#include <QFileOpenEvent>
#include <QGuiApplication>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QStandardPaths>
#if QT_VERSION_MAJOR >= 6
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#else
#include <QtWebEngine/qtwebengineglobal.h>
#endif

#include <cstdio>

#include "shell.h"

namespace {

/** macOS hands links over as an event, not as an argument. */
class Links : public QObject {
public:
    explicit Links(Shell* s) : shell_(s) {}
    bool eventFilter(QObject* o, QEvent* e) override {
        if (e->type() != QEvent::FileOpen) return QObject::eventFilter(o, e);
        const QUrl u = static_cast<QFileOpenEvent*>(e)->url();
        if (shell_->isWeb(u.toString())) emit shell_->openRequested(u.toString());
        return true;
    }

private:
    Shell* shell_;
};

void addChromiumFlag(const QByteArray& flag) {
    QByteArray f = qgetenv("QTWEBENGINE_CHROMIUM_FLAGS");
    if (!f.isEmpty()) f += ' ';
    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", f + flag);
}

/** Two of these on one profile would corrupt it, so a second start hands its address to the first. */
bool handedOver(const QString& name, const QString& text) {
    QLocalSocket s;
    s.connectToServer(name);
    if (!s.waitForConnected(300)) return false;
    s.write(text.toUtf8() + '\n');
    s.waitForBytesWritten(1000);
    s.disconnectFromServer();
    return true;
}

}  // namespace

int main(int argc, char** argv) {
    // Answered without a screen to draw on.
    if (argc == 2 && (!qstrcmp(argv[1], "--version") || !qstrcmp(argv[1], "-v"))) { std::printf("brwsr %s\n", BRWSR_VERSION); return 0; }
#ifdef BRWSR_CLICK
    // The phone says how big a finger is; from here on one unit is one dp, for the page as well.
    bool ok = false;
    const double grid = qEnvironmentVariable("GRID_UNIT_PX").toDouble(&ok);
    if (ok && grid > 0 && !qEnvironmentVariableIsSet("QT_SCALE_FACTOR")) qputenv("QT_SCALE_FACTOR", QByteArray::number(grid / 8.0, 'f', 3));
    addChromiumFlag("--touch-events=enabled");
    QCoreApplication::setApplicationName(QStringLiteral(BRWSR_CLICK));
#else
    QCoreApplication::setApplicationName(QStringLiteral("brwsr"));
#endif
    QCoreApplication::setApplicationVersion(QStringLiteral(BRWSR_VERSION));
    // Nothing about you is worth sending ahead of a click.
    addChromiumFlag("--no-pings");
    addChromiumFlag("--disable-background-networking");
#if QT_VERSION_MAJOR >= 6
    QtWebEngineQuick::initialize();
#else
    QCoreApplication::setAttribute(Qt::AA_EnableHighDpiScaling);
    QCoreApplication::setAttribute(Qt::AA_UseHighDpiPixmaps);
    QtWebEngine::initialize();
#endif
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationDisplayName(QStringLiteral("brwsr"));
    QGuiApplication::setDesktopFileName(QStringLiteral("brwsr"));
    QGuiApplication::setWindowIcon(QIcon(QStringLiteral(":/icon.png")));

    QCommandLineParser args;
    args.setApplicationDescription(QStringLiteral("A minimal, private web browser"));
    args.addHelpOption();
    args.addVersionOption();
    args.addPositionalArgument(QStringLiteral("address"), QStringLiteral("What to open"), QStringLiteral("[address]"));
    const QCommandLineOption data(QStringLiteral("data"), QStringLiteral("Keep everything in <dir> instead of the usual place."), QStringLiteral("dir"));
    const QCommandLineOption offline(QStringLiteral("no-list-updates"), QStringLiteral("Don't fetch block lists."));
    args.addOptions({data, offline});
    args.process(app);
    const QString first = args.positionalArguments().join(QLatin1Char(' '));

    const QString dir = args.isSet(data) ? QDir(args.value(data)).absolutePath() : QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(dir);
    QFile::setPermissions(dir, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);

#ifndef BRWSR_CLICK
    const QString name = QStringLiteral("brwsr-") + QString::fromLatin1(QCryptographicHash::hash(dir.toUtf8(), QCryptographicHash::Sha256).toHex().left(16));
    if (handedOver(name, first)) return 0;
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(name);
    server.listen(name);
#endif

    // "Clear browsing data" finishes here, before the engine opens its files.
    if (QFile::exists(dir + QStringLiteral("/wipe"))) {
        QDir(dir + QStringLiteral("/engine")).removeRecursively();
        QFile::remove(dir + QStringLiteral("/wipe"));
    }
    QDir(dir + QStringLiteral("/waiting")).removeRecursively();

    Shell shell(dir);
    Links links(&shell);
    app.installEventFilter(&links);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("shell"), &shell);
    engine.rootContext()->setContextProperty(QStringLiteral("firstAddress"), first);
    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty()) return 1;

#ifndef BRWSR_CLICK
    QObject::connect(&server, &QLocalServer::newConnection, &shell, [&] {
        while (QLocalSocket* s = server.nextPendingConnection()) {
            QObject::connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
            QObject::connect(s, &QLocalSocket::readyRead, &shell, [s, &shell, &engine] {
                if (!s->canReadLine()) return;
                const QString text = QString::fromUtf8(s->readLine(64 * 1024)).trimmed();
                if (auto* w = qobject_cast<QQuickWindow*>(engine.rootObjects().value(0))) { w->show(); w->raise(); w->requestActivate(); }
                if (!text.isEmpty()) emit shell.openRequested(text);
            });
        }
    });
#endif
    shell.start(!args.isSet(offline));
    return QGuiApplication::exec();
}
