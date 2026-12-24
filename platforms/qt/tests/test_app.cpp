// Drives the real app: its own window, its own engine, real clicks and keys, against tests/site.py.
#include <QBuffer>
#include <QClipboard>
#include <QDir>
#include <QGuiApplication>
#include <QHostAddress>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkProxy>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>
#include <cstdio>
#if QT_VERSION_MAJOR >= 6
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#else
#include <QtWebEngine/qtwebengineglobal.h>
#endif

#include "shell.h"

static const int kHttp = 18080, kTls = 18443;
static const QString kSite = QStringLiteral("http://localhost:18080");

class Answer : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE void set(const QVariant& v) { value = v; got = true; }
    QVariant value;
    bool got = false;
};

class TestApp : public QObject {
    Q_OBJECT
    QTemporaryDir dir_;
    QProcess site_;
    Shell* shell_ = nullptr;
    QQmlApplicationEngine* engine_ = nullptr;
    QQuickWindow* win_ = nullptr;
    Answer answer_;

    QVariant eval(const QString& js, QObject* scope = nullptr) {
        QQmlExpression e(engine_->rootContext(), scope ? scope : win_, js);
        const QVariant v = e.evaluate();
        if (e.hasError()) qWarning().noquote() << "in" << js << ":" << e.error().toString();
        return v;
    }
    QObject* page() { return eval(QStringLiteral("current")).value<QObject*>(); }
    QQuickItem* item(const char* name) { return win_->findChild<QQuickItem*>(QLatin1String(name)); }
    /** Any visible item with this name, even one a Loader made. */
    QQuickItem* seen(const char* name) {
        std::function<QQuickItem*(QQuickItem*)> look = [&](QQuickItem* i) -> QQuickItem* {
            if (i->objectName() == QLatin1String(name) && i->isVisible()) return i;
            for (QQuickItem* c : i->childItems()) if (QQuickItem* r = look(c)) return r;
            return nullptr;
        };
        return look(win_->contentItem());
    }
    /** Runs in the page's own world, as its scripts do. */
    QVariant inPage(const QString& js) {
        answer_.got = false;
        eval(QStringLiteral("current.view.runJavaScript(%1, function(r) { answer.set(r); })").arg(shell_->quote(js)));
        return QTest::qWaitFor([&] { return answer_.got; }, 8000) ? answer_.value : QVariant();
    }
    bool loaded(const QString& url, int ms = 20000) {
        const bool ok = QTest::qWaitFor([&] {
            QObject* p = page();
            return p && p->property("url").toString() == url && p->property("progress").toInt() == 100 && eval(QStringLiteral("current.problem === null")).toBool() && !p->property("title").toString().isEmpty()
                // The engine's own word for it: the end of the load before this one is not the end of this one.
                && eval(QStringLiteral("!!current.view && !current.view.loading && current.view.url.toString() === current.url")).toBool();
        }, ms);
        if (!ok && page()) qWarning().noquote() << "waited for" << url << "but have" << eval(QStringLiteral("JSON.stringify([current.url, current.title, current.progress, current.problem])")).toString();
        return ok;
    }
    bool problem(const QString& kind, int ms = 20000) {
        return QTest::qWaitFor([&] { return eval(QStringLiteral("current && current.problem ? current.problem.kind : ''")).toString() == kind; }, ms);
    }
    QPoint centre(QQuickItem* i) { return i->mapToScene(QPointF(i->width() / 2, i->height() / 2)).toPoint(); }
    /**
     * Clicks an item once it is there and has come to rest. What a row or a column holds is only put in
     * its place when the next frame is drawn, and the pill shows itself on the first frame of its fade:
     * a click sent sooner lands where the item was, or finds none.
     */
    void click(const char* name) {
        QPoint at, was(-1, -1);
        int frames = 0;
        const auto counting = connect(win_, &QQuickWindow::afterAnimating, this, [&] { frames++; });
        const bool still = QTest::qWaitFor([&] {
            QQuickItem* i = seen(name);
            if (!i || !i->isEnabled()) { was = QPoint(-1, -1); return false; }
            if (frames < 2) { win_->update(); return false; }
            frames = 0;
            at = centre(i);
            const bool rests = at == was;
            was = at;
            return rests;
        }, 10000);
        disconnect(counting);
        QVERIFY2(still, name);
        QTest::mouseClick(win_, Qt::LeftButton, Qt::NoModifier, at);
    }
    void drag(QPoint by) {
        const QPoint a = centre(item("orb"));
        QTest::mousePress(win_, Qt::LeftButton, Qt::NoModifier, a);
        for (int i = 1; i <= 8; i++) { QTest::mouseMove(win_, a + by * i / 8); QTest::qWait(15); }
        QTest::mouseRelease(win_, Qt::LeftButton, Qt::NoModifier, a + by);
    }
    void clickInPage(const QString& id) {
        const auto r = inPage(QStringLiteral("(function(){var e=document.getElementById('%1');e.scrollIntoView({block:'center'});var r=e.getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()").arg(id)).toList();
        QVERIFY(r.size() == 2);
        QTest::qWait(150);
        const QPoint at(r[0].toInt(), r[1].toInt());
        QTest::mouseMove(win_, at);
        QTest::qWait(60);
        QTest::mouseClick(win_, Qt::LeftButton, Qt::NoModifier, at);
    }
    void go(const QString& text) { QMetaObject::invokeMethod(win_, "go", Q_ARG(QVariant, text), Q_ARG(QVariant, false)); }
    /** What the site was asked for so far. Over a bare socket, so that no name or proxy has to be looked up. */
    QJsonArray siteLog() {
        QTcpSocket s;
        s.setProxy(QNetworkProxy::NoProxy);
        s.connectToHost(QHostAddress(QHostAddress::LocalHost), kHttp);
        s.waitForConnected(5000);
        s.write("GET /log HTTP/1.0\r\nHost: localhost\r\n\r\n");
        QTest::qWaitFor([&] { return s.state() == QAbstractSocket::UnconnectedState; }, 15000);
        const QByteArray said = s.readAll();
        const QJsonArray log = QJsonDocument::fromJson(said.mid(said.indexOf("\r\n\r\n") + 4)).array();
        // An empty one would let every "it was never asked for" pass.
        if (log.isEmpty()) QTest::qFail(qPrintable(QStringLiteral("the site's log could not be read: ") + s.errorString()), __FILE__, __LINE__);
        return log;
    }
    /** Prints a small picture into the log when asked to: files can't be fetched from a run, its log can. */
    void picture(const char* name) {
        if (qEnvironmentVariableIsEmpty("BRWSR_PICTURES")) return;
        QTest::qWait(700);
        const QImage i = win_->grabWindow();
        i.save(qEnvironmentVariable("BRWSR_PICTURES") + QLatin1Char('/') + QLatin1String(name) + QStringLiteral(".png"));
        QByteArray b;
        QBuffer buf(&b);
        buf.open(QIODevice::WriteOnly);
        i.scaledToWidth(i.width() > i.height() ? 900 : 420, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32).save(&buf, "JPG", 62);
        std::printf("PICTURE %s %s\n", name, b.toBase64().constData());
        std::fflush(stdout);
    }

private slots:
    void initTestCase() {
        QVERIFY(dir_.isValid());
        qputenv("HOME", dir_.path().toLocal8Bit());
        site_.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        site_.start(QStringLiteral("python3"), {QStringLiteral(BRWSR_TEST_SITE), QString::number(kHttp), QString::number(kTls)});
        QVERIFY2(site_.waitForReadyRead(15000), "the site did not start");
        start();
    }
    void start() {
        shell_ = new Shell(dir_.path() + QStringLiteral("/brwsr"));
        engine_ = new QQmlApplicationEngine;
        engine_->rootContext()->setContextProperty(QStringLiteral("shell"), shell_);
        engine_->rootContext()->setContextProperty(QStringLiteral("firstAddress"), QString());
        engine_->rootContext()->setContextProperty(QStringLiteral("answer"), &answer_);
        engine_->load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
        QVERIFY(!engine_->rootObjects().isEmpty());
        win_ = qobject_cast<QQuickWindow*>(engine_->rootObjects().first());
        QVERIFY(win_);
        win_->requestActivate();
        QVERIFY(QTest::qWaitForWindowExposed(win_));
        shell_->start(false);
    }

    void firstWall() {
        QCOMPARE(eval(QStringLiteral("onWall")).toBool(), true);
        QTRY_COMPARE(item("stack")->childItems().size(), 0);
        QTRY_VERIFY(shell_->ruleCount() > 100);
        QCOMPARE(shell_->topSites().size(), 8);
        picture("1-first-wall");
    }

    void typeAnAddress() {
        click("orb");
        QTRY_COMPARE(item("pill")->property("mode").toString(), QStringLiteral("address"));
        QTest::qWait(250);
        for (const QChar c : QStringLiteral("localhost:18080/")) QTest::keyClick(win_, c.toLatin1());
        QTest::keyClick(win_, Qt::Key_Return);
        QVERIFY(loaded(kSite + QStringLiteral("/")));
        QCOMPARE(eval(QStringLiteral("onWall")).toBool(), false);
        QCOMPARE(page()->property("title").toString(), QStringLiteral("Harbour notes"));
        picture("2-page");
    }

    void thePageSeesNothingOfOurs() {
        QCOMPARE(inPage(QStringLiteral("[typeof __brwsr, typeof BrwsrBridge, typeof __brwsrRule, typeof __brwsrTop].join()")).toString(), QStringLiteral("undefined,undefined,undefined,undefined"));
        QCOMPARE(inPage(QStringLiteral("navigator.globalPrivacyControl")).toBool(), true);
        QVERIFY(!inPage(QStringLiteral("navigator.userAgent")).toString().contains(QStringLiteral("QtWebEngine")));
        // But our script did run, in its own world.
        answer_.got = false;
        eval(QStringLiteral("current.run('typeof __brwsr', function(r) { answer.set(r); })"));
        QTRY_VERIFY(answer_.got);
        QCOMPARE(answer_.value.toString(), QStringLiteral("object"));
        bool gpc = false;
        for (const auto& e : siteLog()) if (e.toObject()[QStringLiteral("path")] == QStringLiteral("/")) gpc = e.toObject()[QStringLiteral("gpc")].toString() == QStringLiteral("1");
        QVERIFY(gpc);
    }

    void adsNeverLeave() {
        QVERIFY(inPage(QStringLiteral("typeof adRan")).toString() == QStringLiteral("undefined"));
        for (const auto& e : siteLog()) QVERIFY(!e.toObject()[QStringLiteral("path")].toString().contains(QStringLiteral("gpt.js")));
        QTRY_VERIFY(page()->property("blocked").toInt() >= 1);
        // The switch for one site.
        shell_->setRule(QStringLiteral("localhost"), QStringLiteral("adblockOff"), true);
        QMetaObject::invokeMethod(page(), "reload");
        QTRY_COMPARE_WITH_TIMEOUT(inPage(QStringLiteral("window.adRan")).toInt(), 1, 15000);
        shell_->setRule(QStringLiteral("localhost"), QStringLiteral("adblockOff"), false);
    }

    void cookiesAreRefusedUntilAllowed() {
        go(kSite + QStringLiteral("/two"));
        QVERIFY(loaded(kSite + QStringLiteral("/two")));
        QCOMPARE(inPage(QStringLiteral("document.cookie")).toString(), QString());
        QVERIFY(inPage(QStringLiteral("typeof storeThrew")).toString() == QStringLiteral("undefined"));
        QCOMPARE(inPage(QStringLiteral("localStorage.getItem('k')")).toString(), QStringLiteral("v"));
        for (const auto& e : siteLog()) QVERIFY(e.toObject()[QStringLiteral("cookie")].isNull());

        shell_->setCookies(QStringLiteral("localhost"), true);
        QMetaObject::invokeMethod(page(), "reload");
        QTRY_VERIFY_WITH_TIMEOUT(inPage(QStringLiteral("document.cookie")).toString().contains(QStringLiteral("fromserver=1")), 15000);
        QVERIFY(loaded(kSite + QStringLiteral("/two")));   // to its end, where it sets a cookie of its own
        go(kSite + QStringLiteral("/three"));
        QVERIFY(loaded(kSite + QStringLiteral("/three")));
        QVERIFY(siteLog().last().toObject()[QStringLiteral("path")] == QStringLiteral("/log"));
        bool sent = false;
        for (const auto& e : siteLog()) sent = sent || e.toObject()[QStringLiteral("cookie")].toString().contains(QStringLiteral("fromjs=1"));
        QVERIFY(sent);

        // Taken back: gone from the jar as well.
        shell_->setCookies(QStringLiteral("localhost"), false);
        QTest::qWait(400);
        shell_->setCookies(QStringLiteral("localhost"), true);
        QCOMPARE(inPage(QStringLiteral("document.cookie")).toString(), QString());
        shell_->setCookies(QStringLiteral("localhost"), false);
    }

    void pullingTheOrb() {
        QMetaObject::invokeMethod(page(), "reload");
        QVERIFY(loaded(kSite + QStringLiteral("/three")));
        QTRY_COMPARE(page()->property("canGoBack").toBool(), true);
        drag({-30, 0});  // too little: nothing happens
        QTest::qWait(500);
        QCOMPARE(page()->property("url").toString(), kSite + QStringLiteral("/three"));
        drag({-90, 0});
        QVERIFY(loaded(kSite + QStringLiteral("/two")));
        QTRY_COMPARE(page()->property("canGoForward").toBool(), true);
        QTest::qWait(400);
        drag({74, 0});
        QVERIFY(loaded(kSite + QStringLiteral("/three")));
        QTest::qWait(400);
        drag({0, -90});
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), kSite + QStringLiteral("/three"));
        inPage(QStringLiteral("window.mark=1"));
        QTest::qWait(400);
        drag({0, 74});
        QTRY_COMPARE_WITH_TIMEOUT(inPage(QStringLiteral("typeof mark")).toString(), QStringLiteral("undefined"), 15000);
    }

    void linksThatReachOut() {
        QVERIFY(loaded(kSite + QStringLiteral("/three")));
        clickInPage(QStringLiteral("mail"));
        QTRY_VERIFY(eval(QStringLiteral("question !== null")).toBool());
        picture("3-ask");
        eval(QStringLiteral("settle(false)"));
        QCOMPARE(page()->property("url").toString(), kSite + QStringLiteral("/three"));
        QVERIFY(eval(QStringLiteral("current.problem === null")).toBool());
        const int before = eval(QStringLiteral("listed().length")).toInt();
        clickInPage(QStringLiteral("pop"));
        QTRY_COMPARE_WITH_TIMEOUT(eval(QStringLiteral("listed().length")).toInt(), before + 1, 15000);
        QVERIFY(loaded(kSite + QStringLiteral("/five")));
        eval(QStringLiteral("close(current)"));
        QTRY_COMPARE(page()->property("url").toString(), kSite + QStringLiteral("/three"));
        go(kSite + QStringLiteral("/popup"));
        QVERIFY(loaded(kSite + QStringLiteral("/popup")));
        QTest::qWait(800);
        QCOMPARE(eval(QStringLiteral("listed().length")).toInt(), before);
        for (const char* bad : {"file:///etc/passwd", "javascript:document.title='x'", "chrome://version", "qrc:/qml/Main.qml"}) {
            inPage(QStringLiteral("location.href=%1").arg(shell_->quote(QLatin1String(bad))));
            QTest::qWait(300);
            QVERIFY2(page()->property("url").toString() == kSite + QStringLiteral("/popup") || QByteArray(bad).startsWith("javascript"), bad);
        }
    }

    void noWayPastABadCertificate() {
        go(QStringLiteral("https://badcert.test/"));
        QVERIFY(problem(QStringLiteral("certificate")));
        QCOMPARE(eval(QStringLiteral("current.problem.canContinue")).toBool(), false);
        QVERIFY(!seen("goPlain"));
        picture("4-certificate");
        for (const auto& e : siteLog()) QVERIFY(!e.toObject()[QStringLiteral("host")].toString().startsWith(QStringLiteral("badcert")));
    }

    void httpsFirst() {
        go(QStringLiteral("http://plain.test/six"));
        QVERIFY(problem(QStringLiteral("plain")));
        for (const auto& e : siteLog()) QVERIFY(!e.toObject()[QStringLiteral("host")].toString().startsWith(QStringLiteral("plain")));
        QTRY_VERIFY(seen("goPlain"));
        click("goPlain");
        QVERIFY(loaded(QStringLiteral("http://plain.test/six")));
        QCOMPARE(page()->property("plain").toBool(), true);
    }

    void downloadsAskFirst() {
        go(kSite + QStringLiteral("/six"));
        QVERIFY(loaded(kSite + QStringLiteral("/six")));
        const QDir downloads(shell_->downloadDir());
        const int before = downloads.entryList(QDir::Files).size();
        clickInPage(QStringLiteral("file"));
        QTRY_VERIFY_WITH_TIMEOUT(eval(QStringLiteral("question !== null")).toBool(), 15000);
        QCOMPARE(eval(QStringLiteral("question.title")).toString().contains(QLatin1Char('/')), false);
        QTest::qWait(500);
        QCOMPARE(downloads.entryList(QDir::Files).size(), before);
        eval(QStringLiteral("settle(false)"));
        QTest::qWait(500);
        QCOMPARE(downloads.entryList(QDir::Files).size(), before);
        clickInPage(QStringLiteral("file"));
        QTRY_VERIFY_WITH_TIMEOUT(eval(QStringLiteral("question !== null")).toBool(), 15000);
        eval(QStringLiteral("settle(true)"));
        QTRY_COMPARE_WITH_TIMEOUT(downloads.entryList(QDir::Files).size(), before + 1, 15000);
        QCOMPARE(QFileInfo(downloads.filePath(downloads.entryList(QDir::Files).last())).size(), qint64(5000));
        QCOMPARE(page()->property("url").toString(), kSite + QStringLiteral("/six"));
    }

    void cameraAndPlaceAreDenied() {
        inPage(QStringLiteral("window.geo='';navigator.geolocation.getCurrentPosition(function(){geo='yes'},function(e){geo='no'+e.code})"));
        QTRY_COMPARE_WITH_TIMEOUT(inPage(QStringLiteral("geo")).toString(), QStringLiteral("no1"), 15000);
        inPage(QStringLiteral("window.cam='';navigator.mediaDevices.getUserMedia({video:true,audio:true}).then(function(){cam='yes'},function(e){cam='no'})"));
        QTRY_COMPARE_WITH_TIMEOUT(inPage(QStringLiteral("cam")).toString(), QStringLiteral("no"), 15000);
    }

    void pageQuestions() {
        go(kSite + QStringLiteral("/ask"));
        QTRY_VERIFY_WITH_TIMEOUT(item("question")->isVisible(), 15000);
        picture("5-question");
        QTest::keyClick(win_, Qt::Key_Escape);
        QTRY_VERIFY(!item("question")->isVisible());
        QTRY_COMPARE(inPage(QStringLiteral("window.said")).toBool(), false);
        go(kSite + QStringLiteral("/banner"));
        QVERIFY(loaded(kSite + QStringLiteral("/banner")));
        QTRY_COMPARE_WITH_TIMEOUT(inPage(QStringLiteral("window.said")).toString(), QStringLiteral("no"), 8000);
    }

    void zapping() {
        go(kSite + QStringLiteral("/six"));
        QVERIFY(loaded(kSite + QStringLiteral("/six")));
        QCOMPARE(inPage(QStringLiteral("getComputedStyle(promo).display")).toString(), QStringLiteral("block"));
        QMetaObject::invokeMethod(win_, "zap");
        QTRY_VERIFY(seen("zapBar"));
        QTest::qWait(300);
        clickInPage(QStringLiteral("promo"));
        QTRY_VERIFY(eval(QStringLiteral("current.zapped !== null")).toBool());
        picture("6-zap");
        click("zapIt");
        QTRY_COMPARE(inPage(QStringLiteral("getComputedStyle(promo).display")).toString(), QStringLiteral("none"));
        QMetaObject::invokeMethod(win_, "stopTools");
        QMetaObject::invokeMethod(page(), "reload");
        QTest::qWait(300);
        QVERIFY(loaded(kSite + QStringLiteral("/six")));
        QCOMPARE(inPage(QStringLiteral("getComputedStyle(promo).display")).toString(), QStringLiteral("none"));
        go(kSite + QStringLiteral("/"));
        QVERIFY(loaded(kSite + QStringLiteral("/")));
        shell_->unzap(QStringLiteral("localhost"), 0, false);
        QTRY_COMPARE(inPage(QStringLiteral("getComputedStyle(promo).display")).toString(), QStringLiteral("block"));
    }

    void readMode() {
        eval(QStringLiteral("current.read(true)"));
        QTRY_COMPARE(page()->property("reading").toBool(), true);
        QVERIFY(inPage(QStringLiteral("!!document.querySelector('[data-brwsr-reader]')")).toBool());
        picture("7-read");
        QCOMPARE(eval(QStringLiteral("current.back()")).toBool(), true);
        QCOMPARE(page()->property("url").toString(), kSite + QStringLiteral("/"));
        QTRY_COMPARE(inPage(QStringLiteral("!!document.querySelector('[data-brwsr-reader]')")).toBool(), false);
    }

    void theMenus() {
        click("orb");
        QTRY_COMPARE(item("pill")->property("mode").toString(), QStringLiteral("address"));
        for (const QChar c : QStringLiteral("moss")) QTest::keyClick(win_, c.toLatin1());
        QTRY_VERIFY(eval(QStringLiteral("list.length"), item("pill")).toInt() >= 1);
        picture("8-address");
        click("menuButton");
        QTRY_VERIFY(seen("siteLine"));
        picture("9-menu");
        click("siteLine");
        QTRY_VERIFY(seen("cookieLine"));
        picture("10-site");
        QTest::keyClick(win_, Qt::Key_Escape);
        QTRY_VERIFY(seen("settingsLine"));
        click("settingsLine");
        QTest::qWait(200);
        picture("11-settings");
        eval(QStringLiteral("hide()"), item("pill"));
        QTRY_COMPARE(item("pill")->isVisible(), false);
    }

    void theWall() {
        for (const char* p : {"/two", "/three", "/four", "/five"}) {
            QMetaObject::invokeMethod(win_, "openText", Q_ARG(QVariant, kSite + QLatin1String(p)));
            QVERIFY(loaded(kSite + QLatin1String(p)));
            QTest::qWait(1500);
        }
        const int open = eval(QStringLiteral("listed().length")).toInt();
        QVERIFY(open >= 5);
        // Going to an address that is open goes to that page, not to a second one.
        go(kSite + QStringLiteral("/two"));
        QTest::qWait(300);
        QCOMPARE(eval(QStringLiteral("listed().length")).toInt(), open);
        QTest::keyClick(win_, Qt::Key_Up, Qt::AltModifier);
        QTRY_COMPARE(eval(QStringLiteral("onWall")).toBool(), true);
        QTRY_COMPARE_WITH_TIMEOUT(eval(QStringLiteral("current.picture.toString() !== ''")).toBool(), true, 8000);
        // It fades in, and takes nothing from the mouse before it can be seen.
        QTRY_COMPARE(item("wall")->opacity(), 1.0);
        picture("12-wall");
        const int cols = shell_->cols();
        QWheelEvent w(QPointF(300, 300), win_->mapToGlobal(QPoint(300, 300)), {}, QPoint(0, 120), Qt::NoButton, Qt::ControlModifier, Qt::NoScrollPhase, false);
        QCoreApplication::sendEvent(win_, &w);
        QTRY_COMPARE(shell_->cols(), cols - 1);
        picture("13-wall-bigger");
        shell_->setCols(cols);
        QTest::keyClick(win_, Qt::Key_Right);
        QTest::keyClick(win_, Qt::Key_Delete);
        QTRY_COMPARE(eval(QStringLiteral("listed().length")).toInt(), open - 1);
        QTest::keyClick(win_, Qt::Key_Return);
        QTRY_COMPARE(eval(QStringLiteral("onWall")).toBool(), false);
    }

    void corners() {
        const QPoint a = centre(item("orb"));
        QTest::mousePress(win_, Qt::LeftButton, Qt::NoModifier, a);
        QTest::qWait(700);
        for (int i = 1; i <= 10; i++) { QTest::mouseMove(win_, a + (QPoint(100, 100) - a) * i / 10); QTest::qWait(15); }
        QTest::mouseRelease(win_, Qt::LeftButton, Qt::NoModifier, QPoint(100, 100));
        QTRY_COMPARE(shell_->corner(), QStringLiteral("TopLeft"));
        QTRY_COMPARE(item("orb")->x(), shell_->inset());
        QTRY_COMPARE(item("orb")->y(), shell_->inset());
        shell_->setCorner(QStringLiteral("BottomRight"));
    }

    /** Ubuntu Touch's sharing and file choosing, as far as it goes without a phone: it loads against the system's own parts, and asks the right thing. */
    void theHubLoads() {
        const QString path = qEnvironmentVariable("BRWSR_HUB");
        if (path.isEmpty()) QSKIP("needs Ubuntu Touch's QML modules");
        QQmlComponent c(engine_, QUrl::fromLocalFile(path));
        QObject* hub = c.create(engine_->rootContext());
        QVERIFY2(hub, qPrintable(c.errorString()));
        QCOMPARE(hub->property("visible").toBool(), false);
        QMetaObject::invokeMethod(hub, "share", Q_ARG(QVariant, kSite));
        QCOMPARE(eval(QStringLiteral("shipment.url"), hub).toString(), kSite);
        QMetaObject::invokeMethod(hub, "finish", Q_ARG(QVariant, QVariant()));
        QCOMPARE(eval(QStringLiteral("shipment === null"), hub).toBool(), true);
        QMetaObject::invokeMethod(hub, "hand", Q_ARG(QVariant, QStringLiteral("/x/a.pdf")));
        QCOMPARE(eval(QStringLiteral("shipment.url"), hub).toString(), QStringLiteral("file:///x/a.pdf"));
        delete hub;
    }

    void aRestartKeepsThePages() {
        const QStringList open = eval(QStringLiteral("listed().map(function(p){return p.url})")).toStringList();
        QVERIFY(open.size() >= 3);
        QTest::qWait(200);
        const QStringList again = shell_->restoreOpen();
        QCOMPARE(again, open);
        Shell second(dir_.path() + QStringLiteral("/brwsr"));
        QCOMPARE(second.restoreOpen(), open);
    }

    void cleanupTestCase() {
        delete engine_;
        delete shell_;
        site_.kill();
        site_.waitForFinished();
    }
};

int main(int argc, char** argv) {
    // Names that behave like public sites, all answered here: one with no https, one with a bad certificate, one ad server.
    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", qgetenv("QTWEBENGINE_CHROMIUM_FLAGS") +
        " --host-resolver-rules=\"MAP plain.test:80 127.0.0.1:18080,MAP plain.test:443 127.0.0.1:9,MAP badcert.test:443 127.0.0.1:18443,MAP *.doubleclick.net:80 127.0.0.1:18080\"");
#if QT_VERSION_MAJOR >= 6
    QtWebEngineQuick::initialize();
#else
    QtWebEngine::initialize();
#endif
    QGuiApplication app(argc, argv);
    QCoreApplication::setApplicationVersion(QStringLiteral("test"));
    TestApp t;
    return QTest::qExec(&t, argc, argv);
}
#include "test_app.moc"
