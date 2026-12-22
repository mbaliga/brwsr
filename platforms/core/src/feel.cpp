#include "feel.h"

#include <algorithm>
#include <cmath>

namespace brwsr {

std::string Corner::name() const { return std::string(bottom ? "Bottom" : "Top") + (right ? "Right" : "Left"); }
Corner Corner::byName(const std::string& n) {
    for (bool b : {false, true}) for (bool r : {false, true}) if (Corner{b, r}.name() == n) return {b, r};
    return {};
}

namespace wall {
int colsFor(int startCols, double zoom) {
    if (!(zoom > 0)) return std::clamp(startCols, kMin, kMax);
    // The exponent makes a modest pinch cross a step.
    const double n = std::floor(startCols / std::pow(zoom, 1.15) + 0.5);
    return static_cast<int>(std::clamp(n, static_cast<double>(kMin), static_cast<double>(kMax)));
}
int refreshMillis(int cols) { return cols <= 2 ? 1500 : cols <= 4 ? 3000 : 6000; }
double tileAspect(double w, double h) { return h > 0 ? std::clamp(w / h, 0.8, 1.6) : 0.8; }
int WheelSteps::add(double angle) {
    if ((angle > 0) != (sum > 0)) sum = 0;
    sum += angle;
    if (std::fabs(sum) < 120) return 0;
    const int step = sum > 0 ? -1 : 1;
    sum = 0;
    return step;
}
}  // namespace wall

namespace orb {
Pull direction(double dx, double dy) {
    if (std::fabs(dx) > std::fabs(dy)) return dx < 0 ? Pull::Left : Pull::Right;
    return dy > 0 ? Pull::Down : Pull::Up;
}
double offset(double d, bool enabled) { return enabled ? std::min(kMaxOffset, d * kFollow) : std::min(kDisabledMax, d * kDisabledFollow); }
bool armed(double d, bool enabled, double armAt) { return enabled && d >= armAt; }
double armDistance(Pull dir, Corner c, double inset, double orbSize) {
    const bool toward = dir == Pull::Left ? !c.right : dir == Pull::Right ? c.right : dir == Pull::Up ? !c.bottom : c.bottom;
    return toward ? std::min(kArm, inset + orbSize / 2 - 8) : kArm;
}
OrbAction action(Pull dir, bool canGoBack) {
    switch (dir) {
        case Pull::Left: return canGoBack ? OrbAction::Back : OrbAction::Wall;
        case Pull::Right: return OrbAction::Forward;
        case Pull::Down: return OrbAction::Reload;
        default: return OrbAction::Share;
    }
}
bool enabled(Pull dir, bool onPage, bool canGoForward) { return onPage && (dir != Pull::Right || canGoForward); }
const char* name(OrbAction a) {
    static const char* n[] = {"Back", "Wall", "Forward", "Reload", "Share"};
    return n[static_cast<int>(a)];
}
const char* name(Pull p) {
    static const char* n[] = {"Left", "Right", "Down", "Up"};
    return n[static_cast<int>(p)];
}
}  // namespace orb

}  // namespace brwsr
