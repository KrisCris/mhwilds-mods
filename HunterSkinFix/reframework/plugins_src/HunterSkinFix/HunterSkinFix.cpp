// Hunter Skin Fix 2.0.1 - REFramework plugin for Monster Hunter Wilds.
// Author: _connlost
//
// Evens out the dark knee and elbow patches of the hunter's skin and can smooth and brighten it and soften the body's
// bumps, live, with sliders in REFramework's menu. Only the player's own hunter changes:
//   1. the skin texture the game shows is read back once from the graphics card (nothing is bundled or stored),
//   2. a corrected copy goes into a texture of our own,
//   3. one of the game's unused developer textures is pointed at that copy, and the game's own setMaterialTexture puts it
//      on the hunter's meshes. The game makes a private material for a mesh there, so nobody else is touched.
// The game's own textures are never written to. "Enabled" off puts the original textures back at once.
// Settings and log: reframework/data/HunterSkinFix/.

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <d3d12.h>
#include <wrl/client.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <condition_variable>
#include <vector>

#include "reframework/API.hpp"
#include "skin.h"

using Microsoft::WRL::ComPtr;
using reframework::API;
namespace fs = std::filesystem;

namespace {

constexpr const char* kName = "HunterSkinFix";
constexpr const char* kVersion = "2.0.1";

const REFrameworkPluginInitializeParam* g_param = nullptr;
fs::path g_dir;

// ------------------------------------------------------------------------------------------------
// log
// ------------------------------------------------------------------------------------------------
FILE* g_log = nullptr;
std::mutex g_log_mutex;
LARGE_INTEGER g_qpf{}, g_t0{};

double now_s() {
    LARGE_INTEGER t;
    QueryPerformanceCounter(&t);
    return double(t.QuadPart - g_t0.QuadPart) / double(g_qpf.QuadPart);
}

void logline(const char* fmt, ...) {
    std::lock_guard l(g_log_mutex);
    static int lines = 0;
    if (!g_log || ++lines > 3000) return;
    fprintf(g_log, "%8.1fs  ", now_s());
    va_list a;
    va_start(a, fmt);
    vfprintf(g_log, fmt, a);
    va_end(a);
    fputc('\n', g_log);
    fflush(g_log);
}

// ------------------------------------------------------------------------------------------------
// careful memory reads
// ------------------------------------------------------------------------------------------------
struct Range {
    uintptr_t lo = 0, hi = 0;
    bool has(uintptr_t p) const { return p >= lo && p < hi; }
};
Range g_game;

Range image_range(HMODULE m) {
    if (!m) return {};
    auto base = (uintptr_t)m;
    auto nt = (const IMAGE_NT_HEADERS*)(base + ((const IMAGE_DOS_HEADER*)base)->e_lfanew);
    return {base, base + nt->OptionalHeader.SizeOfImage};
}

bool copy_guarded(void* out, uintptr_t p, size_t n) {
    __try {
        memcpy(out, (const void*)p, n);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

// Reads only committed, readable memory; guard pages are never touched.
bool read_mem(void* out, uintptr_t p, size_t n) {
    if (p < 0x10000) return false;
    size_t got = 0;
    while (got < n) {
        MEMORY_BASIC_INFORMATION mi{};
        if (!VirtualQuery((const void*)(p + got), &mi, sizeof(mi)) || mi.State != MEM_COMMIT) return false;
        constexpr DWORD kRead = PAGE_READONLY | PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READ | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
        if (!(mi.Protect & kRead) || (mi.Protect & (PAGE_GUARD | PAGE_NOACCESS))) return false;
        got = (uintptr_t)mi.BaseAddress + mi.RegionSize - p;
    }
    return copy_guarded(out, p, n);
}

bool pointer_like(uint64_t v) { return v >= 0x10000 && v < 0x7FFFFFFF0000ull && (v & 7) == 0; }
uintptr_t read_ptr(uintptr_t p) { uint64_t v = 0; return read_mem(&v, p, 8) && pointer_like(v) ? (uintptr_t)v : 0; }
template <class T> T read_as(uintptr_t p, T fallback) { T v{}; return read_mem(&v, p, sizeof(v)) ? v : fallback; }
bool game_object(uintptr_t p) { return p && g_game.has(read_as<uint64_t>(p, 0)); }   // its first 8 bytes point into the game's exe

// ------------------------------------------------------------------------------------------------
// the game's texture objects
// ------------------------------------------------------------------------------------------------
namespace off {
constexpr uintptr_t kHolderResource = 0x10;                                      // managed holder -> resource
constexpr uintptr_t kResourceTexture = 0x70, kResourceView = 0x78;               // resource -> texture, its view
constexpr uintptr_t kTextureContainer = 0xF0, kContainerD3D = 0x20;              // texture -> container -> ID3D12Resource
constexpr uintptr_t kTextureStates = 0x100, kTextureStateCount = 0x108, kTextureRemapped = 0x158, kTextureStreamed = 0x1A8;
constexpr uintptr_t kArrayCount = 0x1C, kArrayData = 0x20;                       // managed array
constexpr uintptr_t kVisualMaker = 0x100, kMakerParts = 0x40;                    // menu hunter's visual controller -> maker -> its parts
constexpr uintptr_t kMeshMaterials = 0x368, kMaterialTextures = 0x58;            // mesh -> its materials -> {.., resource} per slot
constexpr uintptr_t kViewKind = 0x30, kViewTexture = 0x38, kViewCpu = 0x48, kViewShader = 0x50, kViewSource = 0x58;
}

struct Seen { uintptr_t texture = 0; ID3D12Resource* d3d = nullptr; };           // where a skin's pixels are right now

// The Direct3D texture of a game texture object, only if it is in its normal resting state (readable, no state tracking).
ID3D12Resource* d3d_of(uintptr_t texture) {
    if (!game_object(texture)) return nullptr;
    if (read_as<uint64_t>(texture + off::kTextureStates, 1) || read_as<uint32_t>(texture + off::kTextureStateCount, 1) ||
        read_as<uint8_t>(texture + off::kTextureRemapped, 1)) return nullptr;
    const auto container = read_ptr(texture + off::kTextureContainer);
    return container ? (ID3D12Resource*)read_ptr(container + off::kContainerD3D) : nullptr;
}

// The big, streamed version if there is one, else the small one that is always loaded.
Seen find_pixels(uintptr_t resource) {
    const auto base = read_ptr(resource + off::kResourceTexture);
    if (!game_object(base)) return {};
    if (const auto big = read_ptr(base + off::kTextureStreamed)) if (auto d = d3d_of(big)) return {big, d};
    if (auto d = d3d_of(base)) return {base, d};
    return {};
}

bool describe_d3d(ID3D12Resource* p, D3D12_RESOURCE_DESC* out, ID3D12Resource** ref) {   // takes a reference if it is a texture
    __try {
        ID3D12Resource* r = nullptr;
        if (FAILED(((IUnknown*)p)->QueryInterface(__uuidof(ID3D12Resource), (void**)&r)) || !r) return false;
        *out = r->GetDesc();
        if (out->Dimension != D3D12_RESOURCE_DIMENSION_TEXTURE2D || out->SampleDesc.Count != 1 || out->DepthOrArraySize != 1) { r->Release(); return false; }
        *ref = r;
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

std::optional<skin::Format> format_of(DXGI_FORMAT f) {
    if (f >= DXGI_FORMAT_BC1_TYPELESS && f <= DXGI_FORMAT_BC1_UNORM_SRGB) return skin::Format::BC1;
    if (f >= DXGI_FORMAT_BC7_TYPELESS && f <= DXGI_FORMAT_BC7_UNORM_SRGB) return skin::Format::BC7;
    return {};
}

// ------------------------------------------------------------------------------------------------
// settings
// ------------------------------------------------------------------------------------------------
enum class Kind { Body, Face, Bumps, Muscles };   // the hunter's textures we know: two of colours, two of bumps

struct Options {
    bool enabled = true, face = true;
    int knees = 60, elbows = 100, smoothing = 50, brightness = 0, bumps = 0, fade = 50;   // percent
    bool wants(Kind k) const { return k == Kind::Body || (k == Kind::Face ? face : bumps > 0); }
    bool fades() const { return bumps > 0 || (!face && (smoothing > 0 || brightness > 0)); }   // whether "Neck fade" has anything to do
    bool operator==(const Options&) const = default;
};
std::mutex g_options_mutex;
Options g_options;
Options options() { std::lock_guard l(g_options_mutex); return g_options; }
// What matters for one kind of texture: moving a slider works out only the textures it changes.
skin::Settings look_of(const Options& o, Kind k) {
    const float fade = o.fade / 100.0f;
    if (k == Kind::Body) return {o.knees / 100.0f, o.elbows / 100.0f, o.smoothing / 100.0f, o.brightness / 100.0f, 0, o.face, o.face ? 0 : fade};
    if (k == Kind::Face) return {0, 0, o.smoothing / 100.0f, o.brightness / 100.0f, 0, true, 0};
    return {0, 0, 0, 0, o.bumps / 100.0f, true, fade};
}

// Saved in settings.json. 2.0.0 and earlier used settings.txt ("knees = 60"), which is taken over once.
struct Setting { const char* name; const char* old_name; bool Options::* flag; int Options::* percent; };
constexpr Setting kSettings[] = {
    {"Enabled", "enabled", &Options::enabled, nullptr},     {"IncludeFace", "face", &Options::face, nullptr},
    {"Knees", "knees", nullptr, &Options::knees},           {"Elbows", "elbows", nullptr, &Options::elbows},
    {"Smoothing", "smoothing", nullptr, &Options::smoothing}, {"Brightness", "brightness", nullptr, &Options::brightness},
    {"SoftenBumps", "bumps", nullptr, &Options::bumps},     {"NeckFade", "fade", nullptr, &Options::fade},
};

std::string read_text(const fs::path& p) {
    std::ifstream f(p, std::ios::binary);
    return {std::istreambuf_iterator<char>(f), {}};
}

// Finds `"Name": value`. A setting that is missing or can't be read keeps its default.
Options from_json(const std::string& text) {
    Options o;
    auto skip = [&](size_t i) { while (i < text.size() && strchr(" \t\r\n", text[i])) ++i; return i; };
    for (const auto& s : kSettings) {
        const std::string key = '"' + std::string(s.name) + '"';
        size_t i = text.find(key);
        if (i == text.npos || (i = skip(i + key.size())) >= text.size() || text[i] != ':') continue;
        const char* at = text.c_str() + skip(i + 1);
        char* end = nullptr;
        double v = 0;
        if (!strncmp(at, "true", 4)) v = 1;
        else if (strncmp(at, "false", 5)) { v = strtod(at, &end); if (end == at || !std::isfinite(v)) continue; }
        else if (s.percent) continue;
        if (s.flag) o.*s.flag = v != 0;
        else if (end) o.*s.percent = (int)std::lround(std::clamp(v, 0.0, 100.0));
    }
    return o;
}

Options from_old_text(const std::string& text) {
    Options o;
    std::istringstream lines(text);
    for (std::string line; std::getline(lines, line);) {
        char key[32]{};
        int v = 0;
        if (sscanf_s(line.c_str(), " %31[a-z] = %d", key, (unsigned)sizeof(key), &v) != 2) continue;
        for (const auto& s : kSettings) if (!strcmp(key, s.old_name)) { if (s.flag) o.*s.flag = v != 0; else o.*s.percent = std::clamp(v, 0, 100); }
    }
    return o;
}

bool save_options(const Options& o) {
    const auto file = g_dir / L"settings.json", temp = g_dir / L"settings.tmp";
    {
        std::ofstream f(temp, std::ios::trunc);
        const char* before = "{\n";
        for (const auto& s : kSettings) {
            f << before << "    \"" << s.name << "\": ";
            if (s.flag) f << (o.*s.flag ? "true" : "false"); else f << o.*s.percent;
            before = ",\n";
        }
        f << "\n}\n";
        f.close();
        if (!f) return false;
    }
    return MoveFileExW(temp.c_str(), file.c_str(), MOVEFILE_REPLACE_EXISTING) != 0;
}

void load_options() {
    std::error_code ec;
    const auto file = g_dir / L"settings.json", old = g_dir / L"settings.txt";
    if (fs::exists(file, ec)) g_options = from_json(read_text(file));
    else if (fs::exists(old, ec)) {
        g_options = from_old_text(read_text(old));
        if (save_options(g_options)) fs::remove(old, ec);
        logline("SETTINGS taken over from settings.txt");
    }
}

// ------------------------------------------------------------------------------------------------
// one skin texture of the hunter and our copy of it
// ------------------------------------------------------------------------------------------------
struct Pixels { int w = 0, h = 0; skin::Format format{}; std::vector<uint8_t> blocks; };

struct ReadBack {            // game texture -> memory
    ComPtr<ID3D12Resource> from, buffer;
    uintptr_t resource = 0;  // the game resource and texture it came from, checked again right before copying
    Seen seen;
    D3D12_RESOURCE_DESC desc{};
    D3D12_PLACED_SUBRESOURCE_FOOTPRINT place{};
    UINT rows = 0;
    UINT64 row_bytes = 0, bytes = 0, fence = 0;
    bool sent = false;
};
struct Upload {              // memory -> our texture
    ComPtr<ID3D12Resource> buffer;
    std::vector<D3D12_PLACED_SUBRESOURCE_FOOTPRINT> places;
    UINT64 fence = 0;
    bool sent = false;
};

struct Slot {
    int index = 0;
    // game thread
    std::string source;                         // path of the game's skin texture this copy is made from
    bool dead = false;                          // the developer texture can't be used
    API::ManagedObject* original = nullptr;     // the game's holder of it (we keep a reference)
    uintptr_t resource = 0;
    API::ManagedObject* ours = nullptr;         // holder of the developer texture that shows our copy
    Seen candidate;
    double candidate_since = 0, first_seen = 0, last_used = 0;
    std::string stuck;                          // why it can't be read yet, as last logged
    double last_shown = -10;                    // when a mesh of the hunter last had our copy
    bool pointed = false;                       // the developer texture shows our copy
    // shared, under g_mutex
    int width = 0;                              // size of the version we have read, 0 = none
    std::unique_ptr<ReadBack> read;
    std::shared_ptr<Pixels> pixels;             // read, waiting for the worker
    std::unique_ptr<Upload> upload;
    ComPtr<ID3D12Resource> texture, old;        // our copy, and the smaller one the developer texture still shows
    bool fresh = false;                         // created, never written yet
    bool ready = false;                         // our copy has pixels
    uint32_t generation = 0;                    // counts reuse of the slot, so late work for the old skin is dropped
};

// Developer textures of the game's material editor. They ship with the game but nothing in it shows them.
constexpr const char* kCarriers[] = {
    "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_A_ALB.tex", "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_B_ALB.tex",
    "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_A_NRM.tex", "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_B_NRM.tex",
    "systems/develop/colorchecker_Before_Nov2014.tex",
    "systems/rendering/MaterialEditor/st0000/sm00024_VfxLookTable_ALB.tex", "systems/rendering/MaterialEditor/st0000/sm00024_VfxLookTable_MET.tex",
    "Art/Light/Light_Assets/Texture/LightChecker/LC_ColorChart_01.tex"};
constexpr int kSlots = int(std::size(kCarriers));

std::mutex g_mutex;
std::array<Slot, kSlots> g_slots;
std::condition_variable g_wake;                 // for the worker
std::atomic<bool> g_failed{false};
std::string g_failure;                          // under g_mutex
std::atomic<bool> g_have_hunter{false}, g_shown{false};

void fail(const char* why) {
    std::lock_guard l(g_mutex);
    if (g_failed) return;
    g_failure = why;
    g_failed = true;
    logline("STOP %s", why);
    g_param->functions->log_error("[%s] stopped: %s", kName, why);
}

std::optional<Kind> kind_of(const std::string& path) {   // nothing if it isn't one of the hunter's textures
    std::string l = path;
    std::transform(l.begin(), l.end(), l.begin(), [](unsigned char c) { return char(tolower(c)); });
    auto has = [&](const char* s) { return l.find(s) != std::string::npos; };
    if (has("_body_base_albd.tex")) return Kind::Body;
    if (has("_body_base_nrro.tex")) return Kind::Bumps;
    if (has("_body_blend_nrm.tex")) return Kind::Muscles;
    if (has("/faceskin/") && has("_face_blend_") && has("_albd.tex")) return Kind::Face;
    return {};
}
skin::Part part_of(const std::string& path) {
    if (kind_of(path) == Kind::Face) return skin::Part::Face;
    return path.find("m_body_base") != std::string::npos ? skin::Part::BodyMale : skin::Part::BodyFemale;
}

// ------------------------------------------------------------------------------------------------
// Direct3D: runs in REFramework's present callback, on the game's own queue
// ------------------------------------------------------------------------------------------------
struct Gpu {
    ComPtr<ID3D12Device> device;
    ComPtr<ID3D12CommandQueue> queue;
    ComPtr<ID3D12Fence> fence;
    ComPtr<ID3D12GraphicsCommandList> list;
    struct Allocator { ComPtr<ID3D12CommandAllocator> a; UINT64 fence = 0; };
    std::array<Allocator, 6> allocators;
    UINT64 last = 0;
    std::vector<std::pair<double, ComPtr<ID3D12Resource>>> trash;   // released after this time
} g_gpu;
std::atomic<bool> g_gpu_ready{false};
constexpr auto kShown = D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE | D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE;

bool gpu_start(ID3D12Device* device, ID3D12CommandQueue* queue) {
    if (queue->GetDesc().Type != D3D12_COMMAND_LIST_TYPE_DIRECT) return false;
    if (FAILED(device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&g_gpu.fence)))) return false;
    for (auto& a : g_gpu.allocators) if (FAILED(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&a.a)))) return false;
    if (FAILED(device->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, g_gpu.allocators[0].a.Get(), nullptr, IID_PPV_ARGS(&g_gpu.list)))) return false;
    g_gpu.list->Close();
    g_gpu.device = device;
    g_gpu.queue = queue;
    return true;
}

ComPtr<ID3D12Resource> make_buffer(UINT64 bytes, D3D12_HEAP_TYPE type) {
    D3D12_HEAP_PROPERTIES hp{type};
    D3D12_RESOURCE_DESC d{};
    d.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
    d.Width = bytes;
    d.Height = d.DepthOrArraySize = d.MipLevels = 1;
    d.SampleDesc.Count = 1;
    d.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    ComPtr<ID3D12Resource> r;
    g_gpu.device->CreateCommittedResource(&hp, D3D12_HEAP_FLAG_NONE, &d, type == D3D12_HEAP_TYPE_UPLOAD ? D3D12_RESOURCE_STATE_GENERIC_READ : D3D12_RESOURCE_STATE_COPY_DEST,
                                          nullptr, IID_PPV_ARGS(&r));
    return r;
}

ComPtr<ID3D12Resource> make_texture(int w, int h, int mips, DXGI_FORMAT format) {
    D3D12_HEAP_PROPERTIES hp{D3D12_HEAP_TYPE_DEFAULT};
    D3D12_RESOURCE_DESC d{};
    d.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
    d.Width = UINT64(w);
    d.Height = UINT(h);
    d.DepthOrArraySize = 1;
    d.MipLevels = UINT16(mips);
    d.Format = format;
    d.SampleDesc.Count = 1;
    ComPtr<ID3D12Resource> r;
    g_gpu.device->CreateCommittedResource(&hp, D3D12_HEAP_FLAG_NONE, &d, D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&r));
    return r;
}

void barrier(ID3D12Resource* r, D3D12_RESOURCE_STATES a, D3D12_RESOURCE_STATES b) {
    D3D12_RESOURCE_BARRIER x{};
    x.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
    x.Transition = {r, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, a, b};
    g_gpu.list->ResourceBarrier(1, &x);
}

void copy(ID3D12Resource* to, const D3D12_PLACED_SUBRESOURCE_FOOTPRINT* to_place, ID3D12Resource* from, const D3D12_PLACED_SUBRESOURCE_FOOTPRINT* from_place, UINT mip) {
    auto at = [mip](ID3D12Resource* r, const D3D12_PLACED_SUBRESOURCE_FOOTPRINT* p) {
        D3D12_TEXTURE_COPY_LOCATION l{r, p ? D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT : D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX, {}};
        if (p) l.PlacedFootprint = *p; else l.SubresourceIndex = mip;
        return l;
    };
    const auto a = at(to, to_place), b = at(from, from_place);
    g_gpu.list->CopyTextureRegion(&a, 0, 0, 0, &b, nullptr);
}

void take_pixels(Slot& s) {   // a finished read-back: into plain memory, for the worker
    auto& r = *s.read;
    void* p = nullptr;
    const D3D12_RANGE all{0, SIZE_T(r.bytes)}, none{0, 0};
    if (SUCCEEDED(r.buffer->Map(0, &all, &p)) && p) {
        auto px = std::make_shared<Pixels>();
        px->w = int(r.desc.Width);
        px->h = int(r.desc.Height);
        px->format = *format_of(r.desc.Format);
        px->blocks.resize(size_t(r.row_bytes) * r.rows);
        for (UINT y = 0; y < r.rows; ++y)
            memcpy(&px->blocks[size_t(y) * size_t(r.row_bytes)], (const uint8_t*)p + r.place.Offset + size_t(y) * r.place.Footprint.RowPitch, size_t(r.row_bytes));
        r.buffer->Unmap(0, &none);
        s.pixels = std::move(px);
        s.width = int(r.desc.Width);
        g_wake.notify_one();
    }
    s.read.reset();
}

void on_present_unguarded() {
    if (!g_gpu_ready || g_failed) return;
    std::unique_lock l(g_mutex, std::try_to_lock);   // the frame never waits for us
    if (!l) return;
    const UINT64 done = g_gpu.fence->GetCompletedValue();
    if (done == UINT64_MAX) { l.unlock(); fail("the graphics device was lost"); return; }
    std::erase_if(g_gpu.trash, [now = now_s()](auto& x) { return x.first <= now; });
    bool work = false;
    for (auto& s : g_slots) {
        if (s.read && s.read->sent && s.read->fence <= done) take_pixels(s);
        if (s.upload && s.upload->sent && s.upload->fence <= done) { s.upload.reset(); s.ready = true; g_wake.notify_one(); }
        work |= (s.read && !s.read->sent) || (s.upload && !s.upload->sent);
    }
    if (!work) return;
    Gpu::Allocator* al = nullptr;
    for (auto& a : g_gpu.allocators) if (a.fence <= done) { al = &a; break; }
    if (!al || FAILED(al->a->Reset()) || FAILED(g_gpu.list->Reset(al->a.Get(), nullptr))) return;

    std::vector<Slot*> sent;
    for (auto& s : g_slots) {
        if (s.upload && !s.upload->sent) {
            auto& u = *s.upload;
            if (!s.fresh) barrier(s.texture.Get(), kShown, D3D12_RESOURCE_STATE_COPY_DEST);
            for (UINT m = 0; m < u.places.size(); ++m) copy(s.texture.Get(), nullptr, u.buffer.Get(), &u.places[m], m);
            barrier(s.texture.Get(), D3D12_RESOURCE_STATE_COPY_DEST, kShown);
            s.fresh = false;
            u.sent = true;
            sent.push_back(&s);
        }
        if (s.read && !s.read->sent) {
            // The memory of a texture the game has let go may already hold something else: copy only what is still in use.
            const Seen now = find_pixels(s.read->resource);
            if (now.texture != s.read->seen.texture || now.d3d != s.read->seen.d3d) {
                logline("READ %d: the game replaced the texture meanwhile, starting over", s.index);
                s.read.reset();
                continue;
            }
            copy(s.read->buffer.Get(), &s.read->place, s.read->from.Get(), nullptr, 0);   // rests in a state that allows copying from it
            s.read->sent = true;
            sent.push_back(&s);
        }
    }
    if (FAILED(g_gpu.list->Close())) { l.unlock(); fail("Direct3D refused the copy"); return; }
    if (sent.empty()) return;
    ID3D12CommandList* lists[] = {g_gpu.list.Get()};
    g_gpu.queue->ExecuteCommandLists(1, lists);
    g_gpu.queue->Signal(g_gpu.fence.Get(), ++g_gpu.last);
    al->fence = g_gpu.last;
    for (auto s : sent) {
        if (s->read && s->read->sent && !s->read->fence) s->read->fence = g_gpu.last;
        if (s->upload && s->upload->sent && !s->upload->fence) s->upload->fence = g_gpu.last;
    }
}

int guarded(void (*f)()) {
    __try {
        f();
        return 0;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 1;
    }
}

void on_present() {
    if (g_failed) return;
    if (guarded(on_present_unguarded)) { g_failed = true; logline("STOP memory fault while copying"); }
}

// ------------------------------------------------------------------------------------------------
// worker: works out the corrected skin
// ------------------------------------------------------------------------------------------------
void slow_down() { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL); }

void prepare_upload(Slot& s, const std::vector<skin::Mip>& mips, DXGI_FORMAT format, uint32_t generation) {
    ComPtr<ID3D12Resource> texture;
    {
        std::lock_guard l(g_mutex);
        texture = s.texture;
    }
    bool fresh = false;
    if (!texture || int(texture->GetDesc().Width) != mips[0].w || int(texture->GetDesc().Height) != mips[0].h || texture->GetDesc().Format != format) {
        texture = make_texture(mips[0].w, mips[0].h, int(mips.size()), format);
        fresh = true;
    }
    auto u = std::make_unique<Upload>();
    if (texture) {
        const auto desc = texture->GetDesc();
        std::vector<UINT> rows(mips.size());
        std::vector<UINT64> row_bytes(mips.size());
        UINT64 total = 0;
        u->places.resize(mips.size());
        g_gpu.device->GetCopyableFootprints(&desc, 0, UINT(mips.size()), 0, u->places.data(), rows.data(), row_bytes.data(), &total);
        u->buffer = make_buffer(total, D3D12_HEAP_TYPE_UPLOAD);
        void* p = nullptr;
        const D3D12_RANGE none{0, 0};
        if (u->buffer && SUCCEEDED(u->buffer->Map(0, &none, &p)) && p) {
            for (size_t m = 0; m < mips.size(); ++m)
                for (UINT y = 0; y < rows[m]; ++y)
                    memcpy((uint8_t*)p + u->places[m].Offset + size_t(y) * u->places[m].Footprint.RowPitch, &mips[m].blocks[size_t(y) * size_t(row_bytes[m])], size_t(row_bytes[m]));
            u->buffer->Unmap(0, nullptr);
        } else u->buffer.Reset();
    }
    if (!u->buffer) { fail("no graphics memory for the skin copy"); return; }
    std::lock_guard l(g_mutex);
    if (s.generation != generation) return;      // the slot was given to another skin meanwhile
    if (fresh) {
        if (s.pointed || !s.old) s.old = s.texture;   // one that was never shown can go at once
        s.texture = texture;
        s.fresh = true;
        s.ready = false;
        s.pointed = false;
    }
    s.upload = std::move(u);
}

void worker() {
    slow_down();
    const int threads = std::clamp(int(std::thread::hardware_concurrency()) / 3, 1, 6);
    auto pool = std::make_unique<skin::Pool>(threads, slow_down);
    struct Mine { std::unique_ptr<skin::Texture> image; std::unique_ptr<skin::Bumps> bumps; uint32_t generation = 0; std::optional<skin::Settings> look; };
    std::array<Mine, kSlots> mine;
    int logged = 0, last = 0;
    for (;;) {
        std::shared_ptr<Pixels> px;
        std::string source;
        skin::Settings look;
        uint32_t generation = 0;
        int pick = -1;
        const auto o = options();
        {
            std::unique_lock l(g_mutex);
            for (int i = 1; i <= kSlots; ++i) {      // in turn, so that a moving slider changes all of them
                auto& s = g_slots[(last + i) % kSlots];
                auto& m = mine[s.index];
                if ((m.image || m.bumps) && m.generation != s.generation) m = {};
                if (pick >= 0 || s.upload) continue;
                const auto kind = kind_of(s.source);
                if (!kind) continue;
                const auto now = look_of(o, *kind);
                if (s.pixels || ((m.image || m.bumps) && o.wants(*kind) && (!m.look || !(*m.look == now)))) {
                    pick = s.index;
                    px = std::move(s.pixels);
                    s.pixels.reset();
                    source = s.source;
                    look = now;
                    generation = s.generation;
                }
            }
            if (pick < 0) { g_wake.wait_for(l, std::chrono::milliseconds(200)); continue; }
        }
        last = pick;
        auto& m = mine[pick];
        const auto kind = *kind_of(source);
        const bool bumps = kind == Kind::Bumps || kind == Kind::Muscles;
        const double t = now_s();
        try {
            if (px) {
                m = {};
                m.generation = generation;
                if (bumps) m.bumps = std::make_unique<skin::Bumps>(*pool, kind == Kind::Bumps ? skin::Lean::AlphaGreen : skin::Lean::RedGreen, px->format, px->w, px->h, px->blocks);
                else m.image = std::make_unique<skin::Texture>(*pool, part_of(source), px->format, px->w, px->h, px->blocks);
            }
            const double t2 = now_s();
            const auto mips = bumps ? m.bumps->render(look.soften, look.fade) : m.image->render(look);
            m.look = look;
            if (px || ++logged <= 20) {
                char values[120];
                if (bumps) snprintf(values, sizeof(values), "bumps %.0f, fade %.0f", look.soften * 100, look.fade * 100);
                else snprintf(values, sizeof(values), "knees %.0f, elbows %.0f, smoothing %.0f, brightness %.0f, face %d, fade %.0f", look.knees * 100, look.elbows * 100, look.smooth * 100, look.bright * 100, look.face, look.fade * 100);
                logline("SKIN %d: %dx%d worked out in %.0f + %.0f ms (%s)", pick, mips[0].w, mips[0].h, (t2 - t) * 1000, (now_s() - t2) * 1000, values);
            }
            prepare_upload(g_slots[pick], mips, bumps ? DXGI_FORMAT_R8G8B8A8_UNORM : DXGI_FORMAT_BC7_UNORM_SRGB, generation);
        } catch (const std::exception& e) {
            logline("ERROR worker: %s", e.what());
            fail("not enough memory for the skin copy");
            return;
        }
    }
}

// ------------------------------------------------------------------------------------------------
// the game side: named functions only
// ------------------------------------------------------------------------------------------------
struct Methods {
    API::Method *master, *object, *character, *parts, *transform, *component, *child, *next, *go_of;
    API::Method *mat_num, *tex_num, *texture, *set_texture, *path;
    API::Method *scene, *find, *doll_kind, *doll_visual, *doll_parts;      // menus; may be missing
    API::ManagedObject *mesh_type, *doll_type;
    API::TypeDefinition* holder_type;
} g_m{};

bool lookup() {
    auto tdb = API::get()->tdb();
    bool ok = true;
    auto get = [&](const char* type, const char* name) {
        auto t = tdb->find_type(type);
        auto m = t ? t->find_method(name) : nullptr;
        if (!m) { ok = false; logline("MISSING %s.%s", type, name); }
        return m;
    };
    g_m.master = get("app.PlayerManager", "getMasterPlayer");
    g_m.object = get("app.cPlayerManageInfo", "get_Object");
    g_m.character = get("app.cPlayerManageInfo", "get_Character");
    g_m.parts = get("app.HunterCharacter", "getParts");
    g_m.transform = get("via.GameObject", "get_Transform");
    g_m.component = get("via.GameObject", "getComponent(System.Type)");
    g_m.child = get("via.Transform", "get_Child");
    g_m.next = get("via.Transform", "get_Next");
    g_m.go_of = get("via.Component", "get_GameObject");
    g_m.mat_num = get("via.render.Mesh", "get_MaterialNum");
    g_m.tex_num = get("via.render.Mesh", "getMaterialTextureNum");
    g_m.texture = get("via.render.Mesh", "getMaterialTexture");
    g_m.set_texture = get("via.render.Mesh", "setMaterialTexture");
    g_m.path = get("via.ResourceHolder", "get_ResourcePath");
    auto t = tdb->find_type("via.render.Mesh");
    g_m.mesh_type = t ? t->get_runtime_type() : nullptr;
    g_m.holder_type = tdb->find_type("via.render.TextureResourceHolder");
    const bool needed = ok && g_m.mesh_type && g_m.holder_type;
    ok = true;
    g_m.scene = get("via.SceneManager", "get_CurrentScene");
    g_m.find = get("via.Scene", "findComponents(System.Type)");
    g_m.doll_kind = get("app.HunterDoll", "get_DollType");
    g_m.doll_visual = get("app.HunterDoll", "get_PreviewHunterVisualController");
    g_m.doll_parts = get("app.mcPreviewHunterVisualController", "getParts(System.Int32)");
    auto d = tdb->find_type("app.HunterDoll");
    g_m.doll_type = ok && d ? d->get_runtime_type() : nullptr;
    if (needed && !g_m.doll_type) logline("MENU models of the hunter stay as they are");
    return needed;
}

API::ManagedObject* call_obj(API::Method* m, void* self, const std::vector<void*>& args = {}) {
    auto r = m->invoke((API::ManagedObject*)self, args);
    return r.exception_thrown ? nullptr : (API::ManagedObject*)r.ptr;
}
uint32_t call_u32(API::Method* m, void* self, const std::vector<void*>& args = {}) {
    auto r = m->invoke((API::ManagedObject*)self, args);
    return r.exception_thrown ? 0 : r.dword;
}
void* arg(uint32_t v) { return (void*)(uintptr_t)v; }

std::string text(API::ManagedObject* s) {   // System.String: length at +0x10, UTF-16 text at +0x14
    int32_t n = 0;
    if (!s || !read_mem(&n, (uintptr_t)s + 0x10, 4) || n <= 0 || n > 400) return {};
    std::wstring w(n, L'\0');
    if (!read_mem(w.data(), (uintptr_t)s + 0x14, size_t(n) * 2)) return {};
    std::string out;
    for (wchar_t c : w) out += c < 0x80 ? char(c) : '?';
    return out;
}

uintptr_t native_of(API::ManagedObject* holder) { return holder ? read_ptr((uintptr_t)holder + off::kHolderResource) : 0; }

// What getMaterialTexture hands out, read directly: asking the game a thousand times per check would cost frames.
bool direct_native(uintptr_t mesh, uint32_t mat, uint32_t tex, uintptr_t* out) {
    __try {
        const auto materials = *(uintptr_t*)(mesh + off::kMeshMaterials);
        const auto material = *(uintptr_t*)(materials + size_t(mat) * 8);
        const auto textures = *(uintptr_t*)(material + off::kMaterialTextures);
        *out = *(uintptr_t*)(textures + size_t(tex) * 16 + 8);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

int g_direct = 0;        // 0 being compared with the game's own answer, 1 good, 2 differs: always ask the game
uintptr_t native_at(API::ManagedObject* mesh, uint32_t mat, uint32_t tex) {
    static int same = 0;
    uintptr_t fast = 0;
    if (g_direct == 1 && direct_native((uintptr_t)mesh, mat, tex, &fast)) return fast;
    const auto asked = native_of(call_obj(g_m.texture, mesh, {arg(mat), arg(tex)}));
    if (g_direct == 0) {
        if (!direct_native((uintptr_t)mesh, mat, tex, &fast) || fast != asked) { g_direct = 2; logline("DIRECT reading of materials differs, asking the game instead"); }
        else if (asked && ++same >= 300) { g_direct = 1; logline("DIRECT reading of materials agrees with the game"); }
    }
    return asked;
}

double g_time_finding = 0;   // ms since the last TIME line

// Valid only inside the callback that collected them; nothing is kept across frames.
std::vector<API::ManagedObject*> hunter_meshes(int* menus) {
    std::vector<API::ManagedObject*> out;
    std::set<void*> seen;
    std::vector<API::ManagedObject*> stack;   // transforms
    auto add_root = [&](API::ManagedObject* g) {
        auto t = g ? call_obj(g_m.transform, g) : nullptr;
        if (t && seen.insert(t).second) stack.push_back(t);
    };
    // the hunter in the world
    auto pm = API::get()->get_managed_singleton("app.PlayerManager");
    auto info = pm ? call_obj(g_m.master, pm) : nullptr;
    if (auto go = info ? call_obj(g_m.object, info) : nullptr) {
        add_root(go);
        if (auto ch = call_obj(g_m.character, info))
            for (uint32_t p = 0; p < 6; ++p) add_root(call_obj(g_m.parts, ch, {arg(p)}));   // ARMOR_PARTS: helm .. slinger
    }
    // the user's hunter in menus: character creation (1), character select (2), equipment preview (4). Not 3, the hunter
    // profile: that can be somebody else.
    *menus = 0;
    auto scene = g_m.doll_type ? call_obj(g_m.scene, nullptr) : nullptr;
    if (auto dolls = scene ? call_obj(g_m.find, scene, {g_m.doll_type}) : nullptr) {
        const uint32_t n = std::min(read_as<uint32_t>((uintptr_t)dolls + off::kArrayCount, 0), 16u);
        for (uint32_t i = 0; i < n; ++i) {
            auto doll = (API::ManagedObject*)read_ptr((uintptr_t)dolls + off::kArrayData + i * 8);
            if (!doll) continue;
            const uint32_t kind = call_u32(g_m.doll_kind, doll);
            if (kind != 1 && kind != 2 && kind != 4) continue;
            ++*menus;
            add_root(call_obj(g_m.go_of, doll));
            auto visual = call_obj(g_m.doll_visual, doll);
            const auto maker = visual ? read_ptr((uintptr_t)visual + off::kVisualMaker) : 0;
            if (maker && read_ptr(maker + off::kMakerParts))          // before that is set up the game's function would fail
                for (uint32_t p = 0; p < 6; ++p) add_root(call_obj(g_m.doll_parts, visual, {arg(p)}));
        }
    }
    int budget = 3000;
    while (!stack.empty() && budget-- > 0) {
        auto t = stack.back();
        stack.pop_back();
        if (auto g = call_obj(g_m.go_of, t))
            if (auto mesh = call_obj(g_m.component, g, {g_m.mesh_type})) out.push_back(mesh);
        int sib = 0;
        for (auto c = call_obj(g_m.child, t); c && sib < 1000; c = call_obj(g_m.next, c), ++sib)
            if (seen.insert(c).second) stack.push_back(c);
    }
    return out;
}

// ------------------------------------------------------------------------------------------------
// our copy on the developer texture
// ------------------------------------------------------------------------------------------------
bool load_carrier(Slot& s) {   // the developer texture of this slot and a holder for it
    static bool tried[kSlots]{};
    if (s.ours) return true;
    if (tried[s.index]) return false;
    tried[s.index] = true;
    auto rm = API::get()->resource_manager();
    auto res = rm ? rm->create_resource("via.render.TextureResource", kCarriers[s.index]) : nullptr;
    if (!res) { logline("CARRIER %d: not found", s.index); return false; }
    res->add_ref();
    auto holder = g_m.holder_type->create_instance();
    if (!holder) { logline("CARRIER %d: no holder", s.index); return false; }
    res->add_ref();
    *(API::Resource**)((uintptr_t)holder + off::kHolderResource) = res;
    holder->add_ref();
    s.ours = holder;
    return true;
}

bool write_views(ID3D12Device* device, ID3D12Resource* r, SIZE_T a, SIZE_T b) {
    __try {
        D3D12_SHADER_RESOURCE_VIEW_DESC d{};
        d.Format = r->GetDesc().Format;
        d.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
        d.Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
        d.Texture2D.MipLevels = UINT(-1);
        device->CreateShaderResourceView(r, &d, {a});
        if (b) device->CreateShaderResourceView(r, &d, {b});
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

enum class Pointed { Yes, NotLoadedYet, No };
Pointed point_carrier(Slot& s, ID3D12Resource* texture) {   // the developer texture's view now shows our copy
    const auto res = native_of(s.ours);
    const auto tex = res ? read_ptr(res + off::kResourceTexture) : 0, view = res ? read_ptr(res + off::kResourceView) : 0;
    if (!tex || !view) return Pointed::NotLoadedYet;
    const uint64_t cpu = read_as<uint64_t>(view + off::kViewCpu, 0), source = read_as<uint64_t>(view + off::kViewSource, 0), shader = read_as<uint64_t>(view + off::kViewShader, 0);
    const bool fine = game_object(tex) && game_object(view) && read_as<uint32_t>(view + off::kViewKind, 9) == 0 && read_ptr(view + off::kViewTexture) == tex &&
                      cpu && cpu == source && shader && !read_ptr(tex + off::kTextureStreamed);
    if (!fine) {
        logline("CARRIER %d: unexpected layout, kind %u, view of its texture %d, descriptors %llX %llX %llX", s.index, read_as<uint32_t>(view + off::kViewKind, 9),
                read_ptr(view + off::kViewTexture) == tex, (unsigned long long)cpu, (unsigned long long)source, (unsigned long long)shader);
        return Pointed::No;
    }
    if (!write_views(g_gpu.device.Get(), texture, SIZE_T(cpu), shader == UINT64_MAX ? 0 : SIZE_T(shader))) return Pointed::No;
    logline("CARRIER %d shows our copy of %s%s", s.index, s.source.c_str(), shader == UINT64_MAX ? "" : " (view was in use)");
    return Pointed::Yes;
}

// ------------------------------------------------------------------------------------------------
// every few frames, on the game's thread
// ------------------------------------------------------------------------------------------------
Slot* slot_for(API::ManagedObject* holder, uintptr_t resource, const std::string& path, double t) {
    for (auto& s : g_slots) if (s.source == path && s.resource == resource) return &s;
    Slot* best = nullptr;
    for (auto& s : g_slots) {
        if (s.dead) continue;
        if (s.source.empty()) { if (load_carrier(s)) { best = &s; break; } s.dead = true; continue; }
        if (t - s.last_used > 10 && !s.read && !s.upload && (!best || s.last_used < best->last_used)) best = &s;
    }
    if (!best) return nullptr;
    auto& s = *best;
    if (s.original) s.original->release();
    holder->add_ref();
    s.original = holder;
    s.source = path;
    s.resource = resource;
    s.candidate = {};
    s.first_seen = t;
    s.stuck.clear();
    s.pointed = false;
    s.width = 0;
    s.pixels.reset();
    s.ready = false;
    ++s.generation;
    logline("SOURCE %d is %s", s.index, path.c_str());
    return best;
}

void why(Slot& s, const char* format, ...) {   // why this skin isn't read, once per reason
    char line[300];
    va_list a;
    va_start(a, format);
    vsnprintf(line, sizeof(line), format, a);
    va_end(a);
    if (s.stuck == line) return;
    s.stuck = line;
    logline("WAITING %d: %s", s.index, line);
}

// Reads the skin once the game has its big version loaded; again if a bigger one turns up later.
void look_for_pixels(Slot& s, double t) {
    if (s.read || s.pixels) return;
    const Seen now = find_pixels(s.resource);
    if (now.texture != s.candidate.texture || now.d3d != s.candidate.d3d) { s.candidate = now; s.candidate_since = t; return; }
    if (t - s.candidate_since < 0.5) return;
    if (!now.d3d) { why(s, "the game's texture isn't in a readable state"); return; }
    auto r = std::make_unique<ReadBack>();
    if (!describe_d3d(now.d3d, &r->desc, r->from.GetAddressOf())) { why(s, "not a plain Direct3D texture"); return; }
    const int w = int(r->desc.Width), h = int(r->desc.Height), want = kind_of(s.source) == Kind::Face ? 512 : 1024;
    const bool sound = format_of(r->desc.Format) && (w & (w - 1)) == 0 && (h & (h - 1)) == 0 && w >= 256 && h >= 256 && w <= 4096 && h <= 8192;
    if (s.width && w <= s.width) return;
    if (w < want / 2 || (w < want && t - s.first_seen < 15)) { if (!s.width) why(s, "only %dx%d is readable%s", w, h, read_ptr(read_ptr(s.resource + off::kResourceTexture) + off::kTextureStreamed) ? ", a bigger one is there" : ""); return; }   // the tiny version, or still loading
    if (!sound) { why(s, "unknown kind of texture, %dx%d, format %d", w, h, int(r->desc.Format)); return; }
    // The game packs its textures tightly (flag 0x400, alignment 512); asked with those two, Direct3D answers -1 instead of a size.
    D3D12_RESOURCE_DESC plain = r->desc;
    plain.Flags = D3D12_RESOURCE_FLAG_NONE;
    plain.Alignment = 0;
    g_gpu.device->GetCopyableFootprints(&plain, 0, 1, 0, &r->place, &r->rows, &r->row_bytes, &r->bytes);
    if (r->bytes == 0 || r->bytes > (64u << 20)) { why(s, "Direct3D gives no size for it (flags 0x%X, alignment %llu)", unsigned(r->desc.Flags), (unsigned long long)r->desc.Alignment); return; }
    r->buffer = make_buffer(r->bytes, D3D12_HEAP_TYPE_READBACK);
    if (!r->buffer) { why(s, "no memory for reading %llu bytes", (unsigned long long)r->bytes); return; }
    s.stuck.clear();
    r->resource = s.resource;
    r->seen = now;
    logline("READ %d: %dx%d, %u mips, format %d%s", s.index, w, h, r->desc.MipLevels, int(r->desc.Format), now.texture == read_ptr(s.resource + off::kResourceTexture) ? " (small version)" : "");
    s.read = std::move(r);
}

void visit(const Options& o, double t) {
    struct Path { std::string text; std::optional<Kind> kind; };
    static std::unordered_map<uintptr_t, Path> paths;            // of the resources seen lately; no kind = not the hunter's skin
    static double paths_since = 0;
    if (t - paths_since > 20) { paths.clear(); paths_since = t; }
    const double began = now_s();
    int menus = 0;
    const auto meshes = hunter_meshes(&menus);
    g_time_finding += (now_s() - began) * 1000;
    g_have_hunter = !meshes.empty();
    static int last_menus = 0, last_meshes = -1;
    if (menus != last_menus || (meshes.empty() != (last_meshes <= 0))) logline("HUNTER %d meshes, %d model(s) in menus", int(meshes.size()), menus);
    last_menus = menus;
    last_meshes = int(meshes.size());
    uintptr_t our_resource[kSlots];                    // looked up once: asking for every texture took most of the time
    for (int i = 0; i < kSlots; ++i) our_resource[i] = native_of(g_slots[i].ours);
    int shown = 0, waiting = 0;
    std::lock_guard l(g_mutex);
    for (auto mesh : meshes) {
        const uint32_t nm = std::min(call_u32(g_m.mat_num, mesh), 64u);
        for (uint32_t i = 0; i < nm; ++i) {
            const uint32_t nt = std::min(call_u32(g_m.tex_num, mesh, {arg(i)}), 64u);
            for (uint32_t k = 0; k < nt; ++k) {
                const auto native = native_at(mesh, i, k);
                if (!native) continue;
                Slot* mine = nullptr;
                for (int j = 0; j < kSlots; ++j) if (our_resource[j] == native) mine = &g_slots[j];
                if (mine) {                            // shows our copy already
                    const auto kind = kind_of(mine->source);
                    const bool wanted = o.enabled && kind && o.wants(*kind);
                    mine->last_used = mine->last_shown = t;
                    if (wanted && mine->pointed) ++shown;
                    else {                             // switched off, or a bigger copy is about to take its place
                        if (mine->original) g_m.set_texture->invoke(mesh, std::vector<void*>{arg(i), arg(k), mine->original});
                        waiting += wanted;
                    }
                    continue;
                }
                auto known = paths.find(native);
                if (known != paths.end() && (!known->second.kind || !o.wants(*known->second.kind))) continue;
                auto holder = call_obj(g_m.texture, mesh, {arg(i), arg(k)});
                if (native_of(holder) != native) continue;
                if (known == paths.end()) {
                    const std::string p = text(call_obj(g_m.path, holder));
                    known = paths.emplace(native, Path{p, kind_of(p)}).first;
                }
                if (!known->second.kind || !o.wants(*known->second.kind)) continue;
                Slot* s = slot_for(holder, native, known->second.text, t);
                if (!s) continue;
                s->last_used = t;
                look_for_pixels(*s, t);
                if (!s->ready) { ++waiting; continue; }
                if (!s->pointed) {
                    if (t - s->last_shown < 0.5) { ++waiting; continue; }   // frames that still use the view must be done
                    const auto p = point_carrier(*s, s->texture.Get());
                    if (p == Pointed::NotLoadedYet) { ++waiting; continue; }
                    if (p == Pointed::No) { s->source = "(unusable)"; s->last_used = 1e300; continue; }
                    s->pointed = true;
                    if (s->old) g_gpu.trash.push_back({now_s() + 5, std::move(s->old)});
                }
                if (o.enabled) {
                    g_m.set_texture->invoke(mesh, std::vector<void*>{arg(i), arg(k), s->ours});
                    ++shown;
                }
            }
        }
    }
    // A bigger version of a skin may be loaded later on, for somebody else who wears it.
    for (auto& s : g_slots) if (s.pointed && s.last_used == t) look_for_pixels(s, t);
    const bool now = shown > 0 && !waiting;
    if (now != g_shown) logline(now ? "SHOWN on %d texture places" : "NOT SHOWN (%d)", shown);
    g_shown = now;
}

bool renderer_ready() {
    static double wait_until = 0;
    if (g_gpu_ready) return true;
    auto r = g_param->renderer_data;
    if (!r || !r->device || !r->command_queue || now_s() < wait_until) return false;
    wait_until = now_s() + 5;
    if (r->renderer_type != REFRAMEWORK_RENDERER_D3D12) { fail("the game isn't running on Direct3D 12"); return false; }
    if (!gpu_start((ID3D12Device*)r->device, (ID3D12CommandQueue*)r->command_queue)) { logline("RENDERER not usable yet"); return false; }
    std::thread(worker).detach();
    g_gpu_ready = true;
    return true;
}

void tick_unguarded() {
    static double next = 3;
    static int state = 0;          // 0 not looked up, 1 ready
    static double worst = 0, sum = 0, report = 30, typical = 1;
    static int count = 0;
    const double t = now_s();
    if (t < next || g_failed) return;
    next = t + std::clamp(typical * 0.1, 0.2, 1.0);   // at most about 1 % of the time
    if (!renderer_ready()) return;
    if (!state) {
        if (!lookup()) { fail("this version of the game isn't supported"); return; }
        state = 1;
        int loaded = 0;
        for (auto& s : g_slots) loaded += load_carrier(s);
        logline("READY, %d of %d developer textures, %.1f ms", loaded, kSlots, (now_s() - t) * 1000);
        return;
    }
    visit(options(), t);
    const double ms = (now_s() - t) * 1000;
    worst = std::max(worst, ms);
    typical += (ms - typical) * 0.1;
    sum += ms;
    ++count;
    if (t > report) {
        logline("TIME per check: %.2f ms on average (%.2f of it finding the hunter), %.2f ms at most, %d checks", sum / count, g_time_finding / count, worst, count);
        worst = sum = g_time_finding = 0;
        count = 0;
        report = t + 60;
    }
}

void tick_caught() {
    static int errors = 0;
    try {
        tick_unguarded();
    } catch (const std::exception& e) {
        logline("ERROR %s", e.what());
        if (++errors >= 5) fail("too many errors");
    } catch (...) {
        logline("ERROR unknown");
        if (++errors >= 5) fail("too many errors");
    }
}

void tick() {
    if (g_failed) return;
    if (guarded(tick_caught)) { g_failed = true; logline("STOP memory fault in the game check"); }
}

// ------------------------------------------------------------------------------------------------
// menu: Dear ImGui as REFramework's DLL exports it
// ------------------------------------------------------------------------------------------------
struct Menu {
    bool (*igTreeNode_Str)(const char*);
    void (*igTreePop)();
    bool (*igCheckbox)(const char*, bool*);
    bool (*igSliderInt)(const char*, int*, int, int, const char*, int);
    void (*igSetNextItemWidth)(float);
    void (*igTextUnformatted)(const char*, const char*);
    bool (*igButton)(const char*, struct Vec2);
    const char* (*igGetVersion)();
    float (*igGetFontSize)();
    void (*igBeginDisabled)(bool);
    void (*igEndDisabled)();
};
struct Vec2 { float x, y; };
Menu g_menu{};

bool load_menu() {
    HMODULE h{};
    if (!g_param->functions->on_imgui_frame || !GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                                                                 (LPCWSTR)g_param->functions->on_imgui_frame, &h)) return false;
    bool ok = true;
    auto get = [&](auto& f, const char* name) { f = (std::remove_reference_t<decltype(f)>)GetProcAddress(h, name); if (!f) { ok = false; logline("MENU missing %s", name); } };
#define GET(f) get(g_menu.f, #f)
    GET(igTreeNode_Str); GET(igTreePop); GET(igCheckbox); GET(igSliderInt); GET(igSetNextItemWidth); GET(igTextUnformatted); GET(igButton); GET(igGetVersion); GET(igGetFontSize); GET(igBeginDisabled); GET(igEndDisabled);
#undef GET
    if (ok && strncmp(g_menu.igGetVersion(), "1.92.", 5) != 0) { logline("MENU unknown version %s", g_menu.igGetVersion()); ok = false; }
    return ok;
}

void draw_menu(REFImGuiFrameCbData*) {
    static Options saved = options();
    static double changed_at = 0;
    Options o = options();
    const Options before = o;
    if (g_menu.igTreeNode_Str("Hunter Skin Fix")) {
        g_menu.igCheckbox("Enabled", &o.enabled);
        g_menu.igCheckbox("Include face", &o.face);
        auto slider = [](const char* name, int* v) {
            g_menu.igSetNextItemWidth(g_menu.igGetFontSize() * 14);
            g_menu.igSliderInt(name, v, 0, 100, "%d%%", 16 /* ImGuiSliderFlags_AlwaysClamp */);
        };
        slider("Knees", &o.knees);
        slider("Elbows", &o.elbows);
        slider("Smoothing", &o.smoothing);
        slider("Brightness", &o.brightness);
        slider("Soften bumps", &o.bumps);
        const bool idle = !o.fades();                  // greyed out while the body has nothing to fade into the neck
        g_menu.igBeginDisabled(idle);
        slider("Neck fade", &o.fade);
        g_menu.igEndDisabled();
        if (g_menu.igButton("Defaults", {0, 0})) { const bool e = o.enabled; o = {}; o.enabled = e; }
        if (g_failed) g_menu.igTextUnformatted("Stopped, see reframework/data/HunterSkinFix/log.txt", nullptr);
        else if (o.enabled && !g_have_hunter) g_menu.igTextUnformatted("Waiting for your hunter", nullptr);
        else if (o.enabled && !g_shown) g_menu.igTextUnformatted("Preparing the skin...", nullptr);
        g_menu.igTreePop();
    }
    if (!(o == before)) {
        o.knees = std::clamp(o.knees, 0, 100);
        o.elbows = std::clamp(o.elbows, 0, 100);
        o.smoothing = std::clamp(o.smoothing, 0, 100);
        o.brightness = std::clamp(o.brightness, 0, 100);
        o.bumps = std::clamp(o.bumps, 0, 100);
        o.fade = std::clamp(o.fade, 0, 100);
        { std::lock_guard l(g_options_mutex); g_options = o; }
        g_wake.notify_one();
        changed_at = now_s();
    }
    if (!(o == saved) && now_s() - changed_at > 0.5) { save_options(o); saved = o; }
}

}  // namespace

extern "C" __declspec(dllexport) void reframework_plugin_required_version(REFrameworkPluginVersion* version) {
    version->major = REFRAMEWORK_PLUGIN_VERSION_MAJOR;
    version->minor = 0;
    version->patch = 0;
}

extern "C" __declspec(dllexport) bool reframework_plugin_initialize(const REFrameworkPluginInitializeParam* param) {
    g_param = param;
    API::initialize(param);
    QueryPerformanceFrequency(&g_qpf);
    QueryPerformanceCounter(&g_t0);
    g_game = image_range(GetModuleHandleW(nullptr));
    wchar_t exe[4096];
    const DWORD n = GetModuleFileNameW(nullptr, exe, 4096);
    if (n == 0 || n >= 4096) return false;
    g_dir = fs::path(exe).parent_path() / L"reframework" / L"data" / L"HunterSkinFix";
    std::error_code ec;
    fs::create_directories(g_dir, ec);
    const fs::path log = g_dir / L"log.txt", prev = g_dir / L"log.prev.txt";
    if (fs::exists(log, ec)) { fs::remove(prev, ec); fs::rename(log, prev, ec); }
    g_log = _wfsopen(log.c_str(), L"w", _SH_DENYWR);
    SYSTEMTIME st;
    GetLocalTime(&st);
    logline("%s %s started %04u-%02u-%02u %02u:%02u:%02u", kName, kVersion, st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond);
    for (int i = 0; i < kSlots; ++i) g_slots[i].index = i;
    load_options();
    auto f = param->functions;
    if (!f->on_pre_application_entry("UpdateBehavior", tick) || !f->on_present(on_present)) { logline("STOP REFramework refused the callbacks"); return false; }
    if (!load_menu() || !f->on_imgui_draw_ui || !f->on_imgui_draw_ui(draw_menu)) logline("MENU not available, the settings file still works");
    f->log_info("[%s] %s loaded", kName, kVersion);
    return true;
}
