#pragma once
// How the orb and the wall feel: pure maths, shared with the Android app through fixtures/logic.tsv.
#include <string>

namespace brwsr {

struct Corner {
    bool bottom = true, right = true;
    static Corner nearest(double x, double y, double w, double h) { return {y > h / 2, x > w / 2}; }
    std::string name() const;
    static Corner byName(const std::string& n);
};

/** The wall's density: pinch like a photo grid. Fingers apart = fewer, bigger pages. */
namespace wall {
constexpr int kMin = 1, kMax = 6, kDefault = 3;
int colsFor(int startCols, double zoom);
int refreshMillis(int cols);
/** Width over height of one tile: the window's own shape, kept between a phone page and a wide one. */
double tileAspect(double w, double h);
/** One wheel notch at a time: collects small steps and answers -1, 0 or +1 columns. */
struct WheelSteps {
    double sum = 0;
    int add(double angle);
};
}  // namespace wall

enum class Pull { Left, Right, Down, Up };
enum class OrbAction { Back, Wall, Forward, Reload, Share };

namespace orb {
constexpr double kSize = 54, kArm = 62, kFollow = 0.62, kMaxOffset = 60, kDisabledMax = 12, kDisabledFollow = 0.15;
constexpr double kInset = 56, kInsetMin = 24, kInsetMax = 96;
Pull direction(double dx, double dy);
double offset(double distance, bool enabled);
bool armed(double distance, bool enabled, double armAt = kArm);
/** Pulling toward the near edge leaves less room, so a tight inset arms sooner. */
double armDistance(Pull dir, Corner corner, double inset, double orbSize);
OrbAction action(Pull dir, bool canGoBack);
bool enabled(Pull dir, bool onPage, bool canGoForward);
const char* name(OrbAction a);
const char* name(Pull p);
}  // namespace orb

}  // namespace brwsr
