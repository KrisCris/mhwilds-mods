// Hunter Skin Fix 2.1.0 - REFramework plugin for Monster Hunter Wilds.
// Author: _connlost
//
// Evens out the dark knee and elbow patches of the hunter's skin and can smooth and brighten it and soften the body's
// bumps, live, with sliders in REFramework's menu. NPCs can be switched on by name, each with sliders of its own.
//   1. the skin texture the game shows is read back once from the graphics card (nothing is bundled or stored),
//   2. a corrected copy goes into a texture of our own,
//   3. one of the game's unused developer textures is pointed at that copy, and the game's own setMaterialTexture puts it
//      on the character's meshes. The game makes a private material for a mesh there, so nobody else is touched.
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
constexpr const char* kVersion = "2.1.0";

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

// ReShade with add-ons puts its own device in front of the real one, and the descriptor handles in the game's views are numbers
// only that device understands. REFramework hands out the real one. A texture of the game answers with the device the game uses,
// which is how the game itself gets it before it touches a view.
bool ask_device(ID3D12Resource* p, ID3D12Device** out) {
    __try {
        return SUCCEEDED(p->GetDevice(__uuidof(ID3D12Device), (void**)out)) && *out;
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
enum class Kind { Body, Face, Bumps, Muscles };   // the skin textures we know: two of colours, two of bumps

struct Options {             // the sliders of one character
    bool enabled = true, exclude_face = false;
    int knees = 60, elbows = 100, smoothing = 50, brightness = 0, bumps = 0, fade = 50;   // percent
    bool wants(Kind k) const { return k == Kind::Body || (k == Kind::Face ? !exclude_face : bumps > 0); }
    bool fades() const { return bumps > 0 || (exclude_face && (smoothing > 0 || brightness > 0)); }   // whether "Neck fade" has anything to do
    bool operator==(const Options&) const = default;
};
Options npc_defaults() {     // An NPC is left alone until switched on, then changed as a whole: exclude_face and fade stay as they are.
    Options o;               // The fade still softens the bumps' way into the neck, the head has bumps of its own.
    o.enabled = false;
    return o;
}

struct Config {
    Options hunter;                       // its "Enabled" is for the whole mod
    bool npcs_on = false;                 // the switch for all NPCs; while it is off nobody looks for them
    std::map<std::string, Options> npcs;  // by English name, whatever language the game runs in
    Options npc(const std::string& key) const { const auto i = npcs.find(key); return i == npcs.end() ? npc_defaults() : i->second; }
    bool changes(const std::string& key) const { return hunter.enabled && npcs_on && npc(key).enabled; }
    bool operator==(const Config&) const = default;
};
std::mutex g_config_mutex;
std::shared_ptr<const Config> g_config = std::make_shared<Config>();
std::shared_ptr<const Config> config() { std::lock_guard l(g_config_mutex); return g_config; }

// What matters for one texture: moving a slider works out only the textures it changes.
skin::Settings look_of(const Options& o, Kind k, skin::Part part) {
    const bool known = part != skin::Part::Other;                        // where the knees, elbows and the neck are
    const float fade = known ? o.fade / 100.0f : 0;
    if (k == Kind::Body) return {known ? o.knees / 100.0f : 0, known ? o.elbows / 100.0f : 0, o.smoothing / 100.0f, o.brightness / 100.0f, 0, !o.exclude_face, o.exclude_face ? fade : 0};
    if (k == Kind::Face) return {0, 0, o.smoothing / 100.0f, o.brightness / 100.0f, 0, true, 0};
    return {0, 0, 0, 0, o.bumps / 100.0f, true, fade};
}

// Saved in settings.json. 2.0.0 and earlier used settings.txt ("knees = 60"), which is taken over once.
struct Setting { const char* name; const char* old_name; bool Options::* flag; int Options::* percent; bool hunter_only = false; };
constexpr Setting kSettings[] = {
    {"Enabled", "enabled", &Options::enabled, nullptr},     {"ExcludeFace", "face", &Options::exclude_face, nullptr, true},
    {"Knees", "knees", nullptr, &Options::knees},           {"Elbows", "elbows", nullptr, &Options::elbows},
    {"Smoothing", "smoothing", nullptr, &Options::smoothing}, {"Brightness", "brightness", nullptr, &Options::brightness},
    {"SoftenBumps", "bumps", nullptr, &Options::bumps},     {"NeckFade", "fade", nullptr, &Options::fade, true},
};

std::string read_text(const fs::path& p) {
    std::ifstream f(p, std::ios::binary);
    return {std::istreambuf_iterator<char>(f), {}};
}

size_t skip_space(const std::string& t, size_t i) { while (i < t.size() && strchr(" \t\r\n", t[i])) ++i; return i; }
size_t after_string(const std::string& t, size_t i) {    // i: the opening quote
    for (++i; i < t.size(); ++i) { if (t[i] == '\\') ++i; else if (t[i] == '"') return i + 1; }
    return t.size();
}
size_t after_block(const std::string& t, size_t i) {     // i: the opening brace
    for (int depth = 0; i < t.size();) {
        if (t[i] == '"') { i = after_string(t, i); continue; }
        if (t[i] == '{') ++depth;
        if (t[i++] == '}' && --depth == 0) return i;
    }
    return t.size();
}

// Finds `"Name": value`. A setting that is missing or can't be read keeps its default.
std::optional<double> value_of(const std::string& text, const char* name, bool percent) {
    const std::string key = '"' + std::string(name) + '"';
    size_t i = text.find(key);
    if (i == text.npos || (i = skip_space(text, i + key.size())) >= text.size() || text[i] != ':') return {};
    const char* at = text.c_str() + skip_space(text, i + 1);
    if (!strncmp(at, "true", 4) || !strncmp(at, "false", 5)) return percent ? std::optional<double>() : *at == 't';
    char* end = nullptr;
    const double v = strtod(at, &end);
    return end != at && std::isfinite(v) ? std::optional(v) : std::nullopt;
}

Options options_from_json(const std::string& text, bool npc) {
    Options o = npc ? npc_defaults() : Options();
    if (!npc) if (const auto v = value_of(text, "IncludeFace", false)) o.exclude_face = *v == 0;      // 2.0.1 and 2.0.2
    for (const auto& s : kSettings) {
        if (npc && s.hunter_only) continue;
        const auto v = value_of(text, s.name, s.percent != nullptr);
        if (!v) continue;
        if (s.flag) o.*s.flag = *v != 0;
        else o.*s.percent = (int)std::lround(std::clamp(*v, 0.0, 100.0));
    }
    return o;
}

Config config_from_json(std::string text) {
    Config c;
    const size_t key = text.find("\"NPCs\"");             // { "Alma": { .. }, .. }
    size_t i = key == text.npos ? text.size() : skip_space(text, key + 6);
    if (i < text.size() && text[i] == ':' && (i = skip_space(text, i + 1)) < text.size() && text[i] == '{') {
        const size_t end = after_block(text, i);
        for (++i; (i = text.find('"', i)) < end;) {
            const size_t name_end = after_string(text, i);
            std::string name;
            for (size_t k = i + 1; k + 1 < name_end; ++k) { if (text[k] == '\\' && k + 2 < name_end) ++k; name += text[k]; }
            i = skip_space(text, name_end);
            if (i >= end || text[i] != ':' || (i = skip_space(text, i + 1)) >= end || text[i] != '{') { i = std::max(i, name_end); continue; }
            const size_t stop = after_block(text, i);
            if (!name.empty()) c.npcs[name] = options_from_json(text.substr(i, stop - i), true);
            i = stop;
        }
        text.erase(key, end - key);
    }
    c.hunter = options_from_json(text, false);
    c.npcs_on = value_of(text, "NPCsEnabled", false).value_or(0) != 0;
    return c;
}

Options from_old_text(const std::string& text) {
    Options o;
    std::istringstream lines(text);
    for (std::string line; std::getline(lines, line);) {
        char key[32]{};
        int v = 0;
        if (sscanf_s(line.c_str(), " %31[a-z] = %d", key, (unsigned)sizeof(key), &v) != 2) continue;
        for (const auto& s : kSettings) if (!strcmp(key, s.old_name)) { if (s.flag) o.*s.flag = (v != 0) != s.hunter_only; else o.*s.percent = std::clamp(v, 0, 100); }
    }
    return o;
}

bool save_config(const Config& c) {
    const auto file = g_dir / L"settings.json", temp = g_dir / L"settings.tmp";
    {
        std::ofstream f(temp, std::ios::trunc);
        auto write = [&](const Options& o, const std::string& indent, bool npc) {
            const char* before = "";
            for (const auto& s : kSettings) {
                if (npc && s.hunter_only) continue;
                f << before << indent << '"' << s.name << "\": ";
                if (s.flag) f << (o.*s.flag ? "true" : "false"); else f << o.*s.percent;
                before = ",\n";
            }
        };
        f << "{\n";
        write(c.hunter, "    ", false);
        f << ",\n    \"NPCsEnabled\": " << (c.npcs_on ? "true" : "false");
        bool any = false;
        for (const auto& [name, o] : c.npcs) {
            if (o == npc_defaults()) continue;
            f << (any ? ",\n" : ",\n    \"NPCs\": {\n") << "        \"";
            any = true;
            for (char ch : name) { if (ch == '"' || ch == '\\') f << '\\'; f << ch; }
            f << "\": {\n";
            write(o, "            ", true);
            f << "\n        }";
        }
        if (any) f << "\n    }";
        f << "\n}\n";
        f.close();
        if (!f) return false;
    }
    return MoveFileExW(temp.c_str(), file.c_str(), MOVEFILE_REPLACE_EXISTING) != 0;
}

void load_config() {
    std::error_code ec;
    const auto file = g_dir / L"settings.json", old = g_dir / L"settings.txt";
    Config c;
    if (fs::exists(file, ec)) c = config_from_json(read_text(file));
    else if (fs::exists(old, ec)) {
        c.hunter = from_old_text(read_text(old));
        if (save_config(c)) fs::remove(old, ec);
        logline("SETTINGS taken over from settings.txt");
    }
    g_config = std::make_shared<Config>(std::move(c));
}

// ------------------------------------------------------------------------------------------------
// the game's skin textures, and our copies of them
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

struct Source {              // one skin texture of the game, read once for everybody who wears it
    // set once
    int number = 0;
    std::string path;
    Kind kind{};
    skin::Part part{};
    uintptr_t resource = 0;
    API::ManagedObject* original = nullptr;     // the game's holder of it (we keep a reference)
    // game thread
    Seen candidate;
    double candidate_since = 0, first_seen = 0, last_used = 0, looked = -1;
    std::string stuck;                          // why it can't be read yet, as last logged
    // shared, under g_mutex
    int width = 0;                              // size of the version we have read, 0 = none
    std::unique_ptr<ReadBack> read;
    std::shared_ptr<const Pixels> pixels;       // as the game has them, still compressed
    uint32_t version = 0;                       // counts what was read
    float tone = 0;                             // of the skin at the neck, 0 = not known yet; for body and face
};

struct Place {               // one developer texture of the game that shows a copy of ours
    int index = 0;
    // game thread
    bool dead = false;                          // the developer texture can't be used
    API::ManagedObject* ours = nullptr;         // holder of the developer texture
    int idle_references = INT_MAX;              // on that texture while nobody shows it
    struct User { int owner; double seen; };
    std::vector<User> users;                    // characters that want exactly this copy
    bool for_npc = false;
    double last_used = 0;
    double last_shown = -10;                    // when a mesh last had our copy
    bool pointed = false;                       // the developer texture shows our copy
    // shared, under g_mutex
    std::shared_ptr<Source> source;             // what it is a copy of, nothing = free
    skin::Settings look;                        // how it should look
    std::optional<skin::Settings> done;         // how it looks, and from which version of the source
    uint32_t done_version = 0;
    std::unique_ptr<Upload> upload;
    ComPtr<ID3D12Resource> texture, old;        // our copy, and the smaller one the developer texture still shows
    bool fresh = false;                         // created, never written yet
    bool ready = false;                         // our copy has pixels
    uint32_t generation = 0;                    // counts reuse of the place, so late work for the old skin is dropped
};

// Developer textures that ship with the game but that nothing in it shows: only its material editor's test scenes, its light
// checker, or materials no file of the game mentions use them. None of them is streamed.
constexpr const char* kCarriers[] = {
    "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_A_ALB.tex", "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_B_ALB.tex",
    "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_A_NRM.tex", "systems/rendering/MaterialEditor/st0000/sm00018_VfxDevTest_B_NRM.tex",
    "systems/develop/colorchecker_Before_Nov2014.tex",
    "systems/rendering/MaterialEditor/st0000/sm00024_VfxLookTable_ALB.tex", "systems/rendering/MaterialEditor/st0000/sm00024_VfxLookTable_MET.tex",
    "Art/Light/Light_Assets/Texture/LightChecker/LC_ColorChart_01.tex",
    "systems/rendering/Eyeball/eye_ALB.tex", "systems/rendering/Eyeball/eye_OCC.tex", "systems/rendering/Eyeball/eye_VNS.tex",
    "systems/effect/PerlinNoise.tex", "systems/effect/VFX_CheckTex_ALBA.tex",
    "systems/rendering/MaterialEditor/st8000_01/ibl00_skylight_00.tex", "Art/VFX/Mesh/Common/Other/wave/11_wave_00_VAT_Pn.tex"};
constexpr int kPlaces = int(std::size(kCarriers));
constexpr int kForHunter = 5;                   // places NPCs can't take: the hunter's body, bumps, muscles and two faces

std::mutex g_mutex;
std::array<Place, kPlaces> g_places;
std::vector<std::shared_ptr<Source>> g_sources;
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

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return char(tolower(c)); });
    return s;
}
std::optional<Kind> kind_of(const std::string& path) {   // nothing if it isn't one of the skins we know
    const std::string l = lower(path);
    auto has = [&](const char* s) { return l.find(s) != std::string::npos; };
    if (has("_body_base_albd.tex")) return Kind::Body;
    if (has("_body_base_nrro.tex")) return Kind::Bumps;
    if (has("_body_blend_nrm.tex")) return Kind::Muscles;
    if (has("/faceskin/") && has("_albd.tex") && (has("face_blend_") || has("/oldryujin_face_"))) return Kind::Face;
    const std::string file = l.substr(l.rfind('/') + 1);
    if (file.size() == 22 && file.starts_with("ch00_5") && file.ends_with("_albd.tex")) return Kind::Face;      // ch00_501_0000_ALBD.tex, the head of a named character
    if (has("/ch04/") && !has("/ch04_028_") && !has("_blood_")) {   // NPCs with a skin of their own; 028 is a cat
        if (has("_skin_albd.tex") || has("_oldskin_albd.tex") || has("_body_base_old_albd.tex")) return Kind::Body;
        if (has("_skin_nrro.tex") || has("_oldskin_nrro.tex") || has("_body_base_old_nrro.tex")) return Kind::Bumps;
    }
    return {};
}
// All of these are laid out like one of the two hunters' skins. Others can be smoothed and brightened, but where their knees,
// elbows and neck are isn't known.
skin::Part part_of(const std::string& path) {
    const std::string l = lower(path);
    auto any = [&](std::initializer_list<const char*> names) { return std::any_of(names.begin(), names.end(), [&](auto s) { return l.find(s) != std::string::npos; }); };
    if (kind_of(path) == Kind::Face) return skin::Part::Face;
    if (any({"/m_body_", "/oldpeple_skin_", "/ryujin_f_oldskin_", "/ryujin_m_skin_"})) return skin::Part::BodyMale;
    if (any({"/f_body_", "/ryujin_f_skin_", "/ch04_000_", "/ch04_004_", "/ch04_006_", "/ch04_010_", "/ch04_023_", "/ch04_201_0208_"})) return skin::Part::BodyFemale;
    return skin::Part::Other;
}

// ------------------------------------------------------------------------------------------------
// Direct3D: runs in REFramework's present callback, on the game's own queue
// ------------------------------------------------------------------------------------------------
struct Gpu {
    ComPtr<ID3D12Device> device;    // from REFramework
    ComPtr<ID3D12Device> games;     // the same one as the game sees it, see games_device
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
    g_gpu.games->CreateCommittedResource(&hp, D3D12_HEAP_FLAG_NONE, &d, D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&r));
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

void take_pixels(Source& s) {   // a finished read-back: into plain memory, for the worker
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
        ++s.version;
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
    for (auto& s : g_sources) {
        if (s->read && s->read->sent && s->read->fence <= done) take_pixels(*s);
        work |= s->read && !s->read->sent;
    }
    for (auto& p : g_places) {
        if (p.upload && p.upload->sent && p.upload->fence <= done) { p.upload.reset(); p.ready = true; g_wake.notify_one(); }
        work |= p.upload && !p.upload->sent;
    }
    if (!work) return;
    Gpu::Allocator* al = nullptr;
    for (auto& a : g_gpu.allocators) if (a.fence <= done) { al = &a; break; }
    if (!al || FAILED(al->a->Reset()) || FAILED(g_gpu.list->Reset(al->a.Get(), nullptr))) return;

    std::vector<UINT64*> sent;                       // where to write the fence value of this batch
    for (auto& p : g_places) {
        if (!p.upload || p.upload->sent) continue;
        auto& u = *p.upload;
        if (!p.fresh) barrier(p.texture.Get(), kShown, D3D12_RESOURCE_STATE_COPY_DEST);
        for (UINT m = 0; m < u.places.size(); ++m) copy(p.texture.Get(), nullptr, u.buffer.Get(), &u.places[m], m);
        barrier(p.texture.Get(), D3D12_RESOURCE_STATE_COPY_DEST, kShown);
        p.fresh = false;
        u.sent = true;
        sent.push_back(&u.fence);
    }
    for (auto& s : g_sources) {
        if (!s->read || s->read->sent) continue;
        // The memory of a texture the game has let go may already hold something else: copy only what is still in use.
        const Seen now = find_pixels(s->read->resource);
        if (now.texture != s->read->seen.texture || now.d3d != s->read->seen.d3d) {
            logline("READ %d: the game replaced the texture meanwhile, starting over", s->number);
            s->read.reset();
            continue;
        }
        copy(s->read->buffer.Get(), &s->read->place, s->read->from.Get(), nullptr, 0);   // rests in a state that allows copying from it
        s->read->sent = true;
        sent.push_back(&s->read->fence);
    }
    if (FAILED(g_gpu.list->Close())) { l.unlock(); fail("Direct3D refused the copy"); return; }
    if (sent.empty()) return;
    ID3D12CommandList* lists[] = {g_gpu.list.Get()};
    g_gpu.queue->ExecuteCommandLists(1, lists);
    g_gpu.queue->Signal(g_gpu.fence.Get(), ++g_gpu.last);
    al->fence = g_gpu.last;
    for (auto f : sent) *f = g_gpu.last;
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
// worker: works out the corrected skins
// ------------------------------------------------------------------------------------------------
void slow_down() { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL); }

struct Job { int place = -1; std::shared_ptr<Source> source; std::shared_ptr<const Pixels> pixels; skin::Settings look; uint32_t version = 0, generation = 0; };

void prepare_upload(const Job& job, const std::vector<skin::Mip>& mips, DXGI_FORMAT format) {
    auto& p = g_places[job.place];
    ComPtr<ID3D12Resource> texture;
    {
        std::lock_guard l(g_mutex);
        texture = p.texture;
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
        void* to = nullptr;
        const D3D12_RANGE none{0, 0};
        if (u->buffer && SUCCEEDED(u->buffer->Map(0, &none, &to)) && to) {
            for (size_t m = 0; m < mips.size(); ++m)
                for (UINT y = 0; y < rows[m]; ++y)
                    memcpy((uint8_t*)to + u->places[m].Offset + size_t(y) * u->places[m].Footprint.RowPitch, &mips[m].blocks[size_t(y) * size_t(row_bytes[m])], size_t(row_bytes[m]));
            u->buffer->Unmap(0, nullptr);
        } else u->buffer.Reset();
    }
    if (!u->buffer) { fail("no graphics memory for the skin copy"); return; }
    std::lock_guard l(g_mutex);
    if (p.generation != job.generation) return;      // the place was given to another skin meanwhile
    if (fresh) {
        if (p.pointed || !p.old) p.old = p.texture;   // one that was never shown can go at once
        p.texture = texture;
        p.fresh = true;
        p.ready = false;
        p.pointed = false;
    }
    p.upload = std::move(u);
    p.done = job.look;
    p.done_version = job.version;
}

void worker() {
    slow_down();
    const int threads = std::clamp(int(std::thread::hardware_concurrency()) / 3, 1, 6);
    auto pool = std::make_unique<skin::Pool>(threads, slow_down);
    // Skins ready to be worked on. One takes up to 54 MB, so they stay only while sliders move.
    struct Open { std::shared_ptr<Source> source; uint32_t version = 0; double used = 0; std::unique_ptr<skin::Texture> image; std::unique_ptr<skin::Bumps> bumps; };
    std::vector<Open> open;
    int logged = 0, last = 0;
    for (;;) {
        std::shared_ptr<Source> fresh;           // its tone first, faces wait for it
        std::shared_ptr<const Pixels> pixels;
        {
            std::lock_guard l(g_mutex);
            for (auto& s : g_sources) if (s->pixels && !s->tone && (s->kind == Kind::Body || s->kind == Kind::Face)) { fresh = s; pixels = s->pixels; break; }
        }
        if (fresh) {
            const float tone = std::max(skin::neck_tone(fresh->part, pixels->format, pixels->w, pixels->h, pixels->blocks), 0.001f);
            std::lock_guard l(g_mutex);
            fresh->tone = tone;
            continue;
        }
        std::erase_if(open, [now = now_s()](const Open& x) { return now - x.used > 20; });
        Job job;
        {
            std::unique_lock l(g_mutex);
            for (int i = 1; i <= kPlaces && job.place < 0; ++i) {      // in turn, so that a moving slider changes all of them
                auto& p = g_places[(last + i) % kPlaces];
                if (!p.source || !p.source->pixels || p.upload || (p.done && *p.done == p.look && p.done_version == p.source->version)) continue;
                job = {p.index, p.source, p.source->pixels, p.look, p.source->version, p.generation};
            }
            if (job.place < 0) { g_wake.wait_for(l, std::chrono::milliseconds(200)); continue; }
        }
        last = job.place;
        const auto kind = job.source->kind;
        const bool bumps = kind == Kind::Bumps || kind == Kind::Muscles;
        const double t = now_s();
        try {
            auto x = std::find_if(open.begin(), open.end(), [&](const Open& o) { return o.source == job.source && o.version == job.version; });
            const bool opened = x == open.end();
            if (opened) {
                std::erase_if(open, [&](const Open& o) { return o.source == job.source; });
                if (open.size() >= 6) open.erase(std::min_element(open.begin(), open.end(), [](const Open& a, const Open& b) { return a.used < b.used; }));
                Open n{job.source, job.version};
                const auto& px = *job.pixels;
                if (bumps) n.bumps = std::make_unique<skin::Bumps>(*pool, kind == Kind::Bumps ? skin::Lean::AlphaGreen : skin::Lean::RedGreen, px.format, px.w, px.h, px.blocks);
                else n.image = std::make_unique<skin::Texture>(*pool, job.source->part, px.format, px.w, px.h, px.blocks);
                open.push_back(std::move(n));
                x = open.end() - 1;
            }
            const double t2 = now_s();
            const auto mips = bumps ? x->bumps->render(job.look.soften, job.look.fade) : x->image->render(job.look);
            x->used = now_s();
            if (opened || ++logged <= 20) {
                const auto& k = job.look;
                char values[120];
                if (bumps) snprintf(values, sizeof(values), "bumps %.0f, fade %.0f", k.soften * 100, k.fade * 100);
                else snprintf(values, sizeof(values), "knees %.0f, elbows %.0f, smoothing %.0f, brightness %.0f, face %d, fade %.0f, tone %.2f", k.knees * 100, k.elbows * 100, k.smooth * 100, k.bright * 100, k.face, k.fade * 100, k.tone);
                logline("SKIN %d of source %d: %dx%d worked out in %.0f + %.0f ms (%s)", job.place, job.source->number, mips[0].w, mips[0].h, (t2 - t) * 1000, (now_s() - t2) * 1000, values);
            }
            prepare_upload(job, mips, bumps ? DXGI_FORMAT_R8G8B8A8_UNORM : DXGI_FORMAT_BC7_UNORM_SRGB);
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
    std::string out(size_t(n) * 3, '\0');
    out.resize(size_t(std::max(0, WideCharToMultiByte(CP_UTF8, 0, w.data(), n, out.data(), int(out.size()), nullptr, nullptr))));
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

// Collects the meshes of a game object and everything below it. Valid only inside the callback that collected them; nothing
// is kept across frames.
struct Walk {
    std::set<void*> seen;
    std::vector<API::ManagedObject*> stack;   // transforms
    void add(API::ManagedObject* go) {
        auto t = go ? call_obj(g_m.transform, go) : nullptr;
        if (t && seen.insert(t).second) stack.push_back(t);
    }
    std::vector<API::ManagedObject*> meshes(int budget) {
        std::vector<API::ManagedObject*> out;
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
};

std::vector<API::ManagedObject*> hunter_meshes(int* menus) {
    Walk walk;
    // the hunter in the world
    auto pm = API::get()->get_managed_singleton("app.PlayerManager");
    auto info = pm ? call_obj(g_m.master, pm) : nullptr;
    if (auto go = info ? call_obj(g_m.object, info) : nullptr) {
        walk.add(go);
        if (auto ch = call_obj(g_m.character, info))
            for (uint32_t p = 0; p < 6; ++p) walk.add(call_obj(g_m.parts, ch, {arg(p)}));   // ARMOR_PARTS: helm .. slinger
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
            walk.add(call_obj(g_m.go_of, doll));
            auto visual = call_obj(g_m.doll_visual, doll);
            const auto maker = visual ? read_ptr((uintptr_t)visual + off::kVisualMaker) : 0;
            if (maker && read_ptr(maker + off::kMakerParts))          // before that is set up the game's function would fail
                for (uint32_t p = 0; p < 6; ++p) walk.add(call_obj(g_m.doll_parts, visual, {arg(p)}));
        }
    }
    return walk.meshes(3000);
}

// ------------------------------------------------------------------------------------------------
// our copies on the developer textures
// ------------------------------------------------------------------------------------------------
// Where the game counts the references to a resource; 0 = not found. With it a place is given to another skin only when
// no material holds it any more.
uintptr_t g_references_at = 0;

uintptr_t find_references(API::Resource* r) {
    uintptr_t found = 0;
    for (uintptr_t at = 8; at < 0x60; at += 4) {
        const int before = read_as<int>((uintptr_t)r + at, -1);
        r->add_ref();
        const int one = read_as<int>((uintptr_t)r + at, -1);
        r->add_ref();
        const int two = read_as<int>((uintptr_t)r + at, -1);
        r->release();
        r->release();
        if (before <= 0 || before > 1000 || one != before + 1 || two != before + 2 || read_as<int>((uintptr_t)r + at, -1) != before) continue;
        if (found) return 0;
        found = at;
    }
    return found;
}

bool load_carrier(Place& p) {   // the developer texture of this place and a holder for it
    static bool tried[kPlaces]{};
    if (p.ours) return true;
    if (tried[p.index]) return false;
    tried[p.index] = true;
    auto rm = API::get()->resource_manager();
    auto res = rm ? rm->create_resource("via.render.TextureResource", kCarriers[p.index]) : nullptr;
    if (!res) { logline("CARRIER %d: not found", p.index); return false; }
    res->add_ref();
    if (!g_references_at) g_references_at = find_references(res);
    auto holder = g_m.holder_type->create_instance();
    if (!holder) { logline("CARRIER %d: no holder", p.index); return false; }
    res->add_ref();
    *(API::Resource**)((uintptr_t)holder + off::kHolderResource) = res;
    holder->add_ref();
    p.ours = holder;
    return true;
}

int references(const Place& p) { return read_as<int>(native_of(p.ours) + g_references_at, INT_MAX); }

bool held(const Place& p, double t) {   // whether some material still shows this place, seen by us or not
    return g_references_at ? references(p) > p.idle_references : t - std::max(p.last_used, p.last_shown) < 10;
}

bool games_device(ID3D12Resource* p) {
    if (g_gpu.games) return true;
    if (!ask_device(p, g_gpu.games.GetAddressOf())) return false;
    ComPtr<IUnknown> a, b;
    g_gpu.device.As(&a);
    g_gpu.games.As(&b);
    logline("DEVICE %s", a == b ? "is REFramework's" : "of the game is not REFramework's (ReShade?), using the game's");
    return true;
}

bool write_views(ID3D12Device* device, ID3D12Resource* r, SIZE_T a, SIZE_T b) {   // no texture: a view that reads as nothing
    __try {
        D3D12_SHADER_RESOURCE_VIEW_DESC d{};
        d.Format = r ? r->GetDesc().Format : DXGI_FORMAT_R8G8B8A8_UNORM;
        d.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
        d.Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
        d.Texture2D.MipLevels = r ? UINT(-1) : 1;
        device->CreateShaderResourceView(r, &d, {a});
        if (b) device->CreateShaderResourceView(r, &d, {b});
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

enum class Pointed { Yes, NotLoadedYet, No };
Pointed point_carrier(Place& p, ID3D12Resource* texture) {   // the developer texture's view now shows our copy
    const auto res = native_of(p.ours);
    const auto tex = res ? read_ptr(res + off::kResourceTexture) : 0, view = res ? read_ptr(res + off::kResourceView) : 0;
    if (!tex || !view) return Pointed::NotLoadedYet;
    const uint64_t cpu = read_as<uint64_t>(view + off::kViewCpu, 0), source = read_as<uint64_t>(view + off::kViewSource, 0), shader = read_as<uint64_t>(view + off::kViewShader, 0);
    const bool fine = game_object(tex) && game_object(view) && read_as<uint32_t>(view + off::kViewKind, 9) == 0 && read_ptr(view + off::kViewTexture) == tex &&
                      cpu && cpu == source && shader && !read_ptr(tex + off::kTextureStreamed);
    if (!fine) {
        logline("CARRIER %d: unexpected layout, kind %u, view of its texture %d, descriptors %llX %llX %llX", p.index, read_as<uint32_t>(view + off::kViewKind, 9),
                read_ptr(view + off::kViewTexture) == tex, (unsigned long long)cpu, (unsigned long long)source, (unsigned long long)shader);
        return Pointed::No;
    }
    if (!write_views(g_gpu.games.Get(), texture, SIZE_T(cpu), shader == UINT64_MAX ? 0 : SIZE_T(shader))) return Pointed::No;
    if (texture) logline("CARRIER %d shows our copy of source %d%s", p.index, p.source->number, shader == UINT64_MAX ? "" : " (view was in use)");
    return Pointed::Yes;
}

// ------------------------------------------------------------------------------------------------
// every few frames, on the game's thread
// ------------------------------------------------------------------------------------------------
void forget_old_users(Place& p, double t) { std::erase_if(p.users, [t](const Place::User& u) { return t - u.seen > 5; }); }
bool used_by(const Place& p, int owner) { return std::any_of(p.users.begin(), p.users.end(), [owner](const Place::User& u) { return u.owner == owner; }); }
void leave(Place& p, int owner) { std::erase_if(p.users, [owner](const Place::User& u) { return u.owner == owner; }); }

bool busy(const Place& p, double t) { return p.source && (p.upload || !p.users.empty() || t - std::max(p.last_used, p.last_shown) < 2 || held(p, t)); }

// A place for another skin: an empty one, else the one that nobody has shown for the longest time.
Place* free_place(int owner, double t) {
    int alive = 0, npcs = 0;
    Place* best = nullptr;
    for (auto& p : g_places) {
        if (p.dead) continue;
        if (!load_carrier(p)) { p.dead = true; continue; }
        ++alive;
        forget_old_users(p, t);
        if (busy(p, t)) { npcs += p.for_npc; continue; }
        if (!best || (best->source && (!p.source || p.last_used < best->last_used))) best = &p;
    }
    return owner && npcs >= alive - kForHunter ? nullptr : best;
}

// The place that shows this skin the way this character should look. Characters with equal settings share one; whoever moves
// a slider first gets an own one.
Place* place_for(int owner, const std::shared_ptr<Source>& source, const skin::Settings& look, double t) {
    Place *own = nullptr, *same = nullptr, *left = nullptr;
    for (auto& p : g_places) {
        if (p.dead || p.source != source) continue;
        forget_old_users(p, t);
        if (used_by(p, owner)) own = &p;
        else if (p.look == look && (!same || same->users.empty())) same = &p;      // better one that is in use anyway
        else if (p.users.empty() && !held(p, t)) left = &p;
    }
    Place* p = own && (own->look == look || own->users.size() == 1) ? own : same ? same : left ? left : free_place(owner, t);
    const bool counted = p && (p == own || !p->users.empty() || (p->for_npc && busy(*p, t)));
    if (owner && p && !counted && !free_place(owner, t)) p = nullptr;     // an NPC's old copy nobody has now: only if NPCs may have one more
    if (own && own != p) { leave(*own, owner); own->for_npc |= !owner && !own->users.empty(); }
    if (!p) return nullptr;
    if (p->source != source) {
        logline("PLACE %d is for source %d now, for %s", p->index, source->number, owner ? "an NPC" : "the hunter");
        if (g_references_at) p->idle_references = std::min(p->idle_references, references(*p));
        p->source = source;
        p->done.reset();
        p->pointed = p->ready = false;
        p->for_npc = true;
        p->users.clear();
        ++p->generation;
    }
    if (!(p->look == look) || !p->done) { p->look = look; g_wake.notify_one(); }
    if (!owner) p->for_npc = false;
    else if (p->users.empty()) p->for_npc = true;
    if (used_by(*p, owner)) for (auto& u : p->users) { if (u.owner == owner) u.seen = t; }
    else p->users.push_back({owner, t});
    p->last_used = t;
    return p;
}

std::shared_ptr<Source> source_for(API::ManagedObject* holder, uintptr_t resource, const std::string& path, double t) {
    for (auto& s : g_sources) if (s->resource == resource && s->path == path) return s;
    if (text(call_obj(g_m.path, holder)) != path) return nullptr;       // another texture took the place of the one we knew
    static int count = 0;
    auto s = std::make_shared<Source>();
    s->number = ++count;
    s->path = path;
    s->kind = *kind_of(path);
    s->part = part_of(path);
    s->resource = resource;
    holder->add_ref();
    s->original = holder;
    s->first_seen = t;
    g_sources.push_back(s);
    logline("SOURCE %d is %s", s->number, path.c_str());
    return s;
}

void why(Source& s, const char* format, ...) {   // why this skin isn't read, once per reason
    char line[300];
    va_list a;
    va_start(a, format);
    vsnprintf(line, sizeof(line), format, a);
    va_end(a);
    if (s.stuck == line) return;
    s.stuck = line;
    logline("WAITING %d: %s", s.number, line);
}

// Reads the skin once the game has its big version loaded; again if a bigger one turns up later.
void look_for_pixels(Source& s, double t) {
    if (s.read) return;
    const Seen now = find_pixels(s.resource);
    if (now.texture != s.candidate.texture || now.d3d != s.candidate.d3d) { s.candidate = now; s.candidate_since = t; return; }
    if (t - s.candidate_since < 0.5) return;
    if (!now.d3d) { why(s, "the game's texture isn't in a readable state"); return; }
    auto r = std::make_unique<ReadBack>();
    if (!describe_d3d(now.d3d, &r->desc, r->from.GetAddressOf())) { why(s, "not a plain Direct3D texture"); return; }
    if (!games_device(now.d3d)) { why(s, "the game's texture doesn't say which device it is on"); return; }
    const int w = int(r->desc.Width), h = int(r->desc.Height), want = s.kind == Kind::Face ? 512 : 1024;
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
    logline("READ %d: %dx%d, %u mips, format %d%s", s.number, w, h, r->desc.MipLevels, int(r->desc.Format), now.texture == read_ptr(s.resource + off::kResourceTexture) ? " (small version)" : "");
    s.read = std::move(r);
}

bool showable(Place& p, double t) {   // the place's view is on our copy and that has its pixels
    if (!p.ready) return false;
    if (p.pointed) return true;
    if (t - p.last_shown < (held(p, t) ? 5.0 : 0.5)) return false;      // frames that still use the view must be done
    const auto r = point_carrier(p, p.texture.Get());
    if (r == Pointed::No) { p.dead = true; p.source.reset(); p.users.clear(); ++p.generation; }
    if (r != Pointed::Yes) return false;
    p.pointed = true;
    if (p.old) g_gpu.trash.push_back({now_s() + 5, std::move(p.old)});
    return true;
}

void put_on(API::ManagedObject* mesh, uint32_t mat, uint32_t tex, Place& p) {
    static bool checked = false;
    const int before = g_references_at && !checked ? references(p) : 0;
    g_m.set_texture->invoke(mesh, std::vector<void*>{arg(mat), arg(tex), p.ours});
    if (g_references_at && !checked) {
        checked = true;
        if (references(p) <= before) { g_references_at = 0; logline("REFERENCES don't change when a material takes a texture, going by time"); }
    }
}

struct Dressed {
    int shown = 0, waiting = 0, refused = 0;    // texture places with our copy, about to get it, and without room for one
    bool skin = false, body = false, known = false;   // skin was seen, a body's, and one whose knees, elbows and neck we know
    bool no_room = false;                       // refused was more than bumps
    bool ours = false;                          // some of our copies were on when we came
};

// Puts our copies on a character's meshes, or the game's own textures back.
// body_tone: an NPC's body tone from its last look, -1 = never looked, 0 = not known yet, kNoBody = only a face is seen.
constexpr float kNoBody = -2;
Dressed dress(const std::vector<API::ManagedObject*>& meshes, int owner, const Options& o, bool on, double t, float* body_tone = nullptr) {
    struct Path { std::string text; std::optional<Kind> kind; skin::Part part{}; };
    static std::unordered_map<uintptr_t, Path> paths;            // of the resources seen lately; no kind = not a skin
    static double paths_since = 0;
    if (t - paths_since > 20) { paths.clear(); paths_since = t; }
    uintptr_t our_resource[kPlaces];                   // looked up once: asking for every texture took most of the time
    for (int i = 0; i < kPlaces; ++i) our_resource[i] = native_of(g_places[i].ours);
    Dressed d;
    float tone = 0;
    const auto seen = [&](Kind k, skin::Part part) {
        d.skin |= k == Kind::Body || k == Kind::Face;
        d.body |= k == Kind::Body;
        d.known |= k == Kind::Body && part != skin::Part::Other;
    };
    std::lock_guard l(g_mutex);
    for (auto mesh : meshes) {
        const uint32_t nm = std::min(call_u32(g_m.mat_num, mesh), 64u);
        for (uint32_t i = 0; i < nm; ++i) {
            const uint32_t nt = std::min(call_u32(g_m.tex_num, mesh, {arg(i)}), 64u);
            for (uint32_t k = 0; k < nt; ++k) {
                const auto native = native_at(mesh, i, k);
                if (!native) continue;
                Place* now = nullptr;
                for (int j = 0; j < kPlaces; ++j) if (our_resource[j] == native) now = &g_places[j];
                std::shared_ptr<Source> source;
                if (now) {                             // shows one of our copies already
                    now->last_shown = t;
                    d.ours = true;
                    source = now->source;
                    if (!source) continue;
                    seen(source->kind, source->part);
                } else {
                    auto known = paths.find(native);
                    if (known != paths.end() && !known->second.kind) continue;
                    if (known != paths.end() && known->second.kind != Kind::Body && known->second.kind != Kind::Face && !(on && o.wants(*known->second.kind))) continue;
                    API::ManagedObject* holder = nullptr;
                    if (known == paths.end()) {
                        holder = call_obj(g_m.texture, mesh, {arg(i), arg(k)});
                        if (native_of(holder) != native) continue;
                        const std::string p = text(call_obj(g_m.path, holder));
                        known = paths.emplace(native, Path{p, kind_of(p), part_of(p)}).first;
                        if (!known->second.kind) continue;
                    }
                    const auto& path = known->second;
                    seen(*path.kind, path.part);
                    if (!on || !o.wants(*path.kind)) continue;
                    if (!holder) holder = call_obj(g_m.texture, mesh, {arg(i), arg(k)});
                    if (native_of(holder) != native) continue;
                    source = source_for(holder, native, path.text, t);
                    if (!source) { paths.erase(known); continue; }
                }
                const bool wanted = on && o.wants(source->kind);
                if (wanted && source->looked != t) {
                    source->looked = source->last_used = t;
                    look_for_pixels(*source, t);
                }
                auto look = look_of(o, source->kind, source->part);
                if (source->kind == Kind::Body) tone = source->tone;
                if (wanted && body_tone && source->kind == Kind::Face) {       // brightens like the body below it
                    if (!source->tone || *body_tone == 0 || *body_tone == -1) { ++d.waiting; continue; }
                    look.tone = *body_tone == kNoBody ? 1 : skin::tone_for(*body_tone, source->tone);
                }
                Place* want = wanted ? place_for(owner, source, look, t) : nullptr;
                if (want && want == now && now->pointed) { ++d.shown; continue; }
                if (want && want != now) {
                    if (showable(*want, t)) { put_on(mesh, i, k, *want); want->last_shown = t; ++d.shown; }
                    else ++d.waiting;                  // whatever it shows stays until then
                    continue;
                }
                if (want) ++d.waiting;                 // a bigger copy is about to take its place
                else if (wanted) { ++d.refused; d.no_room |= source->kind == Kind::Body || source->kind == Kind::Face; }
                if (!now) continue;
                if (!want) leave(*now, owner);
                g_m.set_texture->invoke(mesh, std::vector<void*>{arg(i), arg(k), source->original});
            }
        }
    }
    if (body_tone) *body_tone = !d.body ? kNoBody : tone || *body_tone < 0 ? tone : *body_tone;     // not asked for while switched off: the last one stays
    return d;
}

void leave_all(int owner) {
    std::lock_guard l(g_mutex);
    for (auto& p : g_places) leave(p, owner);
}

bool g_npc_copies = false;   // some place still has a copy for an NPC; game thread only

// Gives back what nobody has shown for a while: a copy with its bumps is up to 28 MB on the graphics card.
void tidy(double t) {
    static double next = 0;
    if (t < next) return;
    next = t + 2;
    std::lock_guard l(g_mutex);
    g_npc_copies = std::any_of(g_places.begin(), g_places.end(), [](const Place& p) { return p.source && p.for_npc && !p.dead; });
    for (auto& p : g_places) {
        if (g_references_at && p.ours) p.idle_references = std::min(p.idle_references, references(p));
        if (!p.source || p.dead || !g_references_at) continue;   // without a count somebody out of sight could still show it
        forget_old_users(p, t);
        if (!p.users.empty() || p.upload || held(p, t) || t - std::max(p.last_used, p.last_shown) < (p.for_npc ? 60 : 600)) continue;
        if ((p.pointed || p.old) && point_carrier(p, nullptr) != Pointed::Yes) continue;
        if (p.texture) g_gpu.trash.push_back({now_s() + 5, std::move(p.texture)});
        if (p.old) g_gpu.trash.push_back({now_s() + 5, std::move(p.old)});
        logline("PLACE %d is empty again", p.index);
        p.source.reset();
        p.done.reset();
        p.pointed = p.ready = p.fresh = false;
        ++p.generation;
    }
    std::erase_if(g_sources, [t](const std::shared_ptr<Source>& s) {
        if (s.use_count() > 1 || s->read || t - s->last_used < 60) return false;
        logline("SOURCE %d isn't needed any more", s->number);
        s->original->release();
        return true;
    });
}

void visit(const Config& c, double t) {   // the user's own hunter
    const double began = now_s();
    int menus = 0;
    const auto meshes = hunter_meshes(&menus);
    g_time_finding += (now_s() - began) * 1000;
    g_have_hunter = !meshes.empty();
    static int last_menus = 0, last_meshes = -1;
    if (menus != last_menus || (meshes.empty() != (last_meshes <= 0))) logline("HUNTER %d meshes, %d model(s) in menus", int(meshes.size()), menus);
    last_menus = menus;
    last_meshes = int(meshes.size());
    const auto d = dress(meshes, 0, c.hunter, c.hunter.enabled, t);
    const bool now = d.shown > 0 && !d.waiting;
    if (now != g_shown) logline(now ? "SHOWN on %d texture places" : "NOT SHOWN (%d)", d.shown);
    g_shown = now;
}

// ------------------------------------------------------------------------------------------------
// NPCs: those loaded are listed by name while their part of the menu is open; changed, face included, only where switched on
// ------------------------------------------------------------------------------------------------
struct Npc {                 // one that is in the world now
    std::string key, name;   // in English and as the game shows it, empty = it has none and stays out of this
    double visited = -1000;
    double full_until = 0;   // there was no room for all of it, so it is left alone until then
    float body_tone = -1;    // see dress
    bool named = false, there = false, skin = false, known = false, dressed = false, no_parts = false, logged = false;
    int asked = 0, shown = 0, waiting = 0, refused = 0;
};
std::map<uint32_t, Npc> g_npcs;                 // by NpcDef.ID; game thread only
std::vector<std::string> g_owners{"the hunter"};   // what the owner numbers stand for; game thread only
std::atomic<double> g_npc_menu{-10};            // when the menu last showed the list
std::atomic<bool> g_npcs_off{false};            // this version of the game doesn't have what we need
std::atomic<bool> g_npcs_seen{false};           // everybody here has been looked at once

struct Person { std::string key, name; bool here = false, skin = false, known = true; int waiting = 0, refused = 0; };
std::mutex g_people_mutex;
std::map<std::string, double> g_unfolded;       // whose sliders are on screen, and when they last were
std::shared_ptr<const std::vector<Person>> g_people = std::make_shared<std::vector<Person>>();

int owner_of(const std::string& key) {
    const auto i = std::find(g_owners.begin() + 1, g_owners.end(), key);
    if (i != g_owners.end()) return int(i - g_owners.begin());
    g_owners.push_back(key);
    return int(g_owners.size()) - 1;
}

// Sliders moved: a copy that only one character shows follows at once, without a look through its meshes.
void relook(const Config& c) {
    std::lock_guard l(g_mutex);
    for (auto& p : g_places) {
        if (!p.source || p.users.size() != 1) continue;
        const int owner = p.users[0].owner;
        const auto o = owner ? c.npc(g_owners[owner]) : c.hunter;
        if (!o.wants(p.source->kind)) continue;
        const float tone = p.look.tone;
        p.look = look_of(o, p.source->kind, p.source->part);
        p.look.tone = tone;
    }
    g_wake.notify_one();
}

struct NpcMethods {
    API::Method *find, *valid, *object, *name, *name_id, *message;
    API::Method *entities, *ready, *core, *visual, *body_ready, *bodies, *face, *equip, *armor;      // more ways to its body and face
    API::Method *copy_of, *main_of, *id_of;      // the outfit editors' own copies of Alma, Gemma and Erik
    uint32_t list = 0;
    bool parts = false, copies = false;
} g_n{};
std::map<uint32_t, uint32_t> g_stands_for;       // the id of such a copy -> the id of the person

bool lookup_npcs() {
    auto tdb = API::get()->tdb();
    bool ok = true;
    auto get = [&](const char* type, const char* name) {
        auto t = tdb->find_type(type);
        auto m = t ? t->find_method(name) : nullptr;
        if (!m) { ok = false; logline("MISSING %s.%s", type, name); }
        return m;
    };
    g_n.find = get("app.NpcManager", "findNpcInfo_NpcId(System.Int32)");
    g_n.valid = get("app.cNpcManageInfo", "get_CharacterValid");
    g_n.object = get("app.cNpcManageInfo", "get_Object");
    g_n.name = get("app.NpcUtil", "getNpcName");
    g_n.name_id = get("app.NpcUtil", "getNpcNameId");
    g_n.message = get("via.gui.message", "get(System.Guid, via.Language)");
    auto t = tdb->find_type("app.NpcManager");
    auto f = t ? t->find_field("_NpcIDList_CharacterValid") : nullptr;
    if (!f) { ok = false; logline("MISSING app.NpcManager._NpcIDList_CharacterValid"); }
    else g_n.list = f->get_offset_from_base();
    const bool needed = ok && g_n.list >= 0x10 && g_n.list < 0x1000;
    ok = true;
    g_n.entities = get("app.cNpcManageInfo", "get_EntityManager");
    g_n.ready = get("app.NpcEntityManager", "get_EntityReady");
    g_n.core = get("app.NpcEntityManager", "get_EntityCore");
    g_n.visual = get("app.cNpcControllerEntityCore", "get_VisualController");
    g_n.body_ready = get("app.mcNpcVisualController", "isBodyReady");
    g_n.bodies = get("app.mcNpcVisualController", "get_BodyObjects");
    g_n.face = get("app.mcNpcVisualController", "get_FaceObject");
    g_n.equip = get("app.mcNpcVisualController", "get_HunterEquip");
    g_n.armor = get("app.mcNpcVisualController", "getArmorObject");
    g_n.parts = ok;
    ok = true;
    g_n.copy_of = get("app.NpcUtil", "getNpcIdFromUniqueVisual");
    g_n.main_of = get("app.NpcUtil", "getMainNpcIdFromUniqueVisual");
    g_n.id_of = get("app.NpcDef", "getIDFromFixed");
    g_n.copies = ok;
    return needed;
}

// The game's text without its <tags>; nothing if it stands in for a missing one.
std::string plain(const std::string& s) {
    std::string out;
    bool tag = false;
    for (char c : s) { if (c == '<') tag = true; if (!tag && (unsigned char)c >= 32) out += c; if (c == '>') tag = false; }
    while (!out.empty() && out.back() == ' ') out.pop_back();
    while (!out.empty() && out.front() == ' ') out.erase(0, 1);
    return out.empty() || out[0] == '#' || out.size() > 80 ? std::string() : out;
}

// The outfit editors don't show the person from the camp but a copy with an id of its own and without a name. The game
// itself knows whose copy it is.
void find_copies() {
    const auto id = [](API::Method* m, uint32_t who) {
        const auto fixed = m->invoke(nullptr, std::vector<void*>{arg(who)});
        int32_t out = -1;
        if (fixed.exception_thrown || fixed.dword == 4 /* nobody */) return out;
        const auto r = g_n.id_of->invoke(nullptr, std::vector<void*>{arg(fixed.dword), &out});
        return r.exception_thrown || !r.byte ? -1 : out;
    };
    for (uint32_t who = 2; who < 10; ++who) {    // app.NpcDef.UNIQUE_VISUAL_Fixed: 2 to 4 so far, the others give nobody
        const int copy = id(g_n.copy_of, who), person = id(g_n.main_of, who);
        if (copy < 0 || person < 0 || copy == person || copy >= 100000 || person >= 100000) continue;
        g_stands_for[copy] = person;
        logline("NPC %d is the outfit editor's copy of %d", copy, person);
    }
}

void name_npc(uint32_t id, Npc& n) {
    if (const auto i = g_stands_for.find(id); i != g_stands_for.end()) id = i->second;
    n.name = plain(text(call_obj(g_n.name, nullptr, {arg(id)})));
    n.named = !n.name.empty() || ++n.asked >= 5;      // the game's texts may still be loading
    if (n.name.empty()) return;
    auto r = g_n.name_id->invoke(nullptr, std::vector<void*>{arg(id)});
    if (!r.exception_thrown) {
        alignas(16) uint8_t guid[16];
        memcpy(guid, r.bytes.data(), 16);
        if (std::any_of(guid, guid + 16, [](uint8_t b) { return b != 0; })) n.key = plain(text(call_obj(g_n.message, nullptr, {guid, arg(1 /* English */)})));
    }
    if (n.key.empty()) n.key = n.name;
}

API::ManagedObject* npc_info(API::ManagedObject* manager, uint32_t id) {      // nothing while it isn't fully there
    auto info = manager ? call_obj(g_n.find, manager, {arg(id)}) : nullptr;
    return info && g_n.valid->invoke(info, std::vector<void*>{}).byte ? info : nullptr;
}

void refresh_npcs() {        // who is in the world now
    std::vector<uint32_t> ids;
    if (auto manager = API::get()->get_managed_singleton("app.NpcManager")) {
        const auto list = read_ptr((uintptr_t)manager + g_n.list), array = list ? read_ptr(list + 0x10) : 0;      // ace.cLimitedArray: array, length
        const uint32_t n = array ? std::min({read_as<uint32_t>(list + 0x18, 0), read_as<uint32_t>(array + off::kArrayCount, 0), 1000u}) : 0;
        ids.resize(n);
        if (n && !read_mem(ids.data(), array + off::kArrayData, size_t(n) * 4)) ids.clear();
        for (const auto& [copy, person] : g_stands_for) if (npc_info(manager, copy)) ids.push_back(copy);
    }
    std::set<uint32_t> now(ids.begin(), ids.end());
    std::erase_if(g_npcs, [&](const auto& x) { return !now.count(x.first); });
    for (auto id : now) if (id < 100000) g_npcs[id];
}

struct { uint32_t id = 0; std::vector<API::ManagedObject*> meshes; bool there = false; } g_look_at;

void look_at_npc() {         // the meshes of g_look_at.id
    g_look_at.meshes.clear();
    g_look_at.there = false;
    auto& n = g_npcs[g_look_at.id];
    if (!n.named) name_npc(g_look_at.id, n);
    if (n.name.empty()) return;
    auto manager = API::get()->get_managed_singleton("app.NpcManager");
    auto info = npc_info(manager, g_look_at.id);
    if (!info) return;
    g_look_at.there = true;
    Walk walk;
    walk.add(call_obj(g_n.object, info));
    if (g_n.parts && !n.no_parts) {              // what isn't below the NPC itself
        auto ask = [&](API::Method* m, API::ManagedObject* self, const std::vector<void*>& args = {}) {
            reframework::InvokeRet r{};
            if (!self || n.no_parts) return r;
            r = m->invoke(self, args);
            if (r.exception_thrown) { r = {}; n.no_parts = true; logline("NPC %s: its parts can't be asked for", n.key.c_str()); }
            return r;
        };
        auto object = [](const reframework::InvokeRet& r) { return (API::ManagedObject*)r.ptr; };
        auto entities = object(ask(g_n.entities, info));
        if (ask(g_n.ready, entities).byte) {
            auto visual = object(ask(g_n.visual, object(ask(g_n.core, entities))));
            if (ask(g_n.body_ready, visual).byte) {
                if (const auto list = (uintptr_t)object(ask(g_n.bodies, visual))) {                    // List<GameObject>: array, size
                    const auto items = read_ptr(list + 0x10);
                    const uint32_t count = items ? std::min({read_as<uint32_t>(list + 0x18, 0), read_as<uint32_t>(items + off::kArrayCount, 0), 32u}) : 0;
                    for (uint32_t i = 0; i < count; ++i) walk.add((API::ManagedObject*)read_ptr(items + off::kArrayData + i * 8));
                }
                walk.add(object(ask(g_n.face, visual)));
                if (object(ask(g_n.equip, visual))) for (uint32_t p = 0; p < 6; ++p) walk.add(object(ask(g_n.armor, visual, {arg(p)})));
            }
        }
    }
    g_look_at.meshes = walk.meshes(600);
}

// For the menu: who is loaded and shows skin, everybody whose settings were changed, wherever they are, and whose sliders
// are on screen.
void list_people(const Config& c, double t) {
    std::map<std::string, Person> people;
    static std::map<std::string, std::string> names;      // as the game shows them, for those who are away
    for (const auto& [id, n] : g_npcs) if (!n.key.empty()) names[n.key] = n.name;
    const auto add = [&](const std::string& key) { const auto i = names.find(key); people[key] = {key, i == names.end() ? key : i->second}; };
    for (const auto& [key, o] : c.npcs) if (!(o == npc_defaults())) add(key);
    {
        std::lock_guard l(g_people_mutex);
        std::erase_if(g_unfolded, [t](const auto& x) { return t - x.second > 1; });
        for (const auto& [key, when] : g_unfolded) add(key);
    }
    for (const auto& [id, n] : g_npcs) {
        if (n.key.empty() || (!n.skin && !people.count(n.key))) continue;
        auto& p = people[n.key];
        if (!p.here) { p.known = false; p.key = n.key; p.name = n.name; }
        p.here = true;
        p.skin |= n.skin;
        p.known |= n.known;
        p.waiting += n.waiting;
        p.refused += n.refused;
    }
    auto list = std::make_shared<std::vector<Person>>();
    for (auto& [key, p] : people) { if (!p.skin) p.known = true; list->push_back(std::move(p)); }
    std::sort(list->begin(), list->end(), [](const Person& a, const Person& b) { return a.name != b.name ? a.name < b.name : a.key < b.key; });
    std::lock_guard l(g_people_mutex);
    g_people = std::move(list);
}

void npc_step(const Config& c, double t) {      // at most one NPC per frame
    static int state = 0;                       // 0 not looked up, 1 ready
    static double next = 0, refresh = 0, publish = 0, report = 0, sum = 0, worst = 0;
    static int count = 0, last_here = -1, last_body = -1;
    if (g_npcs_off || t < next) return;
    const bool listing = c.npcs_on && t - g_npc_menu < 1;
    bool on = false;
    for (const auto& [key, o] : c.npcs) on |= c.changes(key);
    // one that left while changed may come back switched off: it needs its own textures then
    if (!listing && !on && !g_npc_copies && std::none_of(g_npcs.begin(), g_npcs.end(), [](const auto& x) { return x.second.dressed; })) { g_npcs.clear(); g_npcs_seen = false; return; }
    if (!state) {
        if (!lookup_npcs()) { g_npcs_off = true; logline("NPCS can't be changed in this version of the game"); return; }
        state = 1;
    }
    if (t >= refresh) {
        refresh = t + 1;
        if (guarded(refresh_npcs)) { g_npcs_off = true; logline("NPCS stopped: memory fault in the list"); return; }
        if (g_n.copies && !g_npcs.empty()) {      // once, when the game has loaded what it needs to answer
            g_n.copies = false;
            if (guarded(find_copies)) { g_stands_for.clear(); logline("NPCS: memory fault while asking for the editors' copies"); }
        }
        int body = 0;
        for (const auto& [id, n] : g_npcs) body += n.skin;
        if (std::abs(int(g_npcs.size()) - last_here) > 3 || std::abs(body - last_body) > 3) { last_here = int(g_npcs.size()); last_body = body; logline("NPCS %d here, skin seen on %d", last_here, body); }
    }
    if (listing && t >= publish) {
        publish = t + 0.25;
        list_people(c, t);
        if (std::all_of(g_npcs.begin(), g_npcs.end(), [](const auto& x) { return x.second.visited > 0; })) g_npcs_seen = true;
    }
    // whose turn it is: the one that has waited longest beyond its time
    uint32_t pick = 0;
    double late = 0;
    for (const auto& [id, n] : g_npcs) {
        const bool wanted = !n.key.empty() && c.changes(n.key);
        if (n.named && n.key.empty()) continue;
        double every = 4;                       // only looked at, for the list
        if (wanted) every = 0.3;
        else if (n.dressed) every = n.there ? 0 : 1;      // switched off: its own textures back now
        else if (!listing && n.named) continue;
        const double l = t - n.visited - every;
        if (l >= 0 && l + 1e-9 >= late) { late = l + 1e-9; pick = id; }
    }
    if (late <= 0) return;
    const double began = now_s();
    g_look_at.id = pick;
    if (guarded(look_at_npc)) { g_npcs_off = true; logline("NPCS stopped: memory fault at %u", pick); return; }
    auto& n = g_npcs[pick];
    n.visited = t;
    n.there = g_look_at.there;
    n.shown = n.waiting = n.refused = 0;
    if (!n.key.empty() && g_look_at.there) {
        const auto o = c.npc(n.key);
        const int owner = owner_of(n.key);
        bool wear = c.changes(n.key);
        const bool full = wear && t < n.full_until;
        if (full) wear = false;
        auto d = dress(g_look_at.meshes, owner, o, wear, t, &n.body_tone);
        if (wear && d.no_room) {                 // a body without its face, or the other way round, would show at the neck
            wear = false;
            n.full_until = t + 3;
            d = dress(g_look_at.meshes, owner, o, false, t, &n.body_tone);
            leave_all(owner);
            d.refused = 1;
        }
        if (full) d.refused = 1;
        n.dressed = wear && (d.shown || d.ours);
        n.skin = d.skin;
        n.known = d.known;
        n.shown = d.shown;
        n.waiting = d.waiting;
        n.refused = d.refused;
        if (d.skin && !n.logged) { n.logged = true; logline("NPC %u %s: %d meshes, skin%s", pick, n.key.c_str(), int(g_look_at.meshes.size()), d.known ? "" : d.body ? " of an unknown layout" : " only of the face"); }
        if (d.refused) { static double told = -100; if (t - told > 30) { told = t; logline("NO ROOM for %s", n.key.c_str()); } }
    }
    const double ms = (now_s() - began) * 1000;
    next = t + ms * 0.05;                       // at most about 2 % of the time
    sum += ms;
    worst = std::max(worst, ms);
    ++count;
    if (t > report) {
        if (report > 0) logline("TIME per NPC: %.2f ms on average, %.2f ms at most, %d looks", sum / count, worst, count);
        report = t + 60;
        sum = worst = 0;
        count = 0;
    }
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
    static std::shared_ptr<const Config> last;
    const double t = now_s();
    if (g_failed || (!state && t < next)) return;
    const auto c = config();
    if (state) {
        if (c != last) {
            relook(*c);
            if (last && c->hunter.enabled != last->hunter.enabled) next = t;
            last = c;
        }
        npc_step(*c, t);
        tidy(t);
        if (t < next) return;
    }
    next = t + std::clamp(typical * 0.1, 0.2, 1.0);   // at most about 1 % of the time
    if (!renderer_ready()) return;
    if (!state) {
        if (!lookup()) { fail("this version of the game isn't supported"); return; }
        state = 1;
        int loaded = 0;
        for (auto& p : g_places) loaded += load_carrier(p);
        logline("READY, %d of %d developer textures, references %s, %.1f ms", loaded, kPlaces, g_references_at ? "readable" : "not readable", (now_s() - t) * 1000);
        return;
    }
    const double began = now_s();
    visit(*c, t);
    const double ms = (now_s() - began) * 1000;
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
    void (*igPushStyleColor_U32)(int, uint32_t);          // these two may be missing, then the text stays white
    void (*igPopStyleColor)(int);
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
    g_menu.igPushStyleColor_U32 = (decltype(g_menu.igPushStyleColor_U32))GetProcAddress(h, "igPushStyleColor_U32");
    g_menu.igPopStyleColor = (decltype(g_menu.igPopStyleColor))GetProcAddress(h, "igPopStyleColor");
    GET(igTreeNode_Str); GET(igTreePop); GET(igCheckbox); GET(igSliderInt); GET(igSetNextItemWidth); GET(igTextUnformatted); GET(igButton); GET(igGetVersion); GET(igGetFontSize); GET(igBeginDisabled); GET(igEndDisabled);
#undef GET
    if (ok && strncmp(g_menu.igGetVersion(), "1.92.", 5) != 0) { logline("MENU unknown version %s", g_menu.igGetVersion()); ok = false; }
    return ok;
}

void sliders(Options& o, bool hunter, bool known) {   // known: the skin's knees and elbows are where we know them
    auto slider = [](const char* name, int* v, bool idle) {
        g_menu.igBeginDisabled(idle);
        g_menu.igSetNextItemWidth(g_menu.igGetFontSize() * 14);
        g_menu.igSliderInt(name, v, 0, 100, "%d%%", 16 /* ImGuiSliderFlags_AlwaysClamp */);
        g_menu.igEndDisabled();
    };
    slider("Knees", &o.knees, !known);
    slider("Elbows", &o.elbows, !known);
    slider("Smoothing", &o.smoothing, false);
    slider("Brightness", &o.brightness, false);
    slider("Soften bumps", &o.bumps, false);
    if (hunter) {
        g_menu.igCheckbox("Exclude face", &o.exclude_face);
        slider("Neck fade", &o.fade, !o.fades());            // greyed out while the body has nothing to fade into the neck
    }
    for (int* v : {&o.knees, &o.elbows, &o.smoothing, &o.brightness, &o.bumps, &o.fade}) *v = std::clamp(*v, 0, 100);
}
void say(const char* s) { g_menu.igTextUnformatted(s, nullptr); }

constexpr uint32_t kGreen = 0xFF8CE673, kAmber = 0xFF40B0FF;      // ABGR
template <class F> void coloured(uint32_t colour, F&& draw) {      // 0 = as usual
    const bool can = colour && g_menu.igPushStyleColor_U32 && g_menu.igPopStyleColor;
    if (can) g_menu.igPushStyleColor_U32(0 /* text */, colour);
    draw();
    if (can) g_menu.igPopStyleColor(1);
}

void draw_npcs(Config& c) {
    if (!g_menu.igTreeNode_Str("NPCs")) return;
    g_menu.igCheckbox("Enabled", &c.npcs_on);
    std::shared_ptr<const std::vector<Person>> people = std::make_shared<std::vector<Person>>();
    if (c.npcs_on) {
        g_npc_menu = now_s();
        { std::lock_guard l(g_people_mutex); people = g_people; }
        if (g_npcs_off) say("Not available, see reframework/data/HunterSkinFix/log.txt");
        else if (!g_npcs_seen) say("Looking for NPCs nearby...");
        else if (people->empty()) say("No NPC nearby");
    }
    for (const auto& p : *people) {
        Options o = c.npc(p.key);
        const Options before = o;
        const bool no_room = p.here && p.skin && c.changes(p.key) && p.refused;
        bool unfolded = false;
        coloured(no_room ? kAmber : o.enabled ? kGreen : 0, [&] {             // whoever is changed stands out
            unfolded = g_menu.igTreeNode_Str((p.name + (no_room ? " (on, no room)" : o.enabled ? " (on)" : "") + "###" + p.key).c_str());
        });
        if (!unfolded) continue;
        { std::lock_guard l(g_people_mutex); g_unfolded[p.key] = now_s(); }
        g_menu.igCheckbox("Enabled", &o.enabled);
        sliders(o, false, p.known);
        if (g_menu.igButton("Defaults", {0, 0})) { const bool e = o.enabled; o = npc_defaults(); o.enabled = e; }
        if (!p.here) say("Not nearby");
        else if (!p.skin) say("No skin showing right now");
        else if (no_room) coloured(kAmber, [] { say("No room left, switch another NPC off"); });
        else if (c.changes(p.key) && p.waiting) say("Preparing the skin...");
        g_menu.igTreePop();
        if (!(o == before)) c.npcs[p.key] = o;
    }
    g_menu.igTreePop();
}

void draw_menu(REFImGuiFrameCbData*) {
    static auto saved = config();
    static double changed_at = 0;
    const auto shown = config();
    Config c = *shown;
    if (g_menu.igTreeNode_Str("Hunter Skin Fix")) {
        Options& o = c.hunter;
        g_menu.igCheckbox("Enabled", &o.enabled);
        sliders(o, true, true);
        if (g_menu.igButton("Defaults", {0, 0})) { const bool e = o.enabled; o = {}; o.enabled = e; }
        if (g_failed) say("Stopped, see reframework/data/HunterSkinFix/log.txt");
        else if (o.enabled && !g_have_hunter) say("Waiting for your hunter");
        else if (o.enabled && !g_shown) say("Preparing the skin...");
        draw_npcs(c);
        g_menu.igTreePop();
    }
    if (!(c == *shown)) {
        std::lock_guard l(g_config_mutex);
        g_config = std::make_shared<Config>(std::move(c));
        changed_at = now_s();
    }
    const auto now = config();
    if (now != saved && now_s() - changed_at > 0.5) { if (!(*now == *saved)) save_config(*now); saved = now; }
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
    for (int i = 0; i < kPlaces; ++i) g_places[i].index = i;
    load_config();
    auto f = param->functions;
    if (!f->on_pre_application_entry("UpdateBehavior", tick) || !f->on_present(on_present)) { logline("STOP REFramework refused the callbacks"); return false; }
    if (!load_menu() || !f->on_imgui_draw_ui || !f->on_imgui_draw_ui(draw_menu)) logline("MENU not available, the settings file still works");
    f->log_info("[%s] %s loaded", kName, kVersion);
    return true;
}
