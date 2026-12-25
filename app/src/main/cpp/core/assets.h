#pragma once
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

using Bytes = std::vector<uint8_t>;
// Provided by the platform (APK on Android, folder on Linux). Returns an empty buffer when the file is missing.
using AssetReader = std::function<Bytes(const std::string&)>;
inline std::string textOf(const Bytes& b) { return {b.begin(), b.end()}; }

#ifdef __ANDROID__
#include <android/log.h>
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "RedHollow", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "RedHollow", __VA_ARGS__)
#else
#include <cstdio>
#define LOGI(...) (printf(__VA_ARGS__), puts(""))
#define LOGE(...) (fprintf(stderr, "ERREUR " __VA_ARGS__), fputs("\n", stderr))
#endif
