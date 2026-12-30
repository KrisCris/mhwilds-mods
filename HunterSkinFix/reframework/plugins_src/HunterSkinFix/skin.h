// The picture side of Hunter Skin Fix: takes a skin texture as the game stores it (BC1 or BC7 blocks), evens out the
// knee and elbow patches, smooths and brightens the skin, and gives a finished BC7 texture back. No Direct3D, no game
// code here, so the offline test runs exactly what the plugin runs.
//
// Colours are handled as sRGB 0..255. "Units" are texels of the standard-size texture (body 1024x2048, face 512x1024);
// the high-res pack's textures are twice as wide with the same layout, so everything is scaled by units.
#pragma once

#include <algorithm>
#include <atomic>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <functional>
#include <iterator>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

namespace skin {

// ------------------------------------------------------------------------------------------------
// small thread pool: parallel(n, f) runs f(begin, end) over 0..n and waits
// ------------------------------------------------------------------------------------------------
class Pool {
public:
    explicit Pool(int threads, void (*on_start)() = nullptr) {
        for (int i = 0; i < threads; ++i)
            std::thread([this, on_start] { if (on_start) on_start(); work(); }).detach();   // lives as long as the process
    }
    void run(int n, const std::function<void(int, int)>& f) {
        if (n <= 0) return;
        const int step = std::max(1, n / 48);
        auto job = std::make_shared<Job>();
        job->n = n; job->step = step; job->f = &f; job->left = (n + step - 1) / step;
        { std::lock_guard l(m_); job_ = job; ++turn_; }
        cv_.notify_all();
        help(*job);
        std::unique_lock l(job->m);
        job->done.wait(l, [&] { return job->left.load() == 0; });
    }
private:
    struct Job { int n, step; const std::function<void(int, int)>* f; std::atomic<int> next{0}, left{0}; std::mutex m; std::condition_variable done; };
    static void help(Job& j) {
        for (;;) {
            const int b = j.next.fetch_add(j.step);
            if (b >= j.n) return;
            (*j.f)(b, std::min(j.n, b + j.step));
            if (j.left.fetch_sub(1) == 1) { std::lock_guard l(j.m); j.done.notify_all(); }
        }
    }
    void work() {
        uint64_t seen = 0;
        for (;;) {
            std::shared_ptr<Job> j;
            { std::unique_lock l(m_); cv_.wait(l, [&] { return turn_ != seen; }); seen = turn_; j = job_; }
            help(*j);
        }
    }
    std::mutex m_;
    std::condition_variable cv_;
    std::shared_ptr<Job> job_;
    uint64_t turn_ = 0;
};

// ------------------------------------------------------------------------------------------------
// BC1 and BC7 blocks
// ------------------------------------------------------------------------------------------------
enum class Format { BC1, BC7 };
inline int block_bytes(Format f) { return f == Format::BC1 ? 8 : 16; }

struct Block { float px[16][4]; };   // RGBA 0..255

inline void color565(uint16_t c, float* o) {
    o[0] = float((c >> 11) & 31) * (255.0f / 31.0f);
    o[1] = float((c >> 5) & 63) * (255.0f / 63.0f);
    o[2] = float(c & 31) * (255.0f / 31.0f);
}
inline uint16_t to565(const float* c) {
    const int r = std::clamp(int(c[0] * (31.0f / 255.0f) + 0.5f), 0, 31), g = std::clamp(int(c[1] * (63.0f / 255.0f) + 0.5f), 0, 63),
              b = std::clamp(int(c[2] * (31.0f / 255.0f) + 0.5f), 0, 31);
    return uint16_t(r << 11 | g << 5 | b);
}

inline void bc1_decode(const uint8_t* b, Block& out) {
    const uint16_t c0 = uint16_t(b[0] | b[1] << 8), c1 = uint16_t(b[2] | b[3] << 8);
    float p[4][4] = {};
    color565(c0, p[0]);
    color565(c1, p[1]);
    for (int i = 0; i < 3; ++i) {
        if (c0 > c1) { p[2][i] = (2 * p[0][i] + p[1][i]) / 3; p[3][i] = (p[0][i] + 2 * p[1][i]) / 3; }
        else p[2][i] = (p[0][i] + p[1][i]) / 2;
    }
    for (int k = 0; k < 4; ++k) p[k][3] = 255;
    uint32_t idx;
    memcpy(&idx, b + 4, 4);
    for (int k = 0; k < 16; ++k) memcpy(out.px[k], p[idx >> (2 * k) & 3], 16);
}

// Longest direction of the block's colours, over the first `ch` channels.
inline void main_axis(const Block& in, int ch, float* mean, float* ax) {
    float cov[4][4] = {};
    for (int i = 0; i < ch; ++i) { mean[i] = 0; for (int k = 0; k < 16; ++k) mean[i] += in.px[k][i]; mean[i] /= 16; }
    for (int k = 0; k < 16; ++k)
        for (int i = 0; i < ch; ++i)
            for (int j = i; j < ch; ++j) cov[i][j] += (in.px[k][i] - mean[i]) * (in.px[k][j] - mean[j]);
    for (int i = 0; i < ch; ++i) for (int j = 0; j < i; ++j) cov[i][j] = cov[j][i];
    for (int i = 0; i < ch; ++i) ax[i] = 1.0f + 0.1f * float(i);
    for (int it = 0; it < 8; ++it) {
        float n[4] = {}, len = 0;
        for (int i = 0; i < ch; ++i) { for (int j = 0; j < ch; ++j) n[i] += cov[i][j] * ax[j]; len += n[i] * n[i]; }
        len = std::sqrt(len);
        if (len < 1e-6f) break;
        for (int i = 0; i < ch; ++i) ax[i] = n[i] / len;
    }
    float len = 0;
    for (int i = 0; i < ch; ++i) len += ax[i] * ax[i];
    len = std::sqrt(len);
    for (int i = 0; i < ch; ++i) ax[i] /= len;
}

inline float bc1_pick(const Block& in, uint16_t c0, uint16_t c1, uint32_t* idx) {
    float p[4][3];
    color565(c0, p[0]);
    color565(c1, p[1]);
    for (int i = 0; i < 3; ++i) { p[2][i] = (2 * p[0][i] + p[1][i]) / 3; p[3][i] = (p[0][i] + 2 * p[1][i]) / 3; }
    float err = 0;
    *idx = 0;
    for (int k = 0; k < 16; ++k) {
        int best = 0;
        float bd = 1e30f;
        for (int q = 0; q < (c0 == c1 ? 1 : 4); ++q) {
            const float x = in.px[k][0] - p[q][0], y = in.px[k][1] - p[q][1], z = in.px[k][2] - p[q][2], d = x * x + y * y + z * z;
            if (d < bd) { bd = d; best = q; }
        }
        err += bd;
        *idx |= uint32_t(best) << (2 * k);
    }
    return err;
}

// Four-colour BC1: ends on the main axis, then one least-squares step, whichever is closer.
inline void bc1_encode(const Block& in, uint8_t* out) {
    float mean[4], ax[4], lo = 1e30f, hi = -1e30f, e0[3], e1[3];
    main_axis(in, 3, mean, ax);
    for (int k = 0; k < 16; ++k) {
        const float t = (in.px[k][0] - mean[0]) * ax[0] + (in.px[k][1] - mean[1]) * ax[1] + (in.px[k][2] - mean[2]) * ax[2];
        lo = std::min(lo, t);
        hi = std::max(hi, t);
    }
    for (int i = 0; i < 3; ++i) { e0[i] = mean[i] + ax[i] * hi; e1[i] = mean[i] + ax[i] * lo; }
    uint16_t c0 = to565(e0), c1 = to565(e1);
    if (c0 < c1) std::swap(c0, c1);
    uint32_t idx;
    float err = bc1_pick(in, c0, c1, &idx);
    if (c0 != c1) {
        static constexpr float w[4] = {1.0f, 0.0f, 2.0f / 3.0f, 1.0f / 3.0f};
        float aa = 0, bb = 0, ab = 0, ax2[3] = {}, bx[3] = {};
        for (int k = 0; k < 16; ++k) {
            const float a = w[idx >> (2 * k) & 3], b = 1 - a;
            aa += a * a; bb += b * b; ab += a * b;
            for (int i = 0; i < 3; ++i) { ax2[i] += a * in.px[k][i]; bx[i] += b * in.px[k][i]; }
        }
        const float det = aa * bb - ab * ab;
        if (std::fabs(det) > 1e-4f) {
            for (int i = 0; i < 3; ++i) { e0[i] = (ax2[i] * bb - bx[i] * ab) / det; e1[i] = (bx[i] * aa - ax2[i] * ab) / det; }
            uint16_t d0 = to565(e0), d1 = to565(e1);
            if (d0 < d1) std::swap(d0, d1);
            uint32_t idx2;
            const float err2 = bc1_pick(in, d0, d1, &idx2);
            if (err2 < err) { c0 = d0; c1 = d1; idx = idx2; }
        }
    }
    out[0] = uint8_t(c0); out[1] = uint8_t(c0 >> 8); out[2] = uint8_t(c1); out[3] = uint8_t(c1 >> 8);
    memcpy(out + 4, &idx, 4);
}

namespace bc7 {
inline constexpr uint16_t P2[64] = {
    0xCCCC, 0x8888, 0xEEEE, 0xECC8, 0xC880, 0xFEEC, 0xFEC8, 0xEC80, 0xC800, 0xFFEC, 0xFE80, 0xE800, 0xFFE8, 0xFF00, 0xFFF0, 0xF000,
    0xF710, 0x008E, 0x7100, 0x08CE, 0x008C, 0x7310, 0x3100, 0x8CCE, 0x088C, 0x3110, 0x6666, 0x366C, 0x17E8, 0x0FF0, 0x718E, 0x399C,
    0xAAAA, 0xF0F0, 0x5A5A, 0x33CC, 0x3C3C, 0x55AA, 0x9696, 0xA55A, 0x73CE, 0x13C8, 0x324C, 0x3BDC, 0x6996, 0xC33C, 0x9966, 0x0660,
    0x0272, 0x04E4, 0x4E40, 0x2720, 0xC936, 0x936C, 0x39C6, 0x639C, 0x9336, 0x9CC6, 0x817E, 0xE718, 0xCCF0, 0x0FCC, 0x7744, 0xEE22};
inline constexpr uint8_t A2[64] = {
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 2, 8, 2, 2, 8, 8, 15, 2, 8, 2, 2, 8, 8, 2, 2,
    15, 15, 6, 8, 2, 8, 15, 15, 2, 8, 2, 2, 2, 15, 15, 6, 6, 2, 6, 8, 15, 15, 2, 2, 15, 15, 15, 15, 15, 2, 2, 15};
inline constexpr uint32_t P3[64] = {
    0xAA685050, 0x6A5A5040, 0x5A5A4200, 0x5450A0A8, 0xA5A50000, 0xA0A05050, 0x5555A0A0, 0x5A5A5050, 0xAA550000, 0xAA555500, 0xAAAA5500,
    0x90909090, 0x94949494, 0xA4A4A4A4, 0xA9A59450, 0x2A0A4250, 0xA5945040, 0x0A425054, 0xA5A5A500, 0x55A0A0A0, 0xA8A85454, 0x6A6A4040,
    0xA4A45000, 0x1A1A0500, 0x0050A4A4, 0xAAA59090, 0x14696914, 0x69691400, 0xA08585A0, 0xAA821414, 0x50A4A450, 0x6A5A0200, 0xA9A58000,
    0x5090A0A8, 0xA8A09050, 0x24242424, 0x00AA5500, 0x24924924, 0x24499224, 0x50A50A50, 0x500AA550, 0xAAAA4444, 0x66660000, 0xA5A0A5A0,
    0x50A050A0, 0x69286928, 0x44AAAA44, 0x66666600, 0xAA444444, 0x54A854A8, 0x95809580, 0x96969600, 0xA85454A8, 0x80959580, 0xAA141414,
    0x96960000, 0xAAAA1414, 0xA05050A0, 0xA0A5A5A0, 0x96000000, 0x40804080, 0xA9A8A9A8, 0xAAAAAA44, 0x2A4A5254};
inline constexpr uint8_t A3[64][2] = {
    {3, 15}, {3, 8}, {15, 8}, {15, 3}, {8, 15}, {3, 15}, {15, 3}, {15, 8}, {8, 15}, {8, 15}, {6, 15}, {6, 15}, {6, 15}, {5, 15}, {3, 15}, {3, 8},
    {3, 15}, {3, 8}, {8, 15}, {15, 3}, {3, 15}, {3, 8}, {6, 15}, {10, 8}, {5, 3}, {8, 15}, {8, 6}, {6, 10}, {8, 15}, {5, 15}, {15, 10}, {15, 8},
    {8, 15}, {15, 3}, {3, 15}, {5, 10}, {6, 10}, {10, 8}, {8, 9}, {15, 10}, {15, 6}, {3, 15}, {15, 8}, {5, 15}, {15, 3}, {15, 6}, {15, 6}, {15, 8},
    {3, 15}, {15, 3}, {5, 15}, {5, 15}, {5, 15}, {8, 15}, {5, 15}, {10, 15}, {5, 15}, {10, 15}, {8, 15}, {13, 15}, {15, 3}, {12, 15}, {3, 15}, {3, 8}};
inline constexpr uint8_t W2[4] = {0, 21, 43, 64}, W3[8] = {0, 9, 18, 27, 37, 46, 55, 64},
                         W4[16] = {0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64};
inline const uint8_t* weights(int bits) { return bits == 2 ? W2 : bits == 3 ? W3 : W4; }
struct Mode { uint8_t subsets, part, rot, isel, color, alpha, pend, pshared, ib, ib2; };
inline constexpr Mode kModes[8] = {{3, 4, 0, 0, 4, 0, 1, 0, 3, 0}, {2, 6, 0, 0, 6, 0, 0, 1, 3, 0}, {3, 6, 0, 0, 5, 0, 0, 0, 2, 0}, {2, 6, 0, 0, 7, 0, 1, 0, 2, 0},
                                   {1, 0, 2, 1, 5, 6, 0, 0, 2, 3}, {1, 0, 2, 0, 7, 8, 0, 0, 2, 2}, {1, 0, 0, 0, 7, 7, 1, 0, 4, 0}, {2, 6, 0, 0, 5, 5, 1, 0, 2, 0}};
struct Bits {
    uint64_t lo, hi;
    int pos = 0;
    explicit Bits(const uint8_t* b) { memcpy(&lo, b, 8); memcpy(&hi, b + 8, 8); }
    uint32_t take(int n) {
        if (!n) return 0;
        const uint64_t v = pos >= 64 ? hi >> (pos - 64) : pos ? lo >> pos | hi << (64 - pos) : lo;
        pos += n;
        return uint32_t(v & ((1ull << n) - 1));
    }
};
inline int subset(int ns, int part, int i) { return ns == 1 ? 0 : ns == 2 ? P2[part] >> i & 1 : int(P3[part] >> (2 * i) & 3); }
} // namespace bc7

inline void bc7_decode(const uint8_t* b, Block& out) {
    using namespace bc7;
    int mode = 0;
    while (mode < 8 && !(b[0] >> mode & 1)) ++mode;
    if (mode == 8) { memset(&out, 0, sizeof(out)); return; }
    const Mode& M = kModes[mode];
    Bits s(b);
    s.take(mode + 1);
    const int part = int(s.take(M.part)), rot = int(s.take(M.rot)), isel = int(s.take(M.isel)), ne = M.subsets * 2;
    int ep[6][4];
    for (int c = 0; c < 3; ++c) for (int e = 0; e < ne; ++e) ep[e][c] = int(s.take(M.color));
    for (int e = 0; e < ne; ++e) ep[e][3] = M.alpha ? int(s.take(M.alpha)) : 255;
    int cb = M.color, ab = M.alpha;
    if (M.pend || M.pshared) {
        int p[6];
        for (int e = 0; e < (M.pend ? ne : M.subsets); ++e) p[e] = int(s.take(1));
        for (int e = 0; e < ne; ++e) {
            const int v = M.pend ? p[e] : p[e / 2];
            for (int c = 0; c < 3; ++c) ep[e][c] = ep[e][c] << 1 | v;
            if (ab) ep[e][3] = ep[e][3] << 1 | v;
        }
        ++cb;
        if (ab) ++ab;
    }
    auto widen = [](int v, int bits) { v <<= 8 - bits; return v | v >> bits; };
    for (int e = 0; e < ne; ++e) {
        for (int c = 0; c < 3; ++c) ep[e][c] = widen(ep[e][c], cb);
        if (ab) ep[e][3] = widen(ep[e][3], ab);
    }
    const int a1 = M.subsets == 2 ? A2[part] : M.subsets == 3 ? A3[part][0] : 0, a2 = M.subsets == 3 ? A3[part][1] : 0;
    int i1[16], i2[16] = {};
    for (int i = 0; i < 16; ++i) i1[i] = int(s.take(M.ib - (i == 0 || i == a1 && a1 || i == a2 && a2 ? 1 : 0)));
    if (M.ib2) for (int i = 0; i < 16; ++i) i2[i] = int(s.take(M.ib2 - (i == 0 ? 1 : 0)));
    for (int i = 0; i < 16; ++i) {
        const int sub = subset(M.subsets, part, i);
        const int *e0 = ep[2 * sub], *e1 = ep[2 * sub + 1];
        int wc, wa;
        if (!M.ib2) wc = wa = weights(M.ib)[i1[i]];
        else if (!isel) { wc = weights(M.ib)[i1[i]]; wa = weights(M.ib2)[i2[i]]; }
        else { wc = weights(M.ib2)[i2[i]]; wa = weights(M.ib)[i1[i]]; }
        int px[4];
        for (int c = 0; c < 4; ++c) { const int w = c == 3 ? wa : wc; px[c] = ((64 - w) * e0[c] + w * e1[c] + 32) >> 6; }
        if (rot) std::swap(px[rot - 1], px[3]);
        for (int c = 0; c < 4; ++c) out.px[i][c] = float(px[c]);
    }
}

// BC7 mode 6 (one RGBA line, 16 steps): plenty for smooth skin.
inline void bc7_encode(const Block& in, uint8_t* out) {
    using namespace bc7;
    float mean[4], ax[4], lo = 1e30f, hi = -1e30f;
    main_axis(in, 4, mean, ax);
    for (int k = 0; k < 16; ++k) {
        float t = 0;
        for (int i = 0; i < 4; ++i) t += (in.px[k][i] - mean[i]) * ax[i];
        lo = std::min(lo, t);
        hi = std::max(hi, t);
    }
    float e[2][4];
    for (int i = 0; i < 4; ++i) { e[0][i] = mean[i] + ax[i] * lo; e[1][i] = mean[i] + ax[i] * hi; }
    int best_q[2][4] = {}, best_p[2] = {}, best_i[16] = {};
    float best = 1e30f;
    for (int round = 0; round < 2; ++round) {
        int q[2][4], p[2], v[2][4], idx[16];
        for (int n = 0; n < 2; ++n) {
            float be = 1e30f;
            for (int pb = 0; pb < 2; ++pb) {
                int t[4];
                float d = 0;
                for (int i = 0; i < 4; ++i) {
                    t[i] = std::clamp(int((e[n][i] - float(pb)) * 0.5f + 0.5f), 0, 127);
                    const float x = float(t[i] * 2 + pb) - e[n][i];
                    d += x * x;
                }
                if (d < be) { be = d; p[n] = pb; memcpy(q[n], t, sizeof(t)); }
            }
            for (int i = 0; i < 4; ++i) v[n][i] = q[n][i] * 2 + p[n];
        }
        float dir[4], len = 0, err = 0;
        for (int i = 0; i < 4; ++i) { dir[i] = float(v[1][i] - v[0][i]); len += dir[i] * dir[i]; }
        for (int k = 0; k < 16; ++k) {
            float t = 0;
            for (int i = 0; i < 4; ++i) t += (in.px[k][i] - float(v[0][i])) * dir[i];
            const float w = len > 0 ? std::clamp(t / len, 0.0f, 1.0f) * 64.0f : 0.0f;
            int c = std::clamp(int(w * (15.0f / 64.0f) + 0.5f), 0, 15);
            if (c > 0 && std::fabs(float(W4[c - 1]) - w) < std::fabs(float(W4[c]) - w)) --c;
            if (c < 15 && std::fabs(float(W4[c + 1]) - w) < std::fabs(float(W4[c]) - w)) ++c;
            idx[k] = c;
            for (int i = 0; i < 4; ++i) {
                const float x = float(((64 - W4[c]) * v[0][i] + W4[c] * v[1][i] + 32) >> 6) - in.px[k][i];
                err += x * x;
            }
        }
        if (err < best) { best = err; memcpy(best_q, q, sizeof(q)); memcpy(best_p, p, sizeof(p)); memcpy(best_i, idx, sizeof(idx)); }
        if (round) break;
        float aa = 0, bb = 0, ab = 0, xa[4] = {}, xb[4] = {};
        for (int k = 0; k < 16; ++k) {
            const float b = float(W4[idx[k]]) / 64.0f, a = 1 - b;
            aa += a * a; bb += b * b; ab += a * b;
            for (int i = 0; i < 4; ++i) { xa[i] += a * in.px[k][i]; xb[i] += b * in.px[k][i]; }
        }
        const float det = aa * bb - ab * ab;
        if (std::fabs(det) < 1e-4f) break;
        for (int i = 0; i < 4; ++i) { e[0][i] = std::clamp((xa[i] * bb - xb[i] * ab) / det, 0.0f, 255.0f); e[1][i] = std::clamp((xb[i] * aa - xa[i] * ab) / det, 0.0f, 255.0f); }
    }
    if (best_i[0] & 8) {   // the first index is stored without its top bit
        for (int i = 0; i < 4; ++i) std::swap(best_q[0][i], best_q[1][i]);
        std::swap(best_p[0], best_p[1]);
        for (int& i : best_i) i = 15 - i;
    }
    uint64_t w[2] = {};
    int pos = 0;
    auto put = [&](uint64_t v, int n) {
        for (int i = 0; i < n; ++i, ++pos) w[pos >> 6] |= (v >> i & 1) << (pos & 63);
    };
    put(1ull << 6, 7);
    for (int i = 0; i < 4; ++i) { put(uint64_t(best_q[0][i]), 7); put(uint64_t(best_q[1][i]), 7); }
    put(uint64_t(best_p[0]), 1);
    put(uint64_t(best_p[1]), 1);
    for (int k = 0; k < 16; ++k) put(uint64_t(best_i[k]), k ? 4 : 3);
    memcpy(out, w, 16);
}

inline void decode(Format f, const uint8_t* b, Block& o) { f == Format::BC1 ? bc1_decode(b, o) : bc7_decode(b, o); }
inline void encode(Format f, const Block& o, uint8_t* b) { f == Format::BC1 ? bc1_encode(o, b) : bc7_encode(o, b); }

// ------------------------------------------------------------------------------------------------
// helpers
// ------------------------------------------------------------------------------------------------
inline float to_linear(float c) { c *= 1.0f / 255.0f; return c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f); }
inline float to_srgb(float c) { c = std::clamp(c, 0.0f, 1.0f); return 255.0f * (c <= 0.0031308f ? c * 12.92f : 1.055f * std::pow(c, 1.0f / 2.4f) - 0.055f); }
inline float smoothstep(float a, float b, float x) { x = std::clamp((x - a) / (b - a), 0.0f, 1.0f); return x * x * (3 - 2 * x); }

using Plane = std::vector<float>;

// Mean over a (2 rx + 1) x (2 ry + 1) window, edges repeated.
inline void box(Pool& pool, const Plane& in, Plane& out, Plane& tmp, int w, int h, int rx, int ry) {
    tmp.resize(in.size());
    out.resize(in.size());
    pool.run(h, [&](int b, int e) {
        const float k = 1.0f / float(2 * rx + 1);
        for (int y = b; y < e; ++y) {
            const float* s = &in[size_t(y) * w];
            float* d = &tmp[size_t(y) * w];
            double sum = double(s[0]) * rx;
            for (int x = 0; x <= rx; ++x) sum += s[std::min(x, w - 1)];
            for (int x = 0; x < w; ++x) {
                d[x] = float(sum) * k;
                sum += double(s[std::min(x + rx + 1, w - 1)]) - s[std::max(x - rx, 0)];
            }
        }
    });
    pool.run((w + 63) / 64, [&](int b, int e) {
        const float k = 1.0f / float(2 * ry + 1);
        for (int c = b; c < e; ++c) {
            const int x0 = c * 64, n = std::min(64, w - x0);
            double sum[64];
            for (int i = 0; i < n; ++i) sum[i] = double(tmp[x0 + i]) * ry;
            for (int y = 0; y <= ry; ++y) { const float* s = &tmp[size_t(std::min(y, h - 1)) * w + x0]; for (int i = 0; i < n; ++i) sum[i] += s[i]; }
            for (int y = 0; y < h; ++y) {
                float* d = &out[size_t(y) * w + x0];
                const float *add = &tmp[size_t(std::min(y + ry + 1, h - 1)) * w + x0], *sub = &tmp[size_t(std::max(y - ry, 0)) * w + x0];
                for (int i = 0; i < n; ++i) { d[i] = float(sum[i]) * k; sum[i] += double(add[i]) - sub[i]; }
            }
        }
    });
}

// Edge-keeping blur (a guided filter with the picture as its own guide): differences well below `tolerance` are
// evened out, differences well above it stay as they are. This is what beauty filters do to skin.
struct Smoother {
    Pool& pool;
    int w, h;
    Plane tmp, mean, sq, var, a, b;
    void run(Plane& v, int rx, int ry, float tolerance) {
        const float eps = tolerance * tolerance;
        const size_t n = v.size();
        box(pool, v, mean, tmp, w, h, rx, ry);
        sq.resize(n);
        pool.run(h, [&](int y0, int y1) { for (size_t i = size_t(y0) * w; i < size_t(y1) * w; ++i) { const float d = v[i] - 128.0f; sq[i] = d * d; } });
        box(pool, sq, var, tmp, w, h, rx, ry);
        a.resize(n);
        b.resize(n);
        pool.run(h, [&](int y0, int y1) {
            for (size_t i = size_t(y0) * w; i < size_t(y1) * w; ++i) {
                const float m = mean[i] - 128.0f, vr = std::max(var[i] - m * m, 0.0f), k = vr / (vr + eps);
                a[i] = k;
                b[i] = mean[i] * (1 - k);
            }
        });
        box(pool, a, mean, tmp, w, h, rx, ry);
        box(pool, b, var, tmp, w, h, rx, ry);
        pool.run(h, [&](int y0, int y1) { for (size_t i = size_t(y0) * w; i < size_t(y1) * w; ++i) v[i] = mean[i] * v[i] + var[i]; });
    }
};

// ------------------------------------------------------------------------------------------------
// knee and elbow patches
// ------------------------------------------------------------------------------------------------
enum class Part { BodyFemale, BodyMale, Face, Other };   // Other: a body laid out differently, without known patches
enum Kind { Knee, Elbow };
struct Patch { float cx, cy, rx, ry; Kind kind; int limb; float soften; };   // ellipse in units
// soften: share of the fine lines taken out
inline constexpr Patch kPatches[2][4] = {
    {{179, 1472, 95, 130, Knee, 0, 0}, {421, 1635, 95, 130, Knee, 1, 0}, {750, 1570, 60, 135, Elbow, 2, 0}, {945, 1605, 55, 130, Elbow, 3, 0}},
    {{174, 1486, 90, 125, Knee, 0, 0}, {420, 1630, 90, 125, Knee, 1, 0}, {736, 1537, 55, 110, Elbow, 2, 0.55f}, {932, 1637, 55, 115, Elbow, 3, 0.55f}}};
// Rough outlines of the two legs and two arms: left and right edge every 100 units from y0 down.
struct Limb { float y0; float edge[7][2]; };
inline constexpr Limb kLimbs[4] = {
    {1172, {{66, 382}, {82, 356}, {100, 332}, {120, 318}, {142, 318}, {144, 322}, {162, 302}}},
    {1335, {{400, 542}, {384, 560}, {380, 556}, {358, 556}, {336, 570}, {318, 596}, {306, 622}}},
    {1270, {{552, 806}, {572, 792}, {594, 782}, {602, 780}, {602, 772}, {614, 750}, {626, 736}}},
    {1305, {{820, 930}, {808, 944}, {796, 966}, {796, 974}, {788, 978}, {764, 986}, {746, 1002}}}};

struct Settings {
    float knees = 0.6f, elbows = 1.0f, smooth = 0.5f, bright = 0.0f;   // 0..1
    float soften = 0.0f;                                               // of the bumps, 0..1
    bool face = true;                                                  // false: the face stays as it is, the body meets it at the neck
    float fade = 0.5f;                                                 // how far down from the neck the body meets it, of 220 mm
    float tone = 1.0f;                                                 // how much lighter the body is that this face sits on, see neck_tone
    bool operator==(const Settings&) const = default;
};

// How much of a change the body may show near its neck edge, where the head's own model and textures begin: 0 at the edge,
// 1 from `fade` of 220 mm on. The edge is the same for both genders; one unit there is about 1.35 mm wide and 0.8 mm high.
inline float neck(float x, float y, float fade) {
    static constexpr float kEdge[][2] = {{-4, 77}, {10, 76}, {21, 70}, {31, 60}, {41, 46}, {48, 29}, {53, 16},                        // nape, left half
                                         {299, 52}, {300, 141}, {310, 153}, {320, 163}, {330, 167}, {342, 169}, {354, 167}, {363, 163}, {373, 153}, {383, 141}, {384, 52},   // throat
                                         {630, 16}, {635, 29}, {642, 46}, {652, 60}, {662, 70}, {673, 76}, {687, 77}};               // nape, right half
    constexpr float kWide = 1.35f, kHigh = 0.8f;
    const float reach = 220 * fade;
    if (reach < 1 || y > 169 + reach / kHigh || x > 682) return 1;       // right of it are the hands
    float best = 1e30f;
    for (size_t i = 0; i + 1 < std::size(kEdge); ++i) {
        if (i == 6 || i == 17) continue;                                 // from one piece to the next
        const float *a = kEdge[i], *b = kEdge[i + 1];
        if (x >= a[0] && x < b[0] && y < a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])) return 0;   // above the edge: no skin
        const float dx = (b[0] - a[0]) * kWide, dy = (b[1] - a[1]) * kHigh, px = (x - a[0]) * kWide, py = (y - a[1]) * kHigh;
        const float k = std::clamp((px * dx + py * dy) / (dx * dx + dy * dy), 0.0f, 1.0f), ex = px - k * dx, ey = py - k * dy;
        best = std::min(best, ex * ex + ey * ey);
    }
    return smoothstep(0, 1, std::sqrt(best) / reach);
}

// ------------------------------------------------------------------------------------------------
// one texture
// ------------------------------------------------------------------------------------------------
struct Mip { int w, h; std::vector<uint8_t> blocks; };   // rows of 4x4 BC7 blocks (bumps: rows of RGBA texels) without padding

inline int mip_count(int w, int h) { int n = 1; while (std::min(w, h) >> n >= 4) ++n; return n; }

// How light the skin is at the front of the neck, where head and body meet (linear light, 0 if there is nothing). The heads of
// named characters are painted in their final colour while most bodies are grey and coloured by the game, so the same skin can
// be lighter in one texture than in the other. How much "Brightness" lifts a tone depends on the tone: heads go by their body's.
inline float neck_tone(Part part, Format format, int w, int h, const std::vector<uint8_t>& blocks) {
    const bool face = part == Part::Face;
    const float x0 = face ? 0.42f : 0.303f, x1 = face ? 0.58f : 0.365f, y0 = face ? 0.90f : 0.084f, y1 = face ? 0.96f : 0.0977f;
    const int bytes = block_bytes(format), bw = w / 4;
    double sum = 0;
    int count = 0;
    Block px;
    for (int by = int(y0 * float(h)) / 4; by < std::max(int(y1 * float(h)) / 4, int(y0 * float(h)) / 4 + 1); ++by)
        for (int bx = int(x0 * float(w)) / 4; bx < int(x1 * float(w)) / 4; ++bx) {
            decode(format, &blocks[(size_t(by) * bw + bx) * bytes], px);
            for (int k = 0; k < 16; ++k, ++count) sum += 0.2126 * to_linear(px.px[k][0]) + 0.7152 * to_linear(px.px[k][1]) + 0.0722 * to_linear(px.px[k][2]);
        }
    return count ? std::max(float(sum / count), 0.001f) : 0;
}
// The factor for Settings::tone. Tones that are nearly the same belong to a pair the game's artists matched already.
inline float tone_for(float body, float face) {
    const float r = body > 0 && face > 0 ? body / face : 1;
    return r > 0.85f && r < 1.18f ? 1.0f : std::clamp(std::round(r * 50) / 50, 0.25f, 4.0f);
}

class Texture {
public:
    Texture(Pool& pool, Part part, Format format, int w, int h, const std::vector<uint8_t>& blocks) : pool_(pool), part_(part), w_(w), h_(h) {
        ux_ = float(w_) / (part_ == Part::Face ? 512.0f : 1024.0f);
        uy_ = float(h_) / (part_ == Part::Face ? 1024.0f : 2048.0f);
        prepare(format, blocks);
    }
    int width() const { return w_; }
    int height() const { return h_; }

    // The finished texture with all its mips.
    std::vector<Mip> render(const Settings& s) const {
        int w = w_, h = h_;
        Plane px(size_t(w) * h * 4);
        pool_.run(h, [&](int y0, int y1) { for (int y = y0; y < y1; ++y) row(s, y, &px[size_t(y) * w_ * 4]); });
        std::vector<Mip> out;
        for (int m = 0, n = mip_count(w_, h_); m < n; ++m) {
            if (m) {   // half size: mean of 2x2
                const int nw = w / 2, nh = h / 2;
                Plane half(size_t(nw) * nh * 4);
                pool_.run(nh, [&](int y0, int y1) {
                    for (int y = y0; y < y1; ++y)
                        for (int x = 0; x < nw; ++x) {
                            const float *a = &px[(size_t(y) * 2 * w + 2 * x) * 4], *b = a + size_t(w) * 4;
                            for (int i = 0; i < 4; ++i) half[(size_t(y) * nw + x) * 4 + i] = 0.25f * (a[i] + a[i + 4] + b[i] + b[i + 4]);
                        }
                });
                px.swap(half);
                w = nw;
                h = nh;
            }
            const int bw = w / 4, bh = h / 4;
            Mip mip{w, h, std::vector<uint8_t>(size_t(bw) * bh * 16)};
            pool_.run(bh, [&](int b0, int b1) {
                Block b;
                for (int by = b0; by < b1; ++by)
                    for (int bx = 0; bx < bw; ++bx) {
                        for (int k = 0; k < 4; ++k) memcpy(b.px[k * 4], &px[(size_t(by * 4 + k) * w + bx * 4) * 4], 64);
                        bc7_encode(b, &mip.blocks[(size_t(by) * bw + bx) * 16]);
                    }
            });
            out.push_back(std::move(mip));
        }
        return out;
    }

private:
    static constexpr int kCell = 4;            // the patch colours are worked out on a grid of 4x4 units
    static constexpr float kScale = 64.0f;     // fixed point of the stored planes

    struct Grid { int x0, y0, w, h; std::vector<float> local, off; };   // linear light, 3 floats per cell

    void prepare(Format format, const std::vector<uint8_t>& blocks) {
        const size_t n = size_t(w_) * h_;
        const int bw = w_ / 4, bh = h_ / 4, bytes = block_bytes(format);
        alpha_.resize(n);
        Plane rgb[3];
        for (auto& p : rgb) p.resize(n);
        pool_.run(bh, [&](int b0, int b1) {
            Block px;
            for (int by = b0; by < b1; ++by)
                for (int bx = 0; bx < bw; ++bx) {
                    decode(format, &blocks[(size_t(by) * bw + bx) * bytes], px);
                    for (int k = 0; k < 16; ++k) {
                        const size_t at = size_t(by * 4 + k / 4) * w_ + bx * 4 + k % 4;
                        for (int i = 0; i < 3; ++i) rgb[i][at] = px.px[k][i];
                        alpha_[at] = uint8_t(px.px[k][3]);
                    }
                }
        });
        if (patched()) patches(rgb);
        image_.resize(n * 3);
        smooth_.assign(n * 3, 0);
        for (int i = 0; i < 3; ++i)
            pool_.run(h_, [&](int y0, int y1) { for (size_t t = size_t(y0) * w_; t < size_t(y1) * w_; ++t) image_[t * 3 + i] = int16_t(rgb[i][t] * kScale + 0.5f); });
        smoothing(rgb);
    }

    int rx(float units) const { return std::max(1, int(units * ux_ + 0.5f)); }
    int ry(float units) const { return std::max(1, int(units * uy_ + 0.5f)); }

    // What full smoothing would change. Brightness and colour are smoothed separately: first specks and pores, then
    // blotches; a part of the finest grain stays so the skin doesn't look like plastic.
    void smoothing(Plane* rgb) {
        if (uy_ < 0.24f) return;   // the tiny far-away sizes have no detail to smooth
        const size_t n = size_t(w_) * h_;
        Plane y(n), cr(n), cb(n), grain, tmp;
        pool_.run(h_, [&](int y0, int y1) {
            for (size_t t = size_t(y0) * w_; t < size_t(y1) * w_; ++t) {
                y[t] = 0.299f * rgb[0][t] + 0.587f * rgb[1][t] + 0.114f * rgb[2][t];
                cr[t] = rgb[0][t] - y[t] + 128.0f;
                cb[t] = rgb[2][t] - y[t] + 128.0f;
            }
        });
        box(pool_, y, grain, tmp, w_, h_, rx(1.5f), ry(1.5f));
        pool_.run(h_, [&](int y0, int y1) { for (size_t t = size_t(y0) * w_; t < size_t(y1) * w_; ++t) grain[t] = std::clamp(y[t] - grain[t], -kGrainMax, kGrainMax) * kGrainKept; });
        const bool face = part_ == Part::Face;
        Smoother f{pool_, w_, h_};
        f.run(y, rx(4), ry(4), face ? 8.0f : 11.0f);
        f.run(y, rx(face ? 10.0f : 14.0f), ry(face ? 10.0f : 14.0f), face ? 5.0f : 6.0f);
        for (Plane* c : {&cr, &cb}) {
            f.run(*c, rx(5), ry(5), face ? 8.0f : 14.0f);
            f.run(*c, rx(face ? 14.0f : 24.0f), ry(face ? 14.0f : 24.0f), face ? 5.0f : 9.0f);
        }
        pool_.run(h_, [&](int y0, int y1) {
            for (size_t t = size_t(y0) * w_; t < size_t(y1) * w_; ++t) {
                const float l = y[t] + grain[t], r = cr[t] - 128.0f, b = cb[t] - 128.0f, g = -(0.299f * r + 0.114f * b) / 0.587f;
                const float v[3] = {l + r, l + g, l + b};
                for (int i = 0; i < 3; ++i) smooth_[t * 3 + i] = int16_t(std::lround(std::clamp(v[i] - rgb[i][t], -255.0f, 255.0f) * kScale));
            }
        });
    }

    static float radius(const Patch& p, float x, float y) {    // 0 in the middle, 1 on the ellipse
        const float a = (x - p.cx) / p.rx, b = (y - p.cy) / p.ry;
        return std::sqrt(a * a + b * b);
    }
    static float ellipse(const Patch& p, float x, float y) { return smoothstep(0, 1, (1 - radius(p, x, y)) / 0.45f); }   // 1 in the middle, fading to 0 over the outer 45 %
    static bool on_limb(const Limb& l, float x, float y) {
        const float t = (y - l.y0) / 100.0f;
        if (t < 0 || t > 6) return false;
        const int i = std::min(int(t), 5);
        const float f = t - float(i);
        return x >= l.edge[i][0] * (1 - f) + l.edge[i + 1][0] * f && x <= l.edge[i][1] * (1 - f) + l.edge[i + 1][1] * f;
    }

    // Per patch: the skin's local tone, and how far it is from the tone of the skin around the patch.
    void patches(const Plane* rgb) {
        for (int p = 0; p < 4; ++p) {
            const Patch& pt = kPatches[part_ == Part::BodyMale][p];
            const Limb& limb = kLimbs[pt.limb];
            Grid& g = grids_[p];
            constexpr float kReach = 140;
            g.x0 = std::max(0, int((pt.cx - pt.rx - kReach) / kCell));
            g.y0 = std::max(0, int((pt.cy - pt.ry - kReach) / kCell));
            g.w = std::min(256, int((pt.cx + pt.rx + kReach) / kCell) + 1) - g.x0;
            g.h = std::min(512, int((pt.cy + pt.ry + kReach) / kCell) + 1) - g.y0;
            const size_t n = size_t(g.w) * g.h;
            std::vector<double> cell(n * 3), in(n), dist(n), held(n), away(n * 3);
            pool_.run(g.h, [&](int b, int e) {
                for (int y = b; y < e; ++y)
                    for (int x = 0; x < g.w; ++x) {
                        const float cx = float((g.x0 + x) * kCell), cy = float((g.y0 + y) * kCell);
                        const int xa = std::min(int(cx * ux_), w_ - 1), xb = std::clamp(int((cx + kCell) * ux_), xa + 1, w_),
                                  ya = std::min(int(cy * uy_), h_ - 1), yb = std::clamp(int((cy + kCell) * uy_), ya + 1, h_);
                        const size_t at = size_t(y) * g.w + x;
                        for (int i = 0; i < 3; ++i) {
                            double sum = 0;
                            for (int yy = ya; yy < yb; ++yy) for (int xx = xa; xx < xb; ++xx) sum += to_linear(rgb[i][size_t(yy) * w_ + xx]);
                            cell[at * 3 + i] = sum / (double(xb - xa) * (yb - ya));
                        }
                        in[at] = on_limb(limb, cx + kCell * 0.5f, cy + kCell * 0.5f) ? 1 : 0;
                        dist[at] = radius(pt, cx + kCell * 0.5f, cy + kCell * 0.5f);
                    }
            });
            const std::vector<double> ones(n, 1.0);
            auto local = blur(blur(cell, in, g.w, g.h, 4), ones, g.w, g.h, 4);
            // Where the limb's piece of the texture ends the tone is held: the other side of that seam doesn't change.
            for (int y = 0; y < g.h; ++y)
                for (int x = 0; x < g.w; ++x) {
                    const size_t at = size_t(y) * g.w + x;
                    held[at] = in[at] && (!x || !y || x == g.w - 1 || y == g.h - 1 || !in[at - 1] || !in[at + 1] || !in[at - g.w] || !in[at + g.w]) ? 1 : 0;
                }
            // The tone the patch should have: a smooth sheet stretched over it from the skin around it, so the result meets
            // its surroundings everywhere. The dark skin fades out slowly, so any one edge would show as a line where it
            // stops: the mean of several sheets, each wider than the last, has no such edge.
            std::mutex add;
            pool_.run(kSheets, [&](int b, int e) {
                for (int sheet = b; sheet < e; ++sheet) {
                    const double edge = 1 + (kWidest - 1) * sheet / (kSheets - 1);
                    std::vector<double> around(n);
                    for (size_t i = 0; i < n; ++i) around[i] = in[i] && dist[i] >= edge ? 1 : 0;
                    std::vector<double> tone = blur(cell, around, g.w, g.h, int(kReach) / kCell);
                    for (size_t i = 0; i < n; ++i) if (held[i]) around[i] = 1;
                    for (size_t i = 0; i < n; ++i) if (around[i]) for (int c = 0; c < 3; ++c) tone[i * 3 + c] = local[i * 3 + c];
                    for (int it = 0; it < 240; ++it)
                        for (int y = 1; y < g.h - 1; ++y)
                            for (int x = 1; x < g.w - 1; ++x) {
                                const size_t at = size_t(y) * g.w + x;
                                if (!in[at] || around[at]) continue;
                                double sum[3] = {}, k = 0;
                                for (size_t q : {at - 1, at + 1, at - g.w, at + g.w}) if (in[q]) { k += 1; for (int c = 0; c < 3; ++c) sum[c] += tone[q * 3 + c]; }
                                if (k > 0) for (int c = 0; c < 3; ++c) tone[at * 3 + c] += 1.85 * (sum[c] / k - tone[at * 3 + c]);
                            }
                    std::lock_guard l(add);
                    for (size_t i = 0; i < n; ++i) if (in[i]) for (int c = 0; c < 3; ++c) away[i * 3 + c] += (tone[i * 3 + c] - local[i * 3 + c]) / kSheets;
                }
            });
            g.local.resize(n * 3);
            g.off.resize(n * 3);
            for (size_t i = 0; i < n * 3; ++i) {
                g.local[i] = float(local[i]);
                g.off[i] = float(std::clamp(away[i], -0.5, 0.5));
            }
        }
    }

    // Weighted box mean of 3 channels on a small grid.
    static std::vector<double> blur(const std::vector<double>& v, const std::vector<double>& weight, int w, int h, int r) {
        std::vector<double> sum(size_t(w + 1) * (h + 1) * 4), out(v.size());
        for (int y = 0; y < h; ++y)
            for (int x = 0; x < w; ++x) {
                const size_t at = size_t(y) * w + x;
                for (int c = 0; c < 4; ++c) {
                    auto S = [&](int yy, int xx) -> double& { return sum[(size_t(yy) * (w + 1) + xx) * 4 + c]; };
                    S(y + 1, x + 1) = (c < 3 ? v[at * 3 + c] : 1.0) * weight[at] + S(y, x + 1) + S(y + 1, x) - S(y, x);
                }
            }
        for (int y = 0; y < h; ++y)
            for (int x = 0; x < w; ++x) {
                const int xa = std::max(0, x - r), xb = std::min(w, x + r + 1), ya = std::max(0, y - r), yb = std::min(h, y + r + 1);
                double t[4];
                for (int c = 0; c < 4; ++c) {
                    auto S = [&](int yy, int xx) { return sum[(size_t(yy) * (w + 1) + xx) * 4 + c]; };
                    t[c] = S(yb, xb) - S(ya, xb) - S(yb, xa) + S(ya, xa);
                }
                const size_t at = size_t(y) * w + x;
                for (int c = 0; c < 3; ++c) out[at * 3 + c] = t[3] > 0.5 ? t[c] / t[3] : v[at * 3 + c];
            }
        return out;
    }

    static void sample(const Grid& g, const std::vector<float>& v, float x, float y, float* out) {
        const float fx = std::clamp(x / kCell - 0.5f - float(g.x0), 0.0f, float(g.w - 1)), fy = std::clamp(y / kCell - 0.5f - float(g.y0), 0.0f, float(g.h - 1));
        const int xi = std::min(int(fx), g.w - 2), yi = std::min(int(fy), g.h - 2);
        const float a = fx - float(xi), b = fy - float(yi);
        const float *p = &v[(size_t(yi) * g.w + xi) * 3], *q = p + size_t(g.w) * 3;
        for (int i = 0; i < 3; ++i) out[i] = (p[i] * (1 - a) + p[i + 3] * a) * (1 - b) + (q[i] * (1 - a) + q[i + 3] * a) * b;
    }

    void row(const Settings& s, int y, float* out) const {
        const float uy = (float(y) + 0.5f) / uy_;
        for (int x = 0; x < w_; ++x) {
            const size_t at = (size_t(y) * w_ + x) * 3;
            const float ux = (float(x) + 0.5f) / ux_;
            const float near_face = s.face || part_ == Part::Face ? 1.0f : neck(ux, uy, s.fade), smooth = s.smooth * near_face, bright = s.bright * near_face;
            float c[3];
            for (int i = 0; i < 3; ++i) c[i] = (float(image_[at + i]) + smooth * float(smooth_[at + i])) * (1.0f / kScale);
            bool linear = false;
            float l[3];
            if (patched())
                for (int p = 0; p < 4; ++p) {
                    const Patch& pt = kPatches[part_ == Part::BodyMale][p];
                    const float k = pt.kind == Knee ? s.knees : s.elbows;
                    if (k <= 0 || std::fabs(ux - pt.cx) >= pt.rx * kWidest || std::fabs(uy - pt.cy) >= pt.ry * kWidest) continue;
                    const float r = radius(pt, ux, uy), m = ellipse(pt, ux, uy) * k, t = smoothstep(0, 0.1f, kWidest - r) * k;
                    if (t <= 0) continue;
                    float local[3], off[3], d[3];
                    sample(grids_[p], grids_[p].local, ux, uy, local);
                    sample(grids_[p], grids_[p].off, ux, uy, off);
                    for (int i = 0; i < 3; ++i) { l[i] = to_linear(c[i]); d[i] = l[i] - local[i]; }
                    const float lum = 0.2126f * d[0] + 0.7152f * d[1] + 0.0722f * d[2];
                    // up to the tone around it; the light and dark of the grain stays, most of its colour cast goes
                    for (int i = 0; i < 3; ++i) l[i] += t * off[i] - m * (0.6f * (d[i] - lum) + pt.soften * lum);
                    linear = true;
                }
            if (bright > 0) {
                if (!linear) for (int i = 0; i < 3; ++i) l[i] = to_linear(c[i]);
                const float lum = (0.2126f * l[0] + 0.7152f * l[1] + 0.0722f * l[2]) * s.tone;
                // skin tones get lighter, dark lines (lips, lashes, nostrils) stay, nothing goes past white
                const float gain = 1 + bright * 0.75f * smoothstep(0.03f, 0.22f, lum) * std::max(0.0f, 1 - lum);
                for (float& v : l) v *= gain;
                linear = true;
            }
            if (linear) for (int i = 0; i < 3; ++i) c[i] = to_srgb(l[i]);
            for (int i = 0; i < 3; ++i) out[x * 4 + i] = std::clamp(c[i], 0.0f, 255.0f);
            out[x * 4 + 3] = float(alpha_[at / 3]);
        }
    }

    bool patched() const { return part_ == Part::BodyFemale || part_ == Part::BodyMale; }
    static constexpr int kSheets = 4;
    static constexpr float kWidest = 1.6f;   // of the ellipse
    static constexpr float kGrainKept = 0.45f, kGrainMax = 8.0f;
    Pool& pool_;
    Part part_;
    int w_, h_;
    float ux_ = 1, uy_ = 1;
    std::vector<int16_t> image_, smooth_;   // the skin, and what full smoothing changes
    std::vector<uint8_t> alpha_;
    Grid grids_[4];
};

// ------------------------------------------------------------------------------------------------
// the body's bump texture: which way the surface leans, in two channels (the others hold roughness and shading)
// ------------------------------------------------------------------------------------------------
enum class Lean { AlphaGreen, RedGreen };   // the two channels: base texture (NRRO), muscle texture (NRM)

class Bumps {
public:
    Bumps(Pool& pool, Lean lean, Format format, int w, int h, const std::vector<uint8_t>& blocks) : pool_(pool), x_(lean == Lean::AlphaGreen ? 3 : 0), w_(w), h_(h) {
        const size_t n = size_t(w) * h;
        const int bw = w / 4, bh = h / 4, bytes = block_bytes(format);
        image_.resize(n * 4);
        Plane lean_x(n), lean_y(n), tmp;
        pool_.run(bh, [&](int b0, int b1) {
            Block px;
            for (int by = b0; by < b1; ++by)
                for (int bx = 0; bx < bw; ++bx) {
                    decode(format, &blocks[(size_t(by) * bw + bx) * bytes], px);
                    for (int k = 0; k < 16; ++k) {
                        const size_t at = size_t(by * 4 + k / 4) * w_ + bx * 4 + k % 4;
                        for (int i = 0; i < 4; ++i) image_[at * 4 + i] = uint8_t(px.px[k][i] + 0.5f);
                        lean_x[at] = px.px[k][x_];
                        lean_y[at] = px.px[k][1];
                    }
                }
        });
        // The waves of muscles, tendons and folds without the pores, which are finer than about 3 mm.
        const int rx = std::max(1, int(1.5f * float(w) / 1024 + 0.5f)), ry = std::max(1, int(3.0f * float(h) / 2048 + 0.5f));
        waves_.resize(n * 2);
        for (int c = 0; c < 2; ++c) {
            Plane &v = c ? lean_y : lean_x, a, b;
            box(pool_, v, a, tmp, w_, h_, rx, ry);
            box(pool_, a, b, tmp, w_, h_, rx, ry);
            pool_.run(h_, [&](int y0, int y1) { for (size_t t = size_t(y0) * w_; t < size_t(y1) * w_; ++t) waves_[t * 2 + c] = int16_t(std::lround((b[t] - kFlat) * kScale)); });
        }
    }

    // The finished texture with all its mips, 4 bytes per texel: kept exact, and quick enough to follow a slider.
    std::vector<Mip> render(float soften, float fade) const {
        std::vector<Mip> out;
        for (int m = 0, n = mip_count(w_, h_), w = w_, h = h_; m < n; ++m, w /= 2, h /= 2) {
            Mip mip{w, h, std::vector<uint8_t>(size_t(w) * h * 4)};
            pool_.run(h, [&](int y0, int y1) {
                for (int y = y0; y < y1; ++y) {
                    uint8_t* to = &mip.blocks[size_t(y) * w * 4];
                    if (!m) { row(soften, fade, y, to); continue; }
                    const uint8_t *a = &out.back().blocks[size_t(y) * 2 * w * 2 * 4], *b = a + size_t(w) * 8;
                    for (int x = 0; x < w; ++x, a += 8, b += 8)
                        for (int i = 0; i < 4; ++i) to[x * 4 + i] = uint8_t((a[i] + a[i + 4] + b[i] + b[i + 4] + 2) >> 2);
                }
            });
            out.push_back(std::move(mip));
        }
        return out;
    }

private:
    void row(float soften, float fade, int y, uint8_t* out) const {
        const float uy = (float(y) + 0.5f) * 2048 / float(h_);
        memcpy(out, &image_[size_t(y) * w_ * 4], size_t(w_) * 4);
        for (int x = 0; x < w_; ++x) {
            const float k = soften * neck((float(x) + 0.5f) * 1024 / float(w_), uy, fade);
            for (int c = 0; c < 2; ++c) {
                uint8_t& v = out[x * 4 + (c ? 1 : x_)];
                const float wave = float(waves_[(size_t(y) * w_ + x) * 2 + c]) * (1.0f / kScale), pore = float(v) - kFlat - wave;
                v = uint8_t(std::clamp(float(v) - k * (wave + kPoresTaken * pore) + 0.5f, 0.0f, 255.0f));
            }
        }
    }
    static constexpr float kFlat = 127.5f, kScale = 128.0f;
    static constexpr float kPoresTaken = 0.35f;   // the pores stay, a little softer
    Pool& pool_;
    int x_, w_, h_;
    std::vector<uint8_t> image_;
    std::vector<int16_t> waves_;
};

} // namespace skin
