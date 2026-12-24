# Shared fixtures

One set of cases for the logic that exists twice: in Kotlin (`app/`) and in C++ (`platforms/core/`, used by
Ubuntu Touch, Linux, Windows, macOS, iPhone and iPad). `SharedFixturesTest.kt` and `test_core.cpp` both run every
line, so the two can't drift apart without a red build.

Tab-separated. `#` starts a comment line. In a field, `\t`, `\n`, `\\` and `\uXXXX` are escapes, and `~` alone means
"nothing" (null or empty). A list is joined with ` | `.
