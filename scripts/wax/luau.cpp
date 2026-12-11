// Veil WaX's Luau analyser (built to WebAssembly by scripts/wax/build-luau.mjs): type and lint diagnostics,
// type-aware completions and hover types for one script, with Roblox's API loaded from a definitions file.
// Everything is answered as JSON. Nothing here runs code.
#include "Luau/Autocomplete.h"
#include "Luau/AstQuery.h"
#include "Luau/BuiltinDefinitions.h"
#include "Luau/Common.h"
#include "Luau/Compiler.h"
#include "Luau/Frontend.h"
#include "Luau/ToString.h"
#include "Luau/TypeInfer.h"

#include <unordered_map>
#include <unordered_set>
#include <vector>

#include <memory>

LUAU_FASTINT(LuauTarjanChildLimit)
#include <string>

namespace
{
const Luau::ModuleName MAIN = "main";

// The open script is MAIN. Project files the analyser was given (wax_project) are modules named by their path, so
// require("lib/state") gets lib/state's real type instead of any; JS resolves each require and passes the links.
struct Files : Luau::FileResolver
{
    std::string source;
    std::unordered_map<std::string, std::string> modules;              // path -> source
    std::unordered_map<std::string, std::string> links;                // from + '\x1f' + spec -> path
    std::optional<Luau::SourceCode> readSource(const Luau::ModuleName& name) override
    {
        if (name == MAIN)
            return Luau::SourceCode{source, Luau::SourceCode::Script};
        auto it = modules.find(name);
        if (it == modules.end())
            return std::nullopt;
        return Luau::SourceCode{it->second, Luau::SourceCode::Module};
    }
    std::optional<Luau::ModuleInfo> resolveModule(const Luau::ModuleInfo* context, Luau::AstExpr* expr, const Luau::TypeCheckLimits&) override
    {
        auto* str = expr ? expr->as<Luau::AstExprConstantString>() : nullptr;
        if (!str || !context)
            return std::nullopt;
        auto it = links.find(context->name + '\x1f' + std::string(str->value.data, str->value.size));
        if (it == links.end())
            return std::nullopt;
        return Luau::ModuleInfo{it->second};
    }
    std::string getHumanReadableModuleName(const Luau::ModuleName& name) const override
    {
        return name;
    }
};

struct Configs : Luau::ConfigResolver
{
    Luau::Config config;
    Configs()
    {
        config.mode = Luau::Mode::Nonstrict;
        config.enabledLint.warningMask = ~0ull;
        config.enabledLint.disableWarning(Luau::LintWarning::Code_UnknownGlobal);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_SameLineStatement);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_LocalShadow);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_ImplicitReturn);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_MultiLineStatement);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_LocalUnused);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_FunctionUnused);
        config.enabledLint.disableWarning(Luau::LintWarning::Code_ImportUnused);
    }
    const Luau::Config& getConfig(const Luau::ModuleName&, const Luau::TypeCheckLimits&) const override
    {
        return config;
    }
};


// game:GetService("Players") is a Players, Instance.new("Part") a Part, FindFirstChildWhichIsA("Model") a Model?:
// the class named by the first argument, when it is a string literal. (luau-lsp does the same; this is our own,
// smaller version, for the old solver only.)
struct ClassFromArgument final : Luau::MagicFunction
{
    const std::unordered_set<std::string>* names; // null: any class
    bool optional;
    const char* invalid;
    ClassFromArgument(const std::unordered_set<std::string>* names, bool optional, const char* invalid)
        : names(names)
        , optional(optional)
        , invalid(invalid)
    {
    }
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker& checker, const Luau::ScopePtr&, const Luau::AstExprCall& call, Luau::WithPredicate<Luau::TypePackId>) override
    {
        if (call.args.size < 1)
            return std::nullopt;
        auto* str = call.args.data[0]->as<Luau::AstExprConstantString>();
        if (!str)
            return std::nullopt;
        std::string name(str->value.data, str->value.size);
        std::optional<Luau::TypeFun> fun = checker.globalScope->lookupType(name);
        if ((names && !names->count(name)) || !fun || !fun->typeParams.empty() || !fun->typePackParams.empty())
        {
            checker.reportError(Luau::TypeError{str->location, Luau::GenericError{std::string(invalid) + " '" + name + "'"}});
            return std::nullopt;
        }
        Luau::TypeArena& arena = *checker.currentModule->internalTypes;
        Luau::TypeId ty = Luau::follow(fun->type);
        if (optional)
            ty = Luau::makeOption(checker.builtinTypes, arena, ty);
        return Luau::WithPredicate<Luau::TypePackId>{arena.addTypePack({ty})};
    }
    bool infer(const Luau::MagicFunctionCallContext&) override
    {
        return false;
    }
};

std::unordered_set<std::string> services, creatable, classes;

std::unordered_set<std::string> lines(const char* text)
{
    std::unordered_set<std::string> out;
    std::string cur;
    for (const char* p = text; *p; p++)
        if (*p == '\n')
        {
            if (!cur.empty())
                out.insert(cur);
            cur.clear();
        }
        else
            cur += *p;
    if (!cur.empty())
        out.insert(cur);
    return out;
}

void attach(Luau::GlobalTypes& globals)
{
    auto method = [&](const char* type, const char* name, std::shared_ptr<Luau::MagicFunction> magic, const char* tag)
    {
        auto t = globals.globalScope->lookupType(type);
        if (!t)
            return;
        auto* ext = Luau::getMutable<Luau::ExternType>(t->type);
        if (!ext)
            return;
        auto it = ext->props.find(name);
        if (it == ext->props.end() || !it->second.readTy || !Luau::get<Luau::FunctionType>(*it->second.readTy))
            return;
        Luau::attachMagicFunction(*it->second.readTy, std::move(magic));
        Luau::attachTag(*it->second.readTy, tag);
    };
    method("ServiceProvider", "GetService", std::make_shared<ClassFromArgument>(&services, false, "Unknown service"), "Services");
    method("ServiceProvider", "FindService", std::make_shared<ClassFromArgument>(&services, true, "Unknown service"), "Services");
    for (const char* n : {"FindFirstChildWhichIsA", "FindFirstChildOfClass", "FindFirstAncestorWhichIsA", "FindFirstAncestorOfClass"})
        method("Instance", n, std::make_shared<ClassFromArgument>(&classes, true, "Unknown class"), "ClassNames");
    if (auto inst = globals.globalScope->lookup(Luau::AstName("Instance")))
        if (auto* table = Luau::getMutable<Luau::TableType>(Luau::follow(*inst)))
            if (auto it = table->props.find("new"); it != table->props.end() && it->second.readTy && Luau::get<Luau::FunctionType>(*it->second.readTy))
            {
                Luau::attachMagicFunction(*it->second.readTy, std::make_shared<ClassFromArgument>(&creatable, false, "Can't create"));
                Luau::attachTag(*it->second.readTy, "CreatableInstances");
            }
}

Files files;
Configs configs;
std::unique_ptr<Luau::Frontend> frontend;
std::string out;

void json(std::string& s, std::string_view v)
{
    s += '"';
    for (unsigned char c : v)
    {
        if (c == '"' || c == '\\')
            (s += '\\') += char(c);
        else if (c == '\n')
            s += "\\n";
        else if (c == '\t')
            s += "\\t";
        else if (c < 0x20)
        {
            char buf[8];
            snprintf(buf, sizeof(buf), "\\u%04x", c);
            s += buf;
        }
        else
            s += char(c);
    }
    s += '"';
}

void location(std::string& s, const Luau::Location& l)
{
    s += "\"from\":[" + std::to_string(l.begin.line) + "," + std::to_string(l.begin.column) + "],\"to\":[" + std::to_string(l.end.line) + "," +
         std::to_string(l.end.column) + "]";
}

void update(const char* source)
{
    if (files.source != source)
    {
        files.source = source;
        frontend->markDirty(MAIN);
    }
}

Luau::ToStringOptions short_()
{
    Luau::ToStringOptions o;
    o.exhaustive = false;
    o.maxTableLength = 12;
    o.maxTypeLength = 160;
    o.useLineBreaks = false;
    return o;
}
} // namespace

// Loads Roblox's definitions once. Returns null, or why it failed.
// services and creatable: newline-separated class names from the definitions' metadata.
extern "C" const char* wax_init(const char* definitions, const char* serviceNames, const char* creatableNames)
{
    services = lines(serviceNames);
    creatable = lines(creatableNames);
    // As luau-lsp does: Roblox's definitions need more room than the default.
    if (FInt::LuauTarjanChildLimit > 0 && FInt::LuauTarjanChildLimit < 15000)
        FInt::LuauTarjanChildLimit.value = 15000;

    Luau::FrontendOptions options;
    options.retainFullTypeGraphs = true;
    options.runLintChecks = true;
    // The old solver, as luau-lsp runs Roblox's definitions: the new one gives up on a file this size.
    frontend = std::make_unique<Luau::Frontend>(Luau::SolverMode::Old, &files, &configs, options);
    Luau::LoadDefinitionFileResult r;
    for (Luau::GlobalTypes* globals : {&frontend->globals, &frontend->globalsForAutocomplete})
    {
        Luau::unfreeze(globals->globalTypes);
        Luau::registerBuiltinGlobals(*frontend, *globals);
        r = frontend->loadDefinitionFile(*globals, globals->globalScope, definitions, "@roblox", false, globals == &frontend->globalsForAutocomplete);
        if (r.success)
            attach(*globals);
        Luau::freeze(globals->globalTypes);
        if (!r.success)
            break;
    }
    if (r.success)
    {
        for (auto& [name, fun] : frontend->globals.globalScope->exportedTypeBindings)
            if (Luau::get<Luau::ExternType>(Luau::follow(fun.type)))
                classes.insert(name);
        return nullptr;
    }
    out = "The Roblox definitions didn't load:";
    for (auto& e : r.parseResult.errors)
        out += "\n" + std::to_string(e.getLocation().begin.line + 1) + ": " + e.getMessage();
    if (r.module)
        for (auto& e : r.module->errors)
            out += "\n" + std::to_string(e.location.begin.line + 1) + ": " + Luau::toString(e);
    return out.c_str();
}

// Compiles one script to raw Luau bytecode (version 14, types 3, -O2 -g0), matching `luau-compile`.
// Returns a pointer into a static buffer; read wax_compile_len() bytes. Null on error, with
// wax_compile_err() explaining why.
static std::string g_compiled;
static std::string g_compileErr;
extern "C" const char* wax_compile(const char* source, int len)
{
    try
    {
        Luau::CompileOptions opt;
        opt.optimizationLevel = 2;
        opt.debugLevel = 0;
        g_compiled = Luau::compile(std::string(source, size_t(len)), opt);
        g_compileErr.clear();
        return g_compiled.data();
    }
    catch (const std::exception& e)
    {
        g_compiled.clear();
        g_compileErr = e.what();
        return nullptr;
    }
}
extern "C" int wax_compile_len()
{
    return int(g_compiled.size());
}
// Same, as lowercase hex: cwrap returns it as a JS string, so the browser needs no memory access.
extern "C" const char* wax_compile_hex(const char* source, int len)
{
    static std::string hex;
    try
    {
        Luau::CompileOptions opt;
        opt.optimizationLevel = 2;
        opt.debugLevel = 1; // line numbers and function names, so errors say where (lib/util:12: …)
        std::string bc = Luau::compile(std::string(source, size_t(len)), opt);
        static const char* D = "0123456789abcdef";
        hex.resize(bc.size() * 2);
        for (size_t i = 0; i < bc.size(); i++)
        {
            unsigned char c = (unsigned char)bc[i];
            hex[2 * i] = D[c >> 4];
            hex[2 * i + 1] = D[c & 15];
        }
        g_compileErr.clear();
    }
    catch (const std::exception& e)
    {
        hex.clear();
        g_compileErr = e.what();
    }
    return hex.c_str();
}
extern "C" const char* wax_compile_err()
{
    return g_compileErr.c_str();
}

// Strict (1) or nonstrict (0) checking, as `--!strict` would set it.
extern "C" void wax_mode(int strict)
{
    Luau::Mode mode = strict ? Luau::Mode::Strict : Luau::Mode::Nonstrict;
    if (configs.config.mode == mode)
        return;
    configs.config.mode = mode;
    frontend->markDirty(MAIN);
    for (auto& [name, src] : files.modules)
        frontend->markDirty(name);
}

// Diagnostics as JSON, for one module of a check (errors of the modules it requires are theirs, not its).
static void report(const Luau::CheckResult& r, const Luau::ModuleName& name)
{
    bool first = true;
    auto item = [&](const char* severity, const std::string& code, const std::string& message, const Luau::Location& l)
    {
        if (!first)
            out += ",";
        first = false;
        out += "{\"severity\":\"";
        out += severity;
        out += "\",\"code\":";
        json(out, code);
        out += ",\"message\":";
        json(out, message);
        out += ",";
        location(out, l);
        out += "}";
    };
    for (auto& e : r.errors)
    {
        if (!e.moduleName.empty() && e.moduleName != name)
            continue;
        bool syntax = Luau::get_if<Luau::SyntaxError>(&e.data) != nullptr;
        item("error", syntax ? "syntax" : "type", Luau::toString(e), e.location);
    }
    for (auto& w : r.lintResult.errors)
        item("error", Luau::LintWarning::getName(w.code), w.text, w.location);
    for (auto& w : r.lintResult.warnings)
        item("warning", Luau::LintWarning::getName(w.code), w.text, w.location);
}

static const char* checked(const Luau::ModuleName& name)
{
    out = "[";
    try
    {
        Luau::CheckResult r = frontend->check(name);
        report(r, name);
    }
    catch (const std::exception& e)
    {
        out = "[{\"severity\":\"error\",\"code\":\"internal\",\"message\":";
        json(out, e.what());
        out += ",\"from\":[0,0],\"to\":[0,0]}";
    }
    out += "]";
    return out.c_str();
}

// [{severity, message, code, from, to}] for the script.
extern "C" const char* wax_check(const char* source)
{
    update(source);
    return checked(MAIN);
}

// The project the open script and project modules can require. Records split by \x1e, fields by \x1f:
//   F <path> <source>      a project file, checked as a module named <path>
//   L <from> <spec> <path> require(<spec>) in <from> (a path, or "main" for the open script) is <path>
// Replaces the previous project; only modules whose source changed are checked again.
extern "C" void wax_project(const char* data)
{
    std::unordered_map<std::string, std::string> modules;
    std::unordered_map<std::string, std::string> links;
    std::string all(data);
    size_t at = 0;
    while (at <= all.size())
    {
        size_t end = all.find('\x1e', at);
        if (end == std::string::npos)
            end = all.size();
        std::string rec = all.substr(at, end - at);
        at = end + 1;
        if (rec.size() < 2)
            continue;
        std::vector<std::string> f;
        size_t p = 0;
        for (;;)
        {
            size_t q = rec.find('\x1f', p);
            f.push_back(rec.substr(p, q == std::string::npos ? std::string::npos : q - p));
            if (q == std::string::npos)
                break;
            p = q + 1;
        }
        if (f[0] == "F" && f.size() >= 3)
        {
            // Sources may contain \x1f; everything after the path is the source.
            size_t s = rec.find('\x1f', 2);
            modules[f[1]] = rec.substr(s + 1);
        }
        else if (f[0] == "L" && f.size() == 4)
            links[f[1] + '\x1f' + f[2]] = f[3];
    }
    for (auto& [name, src] : files.modules)
    {
        auto it = modules.find(name);
        if (it == modules.end() || it->second != src)
            frontend->markDirty(name);
    }
    for (auto& [name, src] : modules)
        if (!files.modules.count(name))
            frontend->markDirty(name);
    if (links != files.links)
    {
        for (auto& [name, src] : modules)
            frontend->markDirty(name);
        frontend->markDirty(MAIN);
    }
    files.modules = std::move(modules);
    files.links = std::move(links);
}

// Diagnostics for one project file given to wax_project, with the types of the files it requires.
extern "C" const char* wax_check_module(const char* path)
{
    return checked(path);
}

// [{label, kind, type, doc, parens, insert, deprecated, colon, match}] at a 0-based line and column.
extern "C" const char* wax_complete(const char* source, int line, int column)
{
    out = "[";
    try
    {
        update(source);
        frontend->check(MAIN, Luau::FrontendOptions{true, true});
        auto strings = [](std::string tag, std::optional<const Luau::ExternType*>, std::optional<std::string>) -> std::optional<Luau::AutocompleteEntryMap>
        {
            const std::unordered_set<std::string>* set = tag == "Services" ? &services : tag == "CreatableInstances" ? &creatable : tag == "ClassNames" ? &classes : nullptr;
            if (!set)
                return std::nullopt;
            Luau::AutocompleteEntryMap map;
            for (auto& n : *set)
            {
                Luau::AutocompleteEntry e;
                e.kind = Luau::AutocompleteEntryKind::String;
                e.documentationSymbol = "@roblox/globaltype/" + n;
                map[n] = e;
            }
            return map;
        };
        Luau::AutocompleteResult r = Luau::autocomplete(*frontend, MAIN, Luau::Position{unsigned(line), unsigned(column)}, strings);
        bool first = true;
        auto opts = short_();
        for (auto& [name, e] : r.entryMap)
        {
            if (!first)
                out += ",";
            first = false;
            out += "{\"label\":";
            json(out, name);
            out += ",\"kind\":" + std::to_string(int(e.kind));
            if (e.type)
            {
                out += ",\"type\":";
                json(out, Luau::toString(*e.type, opts));
            }
            if (e.documentationSymbol)
            {
                out += ",\"doc\":";
                json(out, *e.documentationSymbol);
            }
            if (e.insertText)
            {
                out += ",\"insert\":";
                json(out, *e.insertText);
            }
            out += ",\"parens\":" + std::to_string(int(e.parens));
            if (e.deprecated)
                out += ",\"deprecated\":true";
            if (e.wrongIndexType)
                out += ",\"wrongIndex\":true";
            if (e.typeCorrect != Luau::TypeCorrectKind::None)
                out += ",\"match\":true";
            out += "}";
        }
    }
    catch (const std::exception&)
    {
        out = "[";
    }
    out += "]";
    return out.c_str();
}

// {type, doc, from, to} for what is under a 0-based line and column, or null.
extern "C" const char* wax_hover(const char* source, int line, int column)
{
    try
    {
        update(source);
        frontend->check(MAIN, Luau::FrontendOptions{true, true});
        Luau::SourceModule* sm = frontend->getSourceModule(MAIN);
        Luau::ModulePtr m = frontend->moduleResolverForAutocomplete.getModule(MAIN);
        if (!sm || !m)
            return nullptr;
        Luau::Position pos{unsigned(line), unsigned(column)};
        Luau::AstExpr* expr = Luau::findExprAtPosition(*sm, pos);
        if (!expr)
            return nullptr;
        std::optional<Luau::TypeId> ty = Luau::findTypeAtPosition(*m, *sm, pos);
        auto doc = Luau::getDocumentationSymbolAtPosition(*sm, *m, pos);
        if (!ty && !doc)
            return nullptr;
        auto opts = short_();
        opts.maxTypeLength = 400;
        out = "{";
        if (ty)
        {
            out += "\"type\":";
            json(out, Luau::toString(*ty, opts));
            out += ",";
        }
        if (doc)
        {
            out += "\"doc\":";
            json(out, *doc);
            out += ",";
        }
        location(out, expr->location);
        out += "}";
        return out.c_str();
    }
    catch (const std::exception&)
    {
        return nullptr;
    }
}
