#include "gdextension_interface.h"
#include <tuple>
#include <type_traits>
#include <utility>

// Slarp owns the opaque state. Only scalar values cross the C ABI.
struct Session;
extern "C" Session *music_create();
extern "C" void music_destroy(Session *);
extern "C" bool music_act(Session *, int32_t, double, double, double, double, double, double, double, double,
                          double);
extern "C" bool music_phrase(Session *, int32_t, int32_t, int32_t, int32_t, double, double);
extern "C" bool music_layer(Session *, int32_t, double, double, int32_t, double, double, double, double,
                            double);
extern "C" bool music_bind(Session *, int32_t, int32_t);
extern "C" bool music_play(Session *, double, int32_t, int32_t, bool);
extern "C" void music_finish(Session *, bool);
extern "C" int32_t music_bar(Session *, double, double, double, double, double);
extern "C" int32_t music_index(Session *);
extern "C" double music_tempo(Session *);
extern "C" double music_note(Session *, int32_t, int32_t, int32_t, int32_t, int32_t, double, double, double,
                             double, double, int32_t, int32_t, bool);
extern "C" int32_t music_tick(Session *);
extern "C" double music_axis(Session *, int32_t);
extern "C" int32_t music_round(Session *);
extern "C" bool music_settings(Session *, int32_t, bool, double);
extern "C" bool music_run_up(Session *);
extern "C" int32_t music_left(Session *);
extern "C" double music_rate(Session *);
extern "C" bool music_lingering(Session *);
extern "C" double music_level(Session *, int32_t);
extern "C" bool music_follow(Session *, int32_t, int32_t, int32_t, int32_t, int32_t, double, double, double,
                             double, double);
extern "C" bool music_follow_layer(Session *, int32_t);
extern "C" int32_t music_next_active(Session *, int32_t);

static GDExtensionInterfaceGetProcAddress lookup;
static GDExtensionClassLibraryPtr library;
#define API(type, name) reinterpret_cast<GDExtensionInterface##type>(lookup(#name))

using Type = GDExtensionVariantType;
constexpr auto INT = GDEXTENSION_VARIANT_TYPE_INT;
constexpr auto FLOAT = GDEXTENSION_VARIANT_TYPE_FLOAT;
constexpr auto PACKED = GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY;
static GDExtensionInterfaceVariantGetType type_of;
static GDExtensionVariantFromTypeConstructorFunc to_variant[GDEXTENSION_VARIANT_TYPE_VARIANT_MAX];
static GDExtensionTypeFromVariantConstructorFunc from_variant[GDEXTENSION_VARIANT_TYPE_VARIANT_MAX];

struct Name {
    void *data;
    explicit Name(const char *text) {
        API(StringNameNewWithLatin1Chars, string_name_new_with_latin1_chars)(this, text, false);
    }
    ~Name() {
        API(VariantGetPtrDestructor, variant_get_ptr_destructor)(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(this);
    }
};

static void *create(void *, GDExtensionBool notify) {
    Name base("RefCounted"), player("SlarpMusic");
    auto object = API(ClassdbConstructObject3, classdb_construct_object3)(&base);
    API(ObjectSetInstance, object_set_instance)(object, &player, music_create());
    if (notify) {
        Name type("Object"), method("notification");
        auto bind = API(ClassdbGetMethodBind, classdb_get_method_bind)(&type, &method, 4023243586);
        int64_t postinitialize = 0;
        bool reversed = false;
        const void *args[] = {&postinitialize, &reversed};
        API(ObjectMethodBindPtrcall, object_method_bind_ptrcall)(bind, object, args, nullptr);
    }
    return object;
}

static void destroy(void *, void *session) {
    music_destroy(static_cast<Session *>(session));
}

template <class T> constexpr Type type() {
    if constexpr (std::is_same_v<T, double>)
        return FLOAT;
    if constexpr (std::is_same_v<T, bool>)
        return GDEXTENSION_VARIANT_TYPE_BOOL;
    if constexpr (std::is_void_v<T>)
        return GDEXTENSION_VARIANT_TYPE_NIL;
    return INT;
}

template <class T> using Storage = std::conditional_t<std::is_same_v<T, int32_t>, int64_t, T>;

template <class T> static bool read(const void *arg, T &value) {
    if (type_of(arg) != type<T>())
        return false;
    Storage<T> n;
    from_variant[type<T>()](&n, const_cast<void *>(arg));
    if constexpr (std::is_same_v<T, int32_t>) {
        if (n < INT32_MIN || n > INT32_MAX)
            return false;
    }
    value = n;
    return true;
}

template <class R, class... Args, size_t... i>
static void invoke(R (*fn)(Session *, Args...), std::index_sequence<i...>, Session *s,
                   const void *const *args, int64_t count, void *result, GDExtensionCallError *error) {
    error->error = GDEXTENSION_CALL_OK;
    if (count != sizeof...(Args)) {
        error->error = count < sizeof...(Args) ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS
                                               : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
        error->expected = sizeof...(Args);
        return;
    }
    std::tuple<Args...> values;
    if (!((error->argument = i, error->expected = type<Args>(), read(args[i], std::get<i>(values))) && ...)) {
        error->error = GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
        return;
    }
    if constexpr (std::is_void_v<R>) {
        fn(s, std::get<i>(values)...);
    } else {
        Storage<R> value = fn(s, std::get<i>(values)...);
        to_variant[type<R>()](result, &value);
    }
}

static void bind(const char *name, Type type, GDExtensionClassMethodCall call) {
    Name player("SlarpMusic"), method(name), empty("");
    GDExtensionPropertyInfo ret{};
    ret.type = type;
    void *hint;
    API(VariantGetPtrConstructor, variant_get_ptr_constructor)(GDEXTENSION_VARIANT_TYPE_STRING, 0)(&hint,
                                                                                                   nullptr);
    ret.hint_string = &hint;
    ret.name = ret.class_name = &empty;
    GDExtensionClassMethodInfo info{};
    info.name = &method;
    info.call_func = call;
    info.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_VARARG;
    info.has_return_value = type != GDEXTENSION_VARIANT_TYPE_NIL;
    info.return_value_info = &ret;
    API(ClassdbRegisterExtensionClassMethod, classdb_register_extension_class_method)(library, &player,
                                                                                      &info);
    API(VariantGetPtrDestructor, variant_get_ptr_destructor)(GDEXTENSION_VARIANT_TYPE_STRING)(&hint);
}

template <auto fn, class R, class... Args> static void method(const char *name, R (*)(Session *, Args...)) {
    bind(name, type<R>(),
         [](void *, void *s, const void *const *args, int64_t count, void *out, GDExtensionCallError *err) {
             invoke(fn, std::index_sequence_for<Args...>{}, static_cast<Session *>(s), args, count, out, err);
         });
}

// One packed row per candidate, in score order. Return tick and velocity
// for every row so the host can retain its original timing and instrument.
struct Numbers {
    void *data[2];
    Numbers() { API(VariantGetPtrConstructor, variant_get_ptr_constructor)(PACKED, 0)(this, nullptr); }
    explicit Numbers(const void *arg) { from_variant[PACKED](this, const_cast<void *>(arg)); }
    ~Numbers() { API(VariantGetPtrDestructor, variant_get_ptr_destructor)(PACKED)(this); }
};

static GDExtensionPtrBuiltInMethod size_of, resize;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst input;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndex output;

static void notes(void *, void *context, const void *const *rows, int64_t count, void *result,
                  GDExtensionCallError *error) {
    error->error = GDEXTENSION_CALL_OK;
    auto s = static_cast<Session *>(context);
    Numbers pairs;
    int64_t length = 2 * count, status;
    const void *args[] = {&length};
    resize(&pairs, args, &status, 1);
    if (status != 0)
        return;
    double *out = count ? output(&pairs, 0) : nullptr;
    for (int64_t i = 0; i < count; ++i) {
        if (type_of(rows[i]) != PACKED)
            return;
        Numbers row(rows[i]);
        int64_t width;
        size_of(&row, nullptr, &width, 0);
        if (width != 13)
            return;
        auto a = input(&row, 0);
        for (int k : {0, 1, 2, 3, 4, 10, 11}) {
            if (!(a[k] >= INT32_MIN && a[k] <= INT32_MAX) || int32_t(a[k]) != a[k])
                return;
        }
        if (a[12] != 0 && a[12] != 1)
            return;
        double v =
            music_note(s, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12]);
        if (v < 0)
            return;
        *out++ = music_tick(s);
        *out++ = v;
    }
    to_variant[PACKED](result, &pairs);
}

static void initialize(void *, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE)
        return;
    type_of = API(VariantGetType, variant_get_type);
    for (auto t : {INT, FLOAT, GDEXTENSION_VARIANT_TYPE_BOOL, PACKED}) {
        to_variant[t] = API(GetVariantFromTypeConstructor, get_variant_from_type_constructor)(t);
        from_variant[t] = API(GetVariantToTypeConstructor, get_variant_to_type_constructor)(t);
    }
    Name size_name("size"), resize_name("resize");
    auto builtin = API(VariantGetPtrBuiltinMethod, variant_get_ptr_builtin_method);
    size_of = builtin(PACKED, &size_name, 3173160232);
    resize = builtin(PACKED, &resize_name, 848867239);
    input = API(PackedFloat64ArrayOperatorIndexConst, packed_float64_array_operator_index_const);
    output = API(PackedFloat64ArrayOperatorIndex, packed_float64_array_operator_index);

    Name player("SlarpMusic"), base("RefCounted");
    GDExtensionClassCreationInfo6 info{};
    info.is_exposed = true;
    info.create_instance_func = create;
    info.free_instance_func = destroy;
    API(ClassdbRegisterExtensionClass6, classdb_register_extension_class6)(library, &player, &base, &info);
#define METHOD(fn) method<fn>(#fn, fn)
    METHOD(music_act);
    METHOD(music_phrase);
    METHOD(music_layer);
    METHOD(music_bind);
    METHOD(music_play);
    METHOD(music_finish);
    METHOD(music_bar);
    METHOD(music_index);
    METHOD(music_tempo);
    METHOD(music_axis);
    METHOD(music_round);
    METHOD(music_settings);
    METHOD(music_run_up);
    METHOD(music_left);
    METHOD(music_rate);
    METHOD(music_lingering);
    METHOD(music_level);
    METHOD(music_follow);
    METHOD(music_follow_layer);
    METHOD(music_next_active);
    bind("notes", PACKED, notes);
}

static void terminate(void *, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE)
        return;
    Name player("SlarpMusic");
    API(ClassdbUnregisterExtensionClass, classdb_unregister_extension_class)(library, &player);
}

#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif
extern "C" EXPORT GDExtensionBool slarp_music_init(GDExtensionInterfaceGetProcAddress get,
                                                   GDExtensionClassLibraryPtr lib,
                                                   GDExtensionInitialization *init) {
    lookup = get;
    library = lib;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize = initialize;
    init->deinitialize = terminate;
    return true;
}
