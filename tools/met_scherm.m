// The virtual screen of tools/met_scherm.slarp on a Mac, which has no Xvfb. This library is
// loaded into the program that has to stay out of sight. The program thinks that it has a
// window on a screen, but the window is never put there: whoever works at this Mac sees
// nothing, keeps the focus and keeps the mouse.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static char ordered_in;

static void replace(Class owner, SEL name, IMP with) {
	Method method = class_getInstanceMethod(owner, name);
	if (method) method_setImplementation(method, with);
}

// No place in the Dock, no menu bar, never the active program.
static BOOL (*set_policy)(id, SEL, NSInteger);
static BOOL stay_in_background(id app, SEL name, NSInteger wanted) {
	return set_policy(app, name, NSApplicationActivationPolicyProhibited);
}
static void nothing(id self, SEL name) {}
static void nothing_with(id self, SEL name, id sender) {}
static void nothing_with_flag(id self, SEL name, BOOL flag) {}
static NSInteger no_attention(id self, SEL name, NSUInteger kind) { return 0; }
static BOOL not_activated(id self, SEL name, NSUInteger options) { return NO; }
static BOOL not_activated_from(id self, SEL name, id other, NSUInteger options) { return NO; }

static void tell(NSNotificationName what, id window) {
	[NSNotificationCenter.defaultCenter postNotificationName:what object:window];
}

// The game takes the mouse only in a window that has the focus, as it has on a screen of
// its own. So the program hears that its window has it. The real focus stays where it is.
static __weak NSWindow *focused;
static BOOL has_focus(id window, SEL name) { return window == focused; }
static void focus(NSWindow *window) {
	NSWindow *before = focused;
	if (before == window || (window && !window.canBecomeKeyWindow)) return;
	focused = window;
	if (before) tell(NSWindowDidResignKeyNotification, before);
	if (window) tell(NSWindowDidBecomeKeyNotification, window);
}

// macOS does not let a program draw in a window that nobody can see. So a window that
// would have come on the screen says that it is there, in full view.
static void show(id window, BOOL shown) {
	objc_setAssociatedObject(window, &ordered_in, shown ? @YES : nil, OBJC_ASSOCIATION_RETAIN);
	tell(NSWindowDidChangeOcclusionStateNotification, window);
	if (!shown && window == focused) focus(nil);
}
static BOOL is_shown(id window, SEL name) { return objc_getAssociatedObject(window, &ordered_in) != nil; }
static NSWindowOcclusionState in_view(id window, SEL name) {
	return is_shown(window, name) ? NSWindowOcclusionStateVisible : 0;
}
static void order_in(id window, SEL name) { show(window, YES); }
static void order_in_with(id window, SEL name, id sender) { show(window, YES); }
static void order_in_focused(id window, SEL name, id sender) { show(window, YES); focus(window); }
static void order_out_with(id window, SEL name, id sender) { show(window, NO); }
static void take_focus(id window, SEL name) { focus(window); }
static void order(id window, SEL name, NSInteger mode, NSInteger other) { show(window, mode != NSWindowOut); }

// The one mouse of this Mac is not the program's to move, hold or hide.
static OSStatus keep_process_type(const ProcessSerialNumber *process, ProcessApplicationTransformState type) { return noErr; }
static CGError keep_mouse(boolean_t connected) { return kCGErrorSuccess; }
static CGError keep_mouse_place(CGPoint place) { return kCGErrorSuccess; }
static CGError keep_mouse_shown(CGDirectDisplayID display) { return kCGErrorSuccess; }

#define INSTEAD_OF(old, new) \
	__attribute__((used, section("__DATA,__interpose"))) static struct { const void *with, *what; } \
	instead_of_##old = {(const void *)new, (const void *)old};
INSTEAD_OF(TransformProcessType, keep_process_type)
INSTEAD_OF(CGAssociateMouseAndMouseCursorPosition, keep_mouse)
INSTEAD_OF(CGWarpMouseCursorPosition, keep_mouse_place)
INSTEAD_OF(CGDisplayHideCursor, keep_mouse_shown)

__attribute__((constructor)) static void begin(void) {
	Class app = NSApplication.class, window = NSWindow.class, running = NSRunningApplication.class;
	set_policy = (void *)method_getImplementation(class_getInstanceMethod(app, @selector(setActivationPolicy:)));
	replace(app, @selector(setActivationPolicy:), (IMP)stay_in_background);
	replace(app, @selector(activateIgnoringOtherApps:), (IMP)nothing_with_flag);
	replace(app, @selector(activate), (IMP)nothing);
	replace(app, @selector(requestUserAttention:), (IMP)no_attention);
	replace(running, @selector(activateWithOptions:), (IMP)not_activated);
	replace(running, @selector(activateFromApplication:options:), (IMP)not_activated_from);

	replace(window, @selector(makeKeyAndOrderFront:), (IMP)order_in_focused);
	replace(window, @selector(orderFront:), (IMP)order_in_with);
	replace(window, @selector(orderFrontRegardless), (IMP)order_in);
	replace(window, @selector(orderBack:), (IMP)order_in_with);
	replace(window, @selector(orderOut:), (IMP)order_out_with);
	replace(window, @selector(orderWindow:relativeTo:), (IMP)order);
	replace(window, @selector(isVisible), (IMP)is_shown);
	replace(window, @selector(occlusionState), (IMP)in_view);
	replace(window, @selector(isKeyWindow), (IMP)has_focus);
	replace(window, @selector(makeKeyWindow), (IMP)take_focus);
	replace(window, @selector(makeMainWindow), (IMP)nothing);
	replace(window, @selector(toggleFullScreen:), (IMP)nothing_with);

	// What this program starts is on its own again, and tools/met_scherm.slarp may go on.
	unsetenv("DYLD_INSERT_LIBRARIES");
	const char *ready = getenv("MET_SCHERM_KLAAR");
	if (ready) {
		FILE *file = fopen(ready, "w");
		if (file) fclose(file);
		unsetenv("MET_SCHERM_KLAAR");
	}
}
